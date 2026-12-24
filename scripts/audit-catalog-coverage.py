#!/usr/bin/env python3
"""Read-only, resumable physical/Pocket catalog coverage audit.

The bundle is verified by descriptor and SQLite is opened mode=ro/query_only.
Public card identities only: never query ownership, decks, accounts, prices,
or other user tables; synthetic Dex rows are counted, never published.
Network is sequential, bounded, and caches source evidence under ignored build/.
Declared counts are diagnostic, not proof of missing printings. Exact roster
IDs and unique lossless collector-number aliases are reported separately.
"""
import argparse
import collections
import csv
import datetime as dt
import hashlib
from html.parser import HTMLParser
import json
from pathlib import Path
import re
import sqlite3
import time
import unicodedata
from urllib.error import HTTPError, URLError
from urllib.parse import quote, urlsplit
from urllib.request import Request, urlopen

import catalog_layout as layout

ROOT = layout.ROOT
CATALOG = layout.CATALOG
LANGUAGES = {"it-IT": "it", "ja-JP": "ja"}
API = "https://api.tcgdex.net/v2"
LIMITLESS = "https://pocket.limitlesstcg.com/cards"
POCKET_REPO = "flibustier/pokemon-tcg-pocket-database"
ALLOWED_HOSTS = {"api.tcgdex.net", "pocket.limitlesstcg.com",
                 "api.github.com", "raw.githubusercontent.com"}
LIMIT = 16 * 1024 * 1024
TOKEN = re.compile(r"^[A-Za-z0-9._+\-]+$")
NUMBER = re.compile(r"^[0-9]+$")


def utc():
    return dt.datetime.now(dt.timezone.utc).isoformat()


def nkey(value):
    text = unicodedata.normalize("NFKC", str("" if value is None else value)).strip().casefold()
    return str(int(text)) if NUMBER.fullmatch(text) else text


def pocket_code(code):
    # Provider-documented P- / PROMO- equivalents. Do not normalize other
    # codes, e.g. A4 vs A4a, or physical vs digital namespaces.
    return "P-" + code[len("PROMO-"):] if code.startswith("PROMO-") else code


def key_for(row):
    return row["language"], row["code"]


def read_json(path):
    return layout.read(path)


def safe_token(value):
    if not isinstance(value, str) or not TOKEN.fullmatch(value) or value in {".", ".."}:
        raise ValueError(f"unsafe source identifier: {value!r}")
    return value


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def json_write(path, data):
    layout.write(path, layout.encode_index(data))


class Fetcher:
    def __init__(self, output, online, spacing=1.2):
        self.cache = output / "public-evidence"
        self.cache.mkdir(parents=True, exist_ok=True)
        self.index_file = self.cache / "requests.json"
        self.index = read_json(self.index_file) if self.index_file.exists() else {}
        self.online = online
        self.spacing = max(spacing, 1.0)
        self.previous = 0.0
        self.paused_hosts = set()

    def get(self, url, kind="json"):
        parsed = urlsplit(url)
        if parsed.scheme != "https" or parsed.hostname not in ALLOWED_HOSTS or parsed.username or parsed.password:
            raise ValueError("non-allowlisted public source")
        if url in self.index:
            old = self.index[url]
            if old.get("status") == "ok":
                raw = (self.cache / old["file"]).read_bytes()
                if sha(raw) != old["sha256"]:
                    raise ValueError("cached evidence checksum mismatch")
                return self.parse(raw, kind), old
            # Interrupted or completed errors remain evidence. A subsequent
            # audit can choose a fresh output directory to recheck.
            return None, old
        if not self.online:
            return None, {"status": "not_checked", "url": url}
        if parsed.hostname in self.paused_hosts:
            return self.record(url, {"status": "provider_paused", "checked_at": utc()})

        for attempt in range(2):
            time.sleep(max(0, self.previous + self.spacing - time.monotonic()))
            self.previous = time.monotonic()
            try:
                request = Request(url, headers={"User-Agent": "PokeTrainerLab-Catalog-Audit/1.0",
                                                "Accept": "application/json" if kind == "json" else "text/html"})
                with urlopen(request, timeout=30) as response:
                    target = urlsplit(response.geturl())
                    # No credentials/auth or redirected arbitrary hosts.
                    if target.scheme != "https" or target.hostname not in ALLOWED_HOSTS \
                        or response.status != 200:
                        raise ValueError("unexpected source redirect/status")
                    raw = response.read(LIMIT+1)
                    if len(raw) > LIMIT:
                        raise ValueError("response exceeds audit metadata limit")
                value = self.parse(raw, kind)
                filename = sha(url.encode()) + (".json" if kind == "json" else ".html")
                layout.write(self.cache / filename, raw)
                entry = {"status": "ok", "checked_at": utc(), "file": filename,
                         "sha256": sha(raw), "size": len(raw), "url": url}
                self.index[url] = entry
                json_write(self.index_file, self.index)
                return value, entry
            except HTTPError as exc:
                if exc.code in (403, 429):
                    self.paused_hosts.add(parsed.hostname)
                    return self.record(url, {"status": "http_" + str(exc.code), "checked_at": utc(),
                                             "retry_after": exc.headers.get("Retry-After")})
                if exc.code in (500, 502, 503, 504) and attempt == 0:
                    time.sleep(5)
                    continue
                return self.record(url, {"status": "http_" + str(exc.code), "checked_at": utc()})
            except (TimeoutError, URLError) as exc:
                if attempt == 0:
                    time.sleep(5)
                    continue
                return self.record(url, {"status": "transport_error", "checked_at": utc(), "reason": type(exc).__name__})
            except (ValueError, UnicodeError) as exc:
                return self.record(url, {"status": "invalid_payload", "checked_at": utc(), "reason": str(exc)})
        raise AssertionError("unreachable")

    @staticmethod
    def parse(raw, kind):
        if kind == "json":
            return json.loads(raw)
        return raw.decode("utf-8")

    def record(self, url, entry):
        entry["url"] = url
        self.index[url] = entry
        json_write(self.index_file, self.index)
        return None, entry


def resource_manifest(root, name):
    manifest = root / "Resources" / "catalog-resource-manifest-v1.json"
    d = read_json(manifest)
    errors = []
    kinds = collections.Counter()
    schemas = collections.Counter()
    total_bytes = 0
    for descriptor in d["resources"]:
        kinds[descriptor["kind"]] += 1
        schemas[descriptor["schema"]] += 1
        try:
            actual = layout.descriptor(root / "Resources", descriptor["path"])
            if actual["sha256"] != descriptor["sha256"] or actual["size"] != descriptor["size"]:
                raise ValueError("checksum/size")
            total_bytes += actual["size"]
        except (ValueError, OSError):
            errors.append(descriptor["path"])
    return {"bundle": name, "manifest_sha256": sha(manifest.read_bytes()),
            "declared_complete": d["completeGlobalCatalog"], "entries": len(d["resources"]),
            "by_kind": dict(kinds), "by_schema": dict(schemas), "bytes": total_bytes, "errors": errors}


def base_id(row, language, code):
    identity = row["id"]
    if str(identity) != str(row["variant_id"]) or row["source_provider"] != "tcgDex":
        return None
    base, separator, tail = identity.partition("_" + language)
    if not separator or (tail and not tail.startswith("__")) or not base.startswith(code + "-"):
        return None
    return base


def summarize_slot(rows, language, code):
    by_id = {}
    nums = collections.defaultdict(set)
    invalid = 0
    synthetic = 0
    variant_ids = set()
    for row in rows:
        if "__dex_" in row["id"] or "__dex_" in row["variant_id"]:
            synthetic += 1
            continue
        variant_ids.add(row["id"])
        source = base_id(row, language, code)
        if source is None:
            invalid += 1
            continue
        number = nkey(row["collector_number_numerator"])
        if source in by_id and by_id[source] != number:
            invalid += 1
            continue
        by_id[source] = number
        nums[number].add(source)
    return {"raw_rows": len(rows), "synthetic_rows": synthetic, "public_rows": len(variant_ids),
            "source_ids": by_id, "variant_ids": variant_ids,
            "collector_keys": nums, "invalid_identity_rows": invalid,
            "ambiguous_collector_keys": sum(len(ids) > 1 for ids in nums.values()),
            "empty_collector_ids": len(nums.get("", []))}


def local_catalog():
    idx_path = CATALOG / "index.json"
    index = read_json(idx_path)
    if sha(layout.encode({k:v for k,v in index.items() if k != "revision"})) != index["revision"]:
        raise ValueError("catalog index revision hash mismatch")
    paper = layout.verified(CATALOG, index["paper"]["manifest"])
    series = layout.verified(CATALOG, index["paper"]["series"])
    by_meta = {(s["language"], s["setCode"]): s for s in paper["shards"]}
    result = {}
    paper_bytes = 0
    verified = collections.Counter()
    for entry in index["paper"]["sets"]:
        shard = layout.verified(CATALOG, entry["file"])
        key = key_for(entry)
        meta = by_meta[key]
        if shard["language"] != key[0] or shard["setCode"] != key[1] \
            or len(shard["cards"]) != entry["cardCount"] \
            or meta["sha256"] != entry["file"]["sha256"] \
            or meta["size"] != entry["file"]["size"]:
            raise ValueError(f"paper identity/count/manifest mismatch: {key}")
        paper_bytes += entry["file"]["size"]
        result[key] = {"set": shard["set"], "manifest": meta, "data": summarize_slot(shard["cards"], *key)}
        verified["paper"] += 1
    pocket = {}
    for entry in index["pocket"]["sets"]:
        shard = layout.verified(CATALOG, entry["file"])
        code = pocket_code(entry["metadata"]["code"])
        if shard["code"] != entry["metadata"]["code"] or len(shard["cards"]) != entry["cardCount"]:
            raise ValueError("Pocket identity/count mismatch")
        numbers = {nkey(card["number"]) for card in shard["cards"]}
        if len(numbers) != entry["cardCount"] or code in pocket:
            raise ValueError("Pocket duplicate numbers or normalized code")
        pocket[code] = {"count": entry["cardCount"], "numbers": numbers,
                        "localized_image_references": sum(bool(card.get("localizedImage")) for card in shard["cards"]),
                        "english_image_references": sum(bool(card.get("englishImage")) for card in shard["cards"]),
                        "name": shard["name"], "releaseDate": shard.get("releaseDate"), "series": shard["series"]}
        verified["pocket"] += 1
    for kind, entries in [("artwork", index["artwork"]["sets"]),
                          ("printingCorrections", index.get("printingCorrections", [])),
                          ("liveArtwork", index.get("liveArtwork", []))]:
        for entry in entries:
            layout.verified(CATALOG, entry["file"])
            verified[kind] += 1
    if sum(x["data"]["raw_rows"] for x in result.values()) != index["paper"]["cardCount"]:
        raise ValueError("paper aggregate mismatch")
    if sum(x["set"] is not None for x in result.values()) != index["paper"]["setCount"]:
        raise ValueError("paper metadata aggregate mismatch")
    domain = ROOT / "PokeTrainerLabDomain/Sources/PokeTrainerLabDomain"
    data = ROOT / "PokeTrainerLabData/Sources/PokeTrainerLabData"
    manifest_summary = {"index_sha256": sha(idx_path.read_bytes()), "revision": index["revision"],
                        "declared_complete_global_catalog": index["completeGlobalCatalog"],
                        "verified_descriptors": dict(verified), "paper_bytes": paper_bytes,
                        "paper_rows": index["paper"]["cardCount"], "paper_set_metadata": index["paper"]["setCount"],
                        "paper_shards_including_orphan": len(result),
                        "series": len(series["records"]), "paper_manifest_coverage": paper["coverage"],
                        "pocket_sets": len(pocket), "pocket_numbers": sum(x["count"] for x in pocket.values()),
                        "pocket_sources": index["pocket"]["sources"],
                        "resource_manifests": [resource_manifest(data, "Data"), resource_manifest(domain, "Domain")]}
    return result, pocket, manifest_summary


def qa_catalog(db_path):
    with sqlite3.connect(db_path.resolve().as_uri() + "?mode=ro", uri=True) as db:
        db.row_factory = sqlite3.Row
        db.execute("PRAGMA query_only=ON")
        db.execute("BEGIN")
        integrity = db.execute("PRAGMA quick_check").fetchone()[0]
        if integrity != "ok":
            raise ValueError("QA quick_check failed")
        sets = {}
        for row in db.execute("""SELECT code, language, name, abbreviation, series_id,
                                  records_count, total_count, release_date FROM card_set"""):
            sets[(row["language"], row["code"])] = dict(row)
        groups = collections.defaultdict(list)
        for row in db.execute("""SELECT id, variant_id, set_code, language, source_provider,
                                  collector_number_numerator FROM pokemon_card ORDER BY language,set_code,id"""):
            groups[(row["language"], row["set_code"])].append(dict(row))
        db.rollback()
    return {key: {"set": sets.get(key), "data": summarize_slot(groups.get(key, []), *key)}
            for key in sorted(sets.keys() | groups.keys())}, {"quick_check": integrity, "read_only": True}


def index_map(value, expected_series=None, digital=False):
    if expected_series is not None:
        if not isinstance(value, dict) or value.get("id") != expected_series:
            raise ValueError("series identity mismatch")
        value = value["sets"]
    if not isinstance(value, list):
        raise ValueError("expected list")
    result = {}
    for entry in value:
        raw = safe_token(entry["id"])
        code = pocket_code(raw) if digital else raw
        if code in result:
            raise ValueError(f"duplicate provider set code after normalization: {code}")
        result[code] = {"provider_code": raw, "name": entry.get("name"),
                        "official": (entry.get("cardCount") or {}).get("official"),
                        "total": (entry.get("cardCount") or {}).get("total")}
    return result


def detail_roster(value, code, digital=False):
    if not isinstance(value, dict) or value.get("id") != code:
        return None, "identity_mismatch"
    cards = value.get("cards")
    if not isinstance(cards, list):
        return None, "provider_omits_roster"
    ids = {}
    invalid = 0
    for card in cards:
        sid = card.get("id")
        number = nkey(card.get("localId"))
        if not isinstance(sid, str) or not sid.startswith(code + "-") or sid in ids or not number:
            invalid += 1
            continue
        ids[sid] = number
    if invalid:
        return None, f"invalid_or_duplicate_roster_rows:{invalid}"
    return ids, "provider_roster_empty" if not ids else "roster_available"


def compare_roster(roster, installed):
    """IDs first, then unique numeric padding aliases as candidates only."""
    exact = roster.keys() & installed.keys()
    different_numbers = sorted(sid for sid in exact if roster[sid] != installed[sid])
    missing = roster.keys() - installed.keys()
    extra = installed.keys() - roster.keys()
    remote_nums = collections.defaultdict(set)
    local_nums = collections.defaultdict(set)
    for sid, number in roster.items():
        remote_nums[number].add(sid)
    for sid, number in installed.items():
        local_nums[number].add(sid)
    aliases = []
    ambiguous = []
    absent = []
    for sid in sorted(missing):
        number = roster[sid]
        # Only same ASCII numeric identifier under an exact set identity.
        # Require one-to-one on both sides; no slugs/name matching.
        hits = local_nums.get(number, set())
        if len(hits) == 1 and len(remote_nums[number]) == 1 and NUMBER.fullmatch(number):
            local = next(iter(hits))
            if local in extra and sid.rsplit("-", 1)[-1].isdigit() and local.rsplit("-", 1)[-1].isdigit():
                if nkey(sid.rsplit("-", 1)[-1]) == nkey(local.rsplit("-", 1)[-1]) == number:
                    aliases.append({"provider_id": sid, "local_id": local, "number": number})
                    continue
        if hits:
            ambiguous.append({"provider_id": sid, "number": number, "candidate_local_ids": sorted(hits)})
        else:
            absent.append({"provider_id": sid, "number": number})
    return {"exact_provider_ids": len(exact), "exact_ids_different_number": different_numbers,
            "alias_candidates": aliases, "ambiguous_number_candidates": ambiguous,
            "missing_exact_slots": absent,
            "extra_local_source_ids": sorted(extra - {a["local_id"] for a in aliases})}


def local_fields(layer):
    if layer is None:
        return {"metadata": False, "name": None, "official": None, "total": None, "raw_rows": 0,
                "synthetic_rows": 0, "public_rows": 0, "source_ids": 0, "collector_keys": 0,
                "empty_collector_ids": 0, "ambiguous_collector_keys": 0, "invalid_identity_rows": 0}
    meta = layer["set"] or {}
    d = layer["data"]
    return {"metadata": layer["set"] is not None, "name": meta.get("name"),
            "official": meta.get("records_count"), "total": meta.get("total_count"),
            "raw_rows": d["raw_rows"], "synthetic_rows": d["synthetic_rows"],
            "public_rows": d["public_rows"], "source_ids": len(d["source_ids"]),
            "collector_keys": len(d["collector_keys"]), "empty_collector_ids": d["empty_collector_ids"],
            "ambiguous_collector_keys": d["ambiguous_collector_keys"],
            "invalid_identity_rows": d["invalid_identity_rows"]}


def load_previous_japanese():
    p = ROOT / "build/JapaneseEmptySets/audit.json"
    if not p.is_file():
        return {}, {}
    d = read_json(p)
    return {row["code"]: row for row in d["sets"]}, {"revision": d["catalogRevision"],
        "public_revision": d["publicRevision"], "report_sha256": sha(p.read_bytes()),
        "index": d["index"]}


class LimitlessParser(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.href = None
        self.text = []
        self.links = collections.defaultdict(list)

    def handle_starttag(self, name, attrs):
        if name == "a":
            href = dict(attrs).get("href", "")
            uri = urlsplit(href)
            if uri.netloc and uri.hostname != "pocket.limitlesstcg.com":
                self.href = None
                return
            self.href = uri.path if re.fullmatch(r"/cards/[A-Za-z0-9.+\-]+(?:/[0-9]+)?", uri.path) else None
            self.text = []

    def handle_data(self, value):
        if self.href:
            self.text.append(value)

    def handle_endtag(self, name):
        if name == "a" and self.href:
            self.links[self.href].append(" ".join(self.text).strip())
            self.href = None
            self.text = []


def limitless_counts(html):
    parser = LimitlessParser()
    parser.feed(html)
    result = {}
    for href, values in parser.links.items():
        segments = href.split("/")
        if len(segments) != 3:
            continue
        digits = [int(x) for x in values if NUMBER.fullmatch(x)]
        if len(set(digits)) != 1:
            continue
        code = pocket_code(segments[-1])
        if code in result:
            raise ValueError("duplicate Limitless set code")
        result[code] = digits[0]
    return result


def limitless_roster(html, code):
    parser = LimitlessParser()
    parser.feed(html)
    return {nkey(href.split("/")[-1]) for href in parser.links
            if re.fullmatch(r"/cards/" + re.escape(code) + r"/[0-9]+", href)}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--db", type=Path, required=True, help="Trusted QA/catalog SQLite, read-only")
    parser.add_argument("--output-dir", type=Path, required=True)
    parser.add_argument("--online", action="store_true", help="Fetch public set metadata sequentially")
    parser.add_argument("--spacing", type=float, default=1.2)
    parser.add_argument("--skip-details", action="store_true", help="Only source set indexes (not exact roster)")
    parser.add_argument("--english-alternates", action="store_true",
                        help="After primary audit, check exact EN scopes when IT source lacks roster or metadata")
    parser.add_argument("--detail-budget", type=int, default=0,
                        help="Bounded per-card metadata probes of confirmed missing QA slots, no artwork")
    args = parser.parse_args()
    output = args.output_dir.resolve()
    if not output.is_relative_to((ROOT / "build").resolve()):
        raise ValueError("Audit output must remain in ignored build/")
    output.mkdir(parents=True, exist_ok=True)
    fetch = Fetcher(output, args.online, args.spacing)
    bundle, pocket, manifests = local_catalog()
    qa, qa_meta = qa_catalog(args.db)
    old_jp, jp_proof = load_previous_japanese()
    manifests["qa"] = qa_meta
    json_write(output / "manifest-counts.json", manifests)
    public = {}
    digital = {}
    source_checks = {}
    for lang in ("it", "ja", "en"):
        value, report = fetch.get(f"{API}/{lang}/series/tcgp")
        source_checks[f"pocket_index_{lang}"] = report
        digital[lang] = index_map(value, "tcgp", True) if value is not None else {}
        value, report = fetch.get(f"{API}/{lang}/sets")
        source_checks[f"paper_index_{lang}"] = report
        public[lang] = index_map(value) if value is not None else {}
    # Pocket membership is provider evidence, not a prefix heuristic.
    # Removing a code from a physical source is justified only by that
    # same language\u0027s tcgp series, not by a code in a different region.
    paper_maps = {lang: {code: row for code, row in values.items()
                         if pocket_code(code) not in digital[lang]}
                  for lang, values in public.items()}
    keys = set(bundle) | set(qa) | {(full, code) for full, short in LANGUAGES.items() for code in paper_maps[short]}
    rows = []
    all_details = {}
    checkpoint = output / "paper-checkpoint.json"
    # Sequential; progress JSON is published per completed set.
    total = len(keys)
    for offset, key in enumerate(sorted(keys), 1):
        language, code = key
        a, b = bundle.get(key), qa.get(key)
        metadata = (b or a or {}).get("set") or (a or {}).get("set") or {}
        l, r = local_fields(a), local_fields(b)
        lang = LANGUAGES.get(language)
        declared = paper_maps.get(lang, {}).get(code)
        index_status = source_checks.get(f"paper_index_{lang}", {}).get("status", "outside_scope")
        row = {"language": language, "code": code, "name": metadata.get("name") or (declared or {}).get("name"),
               "abbreviation": metadata.get("abbreviation"), "series": metadata.get("series_id"),
               "release_date": metadata.get("release_date"),
               "bundle": l, "qa": r, "provider_index_status": index_status,
               "provider_index": declared, "provider_detail_status": "not_checked"}
        if a:
            row["bundle_manifest"] = {k:a["manifest"][k] for k in ("coverage","distinctNumbers","expectedNumbers")}
        if a and b:
            row["bundle_vs_qa"] = {
                "bundle_public_variant_ids_absent_in_qa": len(a["data"]["variant_ids"]-b["data"]["variant_ids"]),
                "qa_public_variant_ids_absent_in_bundle": len(b["data"]["variant_ids"]-a["data"]["variant_ids"]),
                "bundle_source_ids_absent_in_qa": sorted(a["data"]["source_ids"].keys()-b["data"]["source_ids"].keys()),
                "qa_source_ids_absent_in_bundle": sorted(b["data"]["source_ids"].keys()-a["data"]["source_ids"].keys())}
        if language == "ja-JP" and code in old_jp:
            previous = old_jp[code]
            # Do not silently attach an old candidate to a changed set title.
            if nkey(previous["name"]) == nkey(metadata.get("name")):
                row["alternate_cardcorpus_previous"] = {k:v for k,v in previous.items() if k != "name"}
            else:
                row["alternate_cardcorpus_previous"] = {"status":"previous_title_mismatch_review"}
        if lang and (declared or (not l["metadata"] and not r["metadata"])) and not args.skip_details:
            value, report = fetch.get(f"{API}/{lang}/sets/{quote(safe_token(code), safe='')}")
            row["provider_detail_evidence"] = report
            if value is not None:
                roster, detail_status = detail_roster(value, code)
                row["provider_detail_status"] = detail_status
                row["provider_detail_declared_count"] = value.get("cardCount")
                if roster is not None:
                    row["provider_roster_count"] = len(roster)
                    row["provider_vs_bundle"] = compare_roster(roster, a["data"]["source_ids"] if a else {})
                    row["provider_vs_qa"] = compare_roster(roster, b["data"]["source_ids"] if b else {})
                    all_details[f"{language}|{code}"] = {"provider_source_ids": roster}
            else:
                row["provider_detail_status"] = report["status"]
        if not r["metadata"] and not l["metadata"] and r["public_rows"]:
            row["coverage_class"] = "orphan_cards_without_set_metadata"
        elif not r["metadata"] and declared:
            row["coverage_class"] = "provider_set_metadata_missing_in_qa"
        elif row["provider_detail_status"] == "roster_available":
            comp = row["provider_vs_qa"]
            if comp["missing_exact_slots"]:
                row["coverage_class"] = "provider_roster_confirmed_missing_slots"
            elif comp["ambiguous_number_candidates"] or comp["exact_ids_different_number"]:
                row["coverage_class"] = "identity_review"
            elif comp["alias_candidates"]:
                row["coverage_class"] = "roster_numeric_alias_review"
            else:
                row["coverage_class"] = "provider_roster_ids_covered"
        elif row["provider_detail_status"] in {"provider_omits_roster", "provider_roster_empty"}:
            row["coverage_class"] = "provider_roster_not_supplied" if not r["source_ids"] else "local_roster_provider_unavailable"
        elif not r["source_ids"] and r["metadata"]:
            row["coverage_class"] = "local_empty_provider_unverified"
        elif declared and isinstance(declared["total"], int) and r["source_ids"] < declared["total"]:
            row["coverage_class"] = "declared_count_gap_unverified"
        elif not declared and index_status == "ok":
            row["coverage_class"] = "local_set_not_in_current_index"
        else:
            row["coverage_class"] = "provider_roster_unverified"
        rows.append(row)
        if offset % 10 == 0 or offset == total:
            json_write(checkpoint, {"updated_at": utc(), "completed": offset, "total": total, "sets": rows})
            print(f"paper {offset}/{total}", flush=True)

    english_alternate_checks = []
    if args.english_alternates and not args.skip_details:
        # EN is corroboration for the same provider set code, not proof of
        # an Italian release. Retain the distinct language/edition provenance.
        candidates = set(paper_maps["en"]) - set(paper_maps["it"])
        candidates |= {row["code"] for row in rows
                       if row["language"] == "it-IT" and row["code"] in paper_maps["en"]
                       and (row["coverage_class"] != "provider_roster_ids_covered"
                            or (row.get("provider_roster_count") or 0) < ((row.get("provider_index") or {}).get("total") or 0))}
        by_key = {(row["language"],row["code"]): row for row in rows}
        for offset,code in enumerate(sorted(candidates),1):
            value, proof = fetch.get(f"{API}/en/sets/{quote(safe_token(code), safe='')}")
            detail = {"code":code,"title":paper_maps["en"][code]["name"],
                      "declared":paper_maps["en"][code],"evidence":proof,
                      "italian_provider_index_present":code in paper_maps["it"]}
            if value is not None:
                roster,status=detail_roster(value,code)
                detail["status"]=status
                detail["series"]=(value.get("serie") or {}).get("id")
                detail["releaseDate"]=value.get("releaseDate")
                if roster is not None:
                    detail["actual_roster_count"]=len(roster)
                    local=qa.get(("it-IT",code))
                    detail["english_roster_vs_it_qa_candidates"]=compare_roster(
                        roster,local["data"]["source_ids"] if local else {})
            else:detail["status"]=proof["status"]
            english_alternate_checks.append(detail)
            if ("it-IT",code) in by_key:
                by_key[("it-IT",code)]["english_alternate_same_set_code"]=detail
            if offset % 10 == 0 or offset == len(candidates):
                json_write(output/"english-alternates-checkpoint.json",{"updated_at":utc(),
                        "completed":offset,"total":len(candidates),"sets":english_alternate_checks})
                print(f"EN alternate {offset}/{len(candidates)}",flush=True)

    # A provider-confirmed roster identity is not yet a playable card.
    # Bounded exact card-detail probes prove only endpoint-level availability.
    budget=max(0,min(args.detail_budget,200))
    missing_details=[]
    eligible=[row for row in rows if row.get("provider_vs_qa",{}).get("missing_exact_slots")]
    eligible.sort(key=lambda row:(row.get("release_date") or "",row["code"]),reverse=True)
    total_missing=sum(len(row["provider_vs_qa"]["missing_exact_slots"]) for row in eligible)
    for row in eligible:
        short=LANGUAGES.get(row["language"])
        if short is None:continue
        for missing in row["provider_vs_qa"]["missing_exact_slots"]:
            if len(missing_details)>=budget:break
            identity=missing["provider_id"]
            value,proof=fetch.get(f"{API}/{short}/cards/{quote(safe_token(identity), safe='')}")
            status=proof["status"]
            if value is not None:
                status=("exact_card_detail_available" if isinstance(value,dict)
                    and value.get("id")==identity and nkey(value.get("localId"))==missing["number"]
                    and isinstance(value.get("name"),str) and isinstance(value.get("category"),str)
                    else "detail_identity_or_schema_unverified")
            missing_details.append({"language":row["language"],"code":row["code"],
                        "provider_id":identity,"number":missing["number"],"status":status,"evidence":proof})
        if len(missing_details)>=budget:break
    json_write(output/"missing-card-detail-probes.json",{"budget":budget,"total_roster_missing_slots":total_missing,
                "probed":len(missing_details),"details":missing_details})

    pocket_rows = []
    limitless, lproof = fetch.get(LIMITLESS, "html")
    lcounts = limitless_counts(limitless) if limitless is not None else {}
    source_checks["limitless_pocket_index"] = lproof
    source_release, release_proof = fetch.get(f"https://api.github.com/repos/{POCKET_REPO}/releases/latest")
    source_checks["pocket_independent_latest_release"] = release_proof
    latest_ref = source_release.get("tag_name") if isinstance(source_release, dict) else None
    latest = {}
    if isinstance(latest_ref, str) and TOKEN.fullmatch(latest_ref):
        raw_root = f"https://raw.githubusercontent.com/{POCKET_REPO}/{quote(latest_ref, safe='')}/dist"
        for lang, path in [("en","cards.json"),("it","cards.it.json")]:
            value, proof = fetch.get(f"{raw_root}/{path}")
            source_checks[f"pocket_independent_{lang}"] = proof
            if isinstance(value, list):
                groups = collections.defaultdict(set)
                for card in value:
                    code = pocket_code(safe_token(card["set"]))
                    number = nkey(card["number"])
                    if number in groups[code]:
                        raise ValueError("independent Pocket duplicate key")
                    groups[code].add(number)
                latest[lang] = dict(groups)
    pocket_keys = set(pocket) | set(lcounts) | set().union(*(set(d) for d in digital.values())) | \
        set().union(*(set(d) for d in latest.values()))
    for code in sorted(pocket_keys):
        local = pocket.get(code)
        numbers = local["numbers"] if local else set()
        row = {"code": code, "bundle": {k:v for k,v in local.items() if k != "numbers"} if local else None,
               "limitless_declared_count": lcounts.get(code), "tcgdex": {}, "independent": {}}
        for lang in ("it","en","ja"):
            declared = digital[lang].get(code)
            item = {"declared": declared, "status": "not_in_source_index" if source_checks[f"pocket_index_{lang}"]["status"]=="ok" else "source_unverified"}
            if declared and not args.skip_details:
                provider_code = declared["provider_code"]
                value, proof = fetch.get(f"{API}/{lang}/sets/{quote(safe_token(provider_code), safe='')}")
                item["evidence"] = proof
                if value is not None:
                    ids, status = detail_roster(value, provider_code, True)
                    item["status"] = status
                    if ids is not None:
                        remote = set(ids.values())
                        item.update(actual_roster_count=len(ids), exact_numbers=len(numbers & remote),
                                    missing_numbers=sorted(remote - numbers), extra_numbers=sorted(numbers - remote),
                                    duplicate_numbers=len(ids)-len(remote))
                else: item["status"] = proof["status"]
            row["tcgdex"][lang] = item
        if code in lcounts and not args.skip_details:
            html, proof = fetch.get(f"{LIMITLESS}/{quote(safe_token(code), safe='')}", "html")
            row["limitless_roster_evidence"] = proof
            if html is not None:
                roster = limitless_roster(html, code)
                row["limitless_actual_link_numbers"] = len(roster)
                row["limitless_roster_status"] = ("complete_link_roster" if len(roster) == lcounts[code]
                                                  else "partial_or_dynamic_links")
                if len(roster) == lcounts[code]:
                    row["limitless_missing_numbers"] = sorted(roster-numbers)
                    row["limitless_extra_numbers"] = sorted(numbers-roster)
        for lang, groups in latest.items():
            remote = groups.get(code)
            row["independent"][lang] = ({"roster_count": len(remote),
                "exact_numbers": len(remote & numbers), "missing_numbers": sorted(remote-numbers),
                "extra_numbers": sorted(numbers-remote)} if remote is not None else None)
        pocket_rows.append(row)

    english_only = [{"code": code, **row, "it_index_present": False,
                     "qa_it_metadata": bool(qa.get(("it-IT", code), {}).get("set"))}
                    for code,row in sorted(paper_maps["en"].items()) if code not in paper_maps["it"]]
    result = {"checked_at": utc(), "catalog_revision": manifests["revision"],
              "source_checks": source_checks, "previous_cardcorpus_report": jp_proof,
              "paper_sets": rows, "english_only_set_candidates_not_verified_italian_release": english_only,
              "english_alternate_checks": english_alternate_checks, "missing_detail_probe_budget": budget,
              "missing_detail_probed": len(missing_details),
              "pocket": {"sets": pocket_rows, "independent_latest_ref": latest_ref,
                         "latest_release_published_at": source_release.get("published_at") if isinstance(source_release, dict) else None}}
    json_write(output / "coverage.json", result)
    json_write(output / "provider-paper-rosters.json", all_details)
    csv_fields = ["language","code","name","series","release_date","coverage_class",
                  "provider_index_status","provider_detail_status","provider_declared_official","provider_declared_total",
                  "provider_roster_count","bundle_metadata","qa_metadata","bundle_raw_rows","qa_raw_rows","qa_synthetic_rows",
                  "bundle_public_rows","qa_public_rows","bundle_source_ids","qa_source_ids","bundle_collector_keys","qa_collector_keys",
                  "bundle_ambiguous_collector_keys","qa_ambiguous_collector_keys","bundle_invalid_identity_rows","qa_invalid_identity_rows",
                  "bundle_expected_numbers","qa_expected_numbers","qa_exact_roster_ids","qa_missing_exact_slots",
                  "qa_numeric_alias_candidates","qa_ambiguous_number_candidates","qa_exact_id_number_conflicts",
                  "bundle_missing_exact_slots","bundle_missing_metadata","qa_missing_metadata","cardcorpus_previous_status",
                  "cardcorpus_roster_count","cardcorpus_structurally_complete"]
    with (output/"paper-set-coverage.csv").open("w",encoding="utf-8",newline="") as file:
        writer=csv.DictWriter(file,fieldnames=csv_fields);writer.writeheader()
        for row in rows:
            flat={k:row.get(k) for k in csv_fields if k in row}
            d=row.get("provider_index") or {}
            flat["provider_declared_official"]=d.get("official");flat["provider_declared_total"]=d.get("total")
            for layer in ("bundle","qa"):
                for k,v in row[layer].items():
                    if f"{layer}_{k}" in csv_fields:flat[f"{layer}_{k}"]=v
                flat[f"{layer}_missing_metadata"]=not row[layer]["metadata"]
                totals=[v for v in (row[layer]["official"],row[layer]["total"]) if isinstance(v,int)]
                flat[f"{layer}_expected_numbers"]=max(totals) if totals else None
                compare=row.get(f"provider_vs_{layer}")
                if compare is not None:
                    flat[f"{layer}_missing_exact_slots"]=len(compare["missing_exact_slots"])
                    if layer=="qa":
                        flat["qa_exact_roster_ids"]=compare["exact_provider_ids"]
                        flat["qa_numeric_alias_candidates"]=len(compare["alias_candidates"])
                        flat["qa_ambiguous_number_candidates"]=len(compare["ambiguous_number_candidates"])
                        flat["qa_exact_id_number_conflicts"]=len(compare["exact_ids_different_number"])
            previous=row.get("alternate_cardcorpus_previous",{})
            flat["cardcorpus_previous_status"]=previous.get("status")
            flat["cardcorpus_roster_count"]=previous.get("rosterCount")
            flat["cardcorpus_structurally_complete"]=previous.get("coverage",{}).get("structurally_complete")
            writer.writerow(flat)
    with (output/"pocket-set-coverage.csv").open("w",encoding="utf-8",newline="") as file:
        fields=["code","bundle_numbers","limitless_declared_count","limitless_actual_link_numbers",
                "limitless_roster_status","limitless_missing_numbers",
                "tcgdex_it_declared","tcgdex_it_actual","tcgdex_it_missing_numbers","tcgdex_it_status",
                "tcgdex_en_declared","tcgdex_en_actual","tcgdex_en_missing_numbers","tcgdex_en_status",
                "tcgdex_ja_declared","tcgdex_ja_actual","tcgdex_ja_missing_numbers","tcgdex_ja_status",
                "independent_en_count","independent_en_missing","independent_it_count","independent_it_missing"]
        writer=csv.DictWriter(file,fieldnames=fields);writer.writeheader()
        for row in pocket_rows:
            flat={"code": row["code"],"bundle_numbers":(row.get("bundle") or {}).get("count")}
            flat.update({k:row.get(k) for k in fields if k.startswith("limitless_") and k in row})
            for lang,item in row["tcgdex"].items():
                flat[f"tcgdex_{lang}_declared"]=(item.get("declared") or {}).get("total")
                flat[f"tcgdex_{lang}_actual"]=item.get("actual_roster_count")
                flat[f"tcgdex_{lang}_missing_numbers"]=len(item["missing_numbers"]) if "missing_numbers" in item else None
                flat[f"tcgdex_{lang}_status"]=item["status"]
            for lang,item in row["independent"].items():
                if item:flat[f"independent_{lang}_count"]=item["roster_count"];flat[f"independent_{lang}_missing"]=len(item["missing_numbers"])
            writer.writerow(flat)
    print(f"Coverage complete: {len(rows)} paper set keys, {len(pocket_rows)} Pocket sets", flush=True)


if __name__ == "__main__":
    main()
