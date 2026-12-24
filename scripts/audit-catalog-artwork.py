#!/usr/bin/env python3
"""Read-only, resumable audit of actual app-resolved catalog artwork.

Input comes from PokeTrainerDataCLI audit-artwork-inventory; no URL guessing,
no ownership queries, no credentials. All downloads are bounded RAM-only
streams. Each real HTTP asset is checked once per snapshot, including exact
TCGL bundle/texture identities and separately recorded saved-device cache.
Requires Pillow==12.2.0 (AVIF enabled), UnityPy==1.25.4 for TCGL. Provider
denials/throttling stop further requests to that provider for this run.
"""
import argparse
from collections import Counter, defaultdict, deque
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass, field
from datetime import datetime, timezone
import csv
import hashlib
import io
import json
from pathlib import Path
import sqlite3
import threading
import time
from urllib.error import HTTPError, URLError
from urllib.parse import urldefrag, urlsplit
from urllib.request import build_opener, HTTPRedirectHandler, Request

from PIL import Image, features

ROOT = Path(__file__).resolve().parents[1]
MAX_IMAGE_BYTES = 12 * 1024 * 1024
MAX_BUNDLE_BYTES = 16 * 1024 * 1024
MAX_PIXELS = 25_000_000
Image.MAX_IMAGE_PIXELS = MAX_PIXELS
PROVIDER_STOP = (401, 403, 429)
SUCCESS = "available"
DEFINITE_FAILURES = {"missing", "invalid_image", "invalid_bundle", "invalid_reference"}
NOW = lambda: datetime.now(timezone.utc).isoformat()


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def json_atomic(path, data):
    tmp = path.with_suffix(path.suffix + ".tmp")
    tmp.write_text(json.dumps(data, ensure_ascii=False, sort_keys=True, indent=2) + "\n")
    tmp.replace(path)


def safe_https(url):
    try:
        parts = urlsplit(url)
        return parts.scheme == "https" and bool(parts.hostname) and parts.username is None and parts.password is None and parts.port in (None, 443)
    except ValueError:
        return False


def source_url(url):
    # The only runtime region fragments are the publisher's two LEGEND halves.
    # All HTTP fragments are absent on the wire, but keep the exact row identity.
    return urldefrag(url)[0]


class SafeRedirect(HTTPRedirectHandler):
    def __init__(self, no_redirect=False):
        self.count = 0
        self.no_redirect = no_redirect

    def redirect_request(self, req, fp, code, msg, headers, newurl):
        self.count += 1
        if self.no_redirect or self.count > 5 or not safe_https(newurl):
            return None
        return super().redirect_request(req, fp, code, msg, headers, newurl)


def fetch(url, max_bytes, *, no_redirect=False):
    """GET exact public reference, preserve response status, cap bytes."""
    if not safe_https(url):
        return None, {"status": "invalid_reference", "reason": "not credential-free HTTPS"}
    request = Request(url, headers={"Accept": "*/*", "User-Agent": "PokeTrainerLab Catalog Artwork Audit/1.0"})
    try:
        with build_opener(SafeRedirect(no_redirect)).open(request, timeout=15) as response:
            status = response.status
            final_host = urlsplit(response.geturl()).hostname
            meta = {"http": status, "response_host": final_host}
            if status != 200:
                return None, dict(meta, status="inconclusive_http")
            length = response.headers.get("Content-Length")
            if length and length.isdecimal() and int(length) > max_bytes:
                return None, dict(meta, status="too_large", reason="Content-Length over cap")
            data = bytearray()
            while True:
                chunk = response.read(64 * 1024)
                if not chunk:
                    break
                data.extend(chunk)
                if len(data) > max_bytes:
                    return None, dict(meta, status="too_large", reason="stream over cap")
            return bytes(data), dict(meta, bytes=len(data))
    except HTTPError as exc:
        status = exc.code
        info = {"http": status, "response_host": urlsplit(exc.geturl()).hostname,
                "retry_after": exc.headers.get("Retry-After") if exc.headers else None}
        exc.close()
        if status in (404, 410):
            return None, dict(info, status="missing")
        if status in PROVIDER_STOP:
            return None, dict(info, status="provider_denied")
        return None, dict(info, status="inconclusive_http")
    except (TimeoutError, URLError, OSError) as exc:
        # Never record a response body or a URL from an exception.
        return None, {"status": "inconclusive_network", "reason": type(exc).__name__}


def decode_image(data):
    """Full pixel decode, bounded dimensions; no artwork retained."""
    try:
        with Image.open(io.BytesIO(data)) as im:
            w, h = im.size
            if w <= 0 or h <= 0 or w * h > MAX_PIXELS:
                return {"status": "too_large", "reason": "image dimensions over cap"}
            fmt = im.format
            im.load()
            return {"status": SUCCESS, "width": w, "height": h, "format": fmt,
                    "byte_sha256": sha(data), "bytes": len(data), "decoder": "Pillow full pixel load"}
    except Exception as exc:
        # Pillow may not support the same codec as Apple; keep decoder failure
        # distinct from definite HTTP missing and mark its exact reason.
        return {"status": "invalid_image", "reason": type(exc).__name__}


def cache_probe(url, cache):
    # Same SHA-256 filename as ImagePipeline.cacheFile.
    keys = [url]
    if urlsplit(url).scheme == "https" and urlsplit(url).fragment in ("ptl-m6a-151", "ptl-m6a-152"):
        keys.insert(0, source_url(url))
    for key in dict.fromkeys(keys):
        path = cache / sha(key.encode("utf-8"))
        try:
            if path.is_file() and not path.is_symlink() and path.stat().st_size <= MAX_IMAGE_BYTES:
                result = decode_image(path.read_bytes())
                return dict(result, source="qa_disk_cache")
        except OSError:
            pass
    return {"status": "not_cached"}


@dataclass
class Job:
    url: str
    kind: str = "image"
    refs: dict = field(default_factory=dict)
    priority: int = 0


def live_lookup(catalog, index):
    printings = {}
    shared = {}
    for entry in index.get("liveArtwork", []):
        descriptor = entry["file"]
        path = catalog / descriptor["path"]
        raw = path.read_bytes()
        if len(raw) != descriptor["size"] or sha(raw) != descriptor["sha256"]:
            raise ValueError(f"Live shard integrity mismatch {descriptor['path']}")
        shard = json.loads(raw)
        for base, printing in shard["entries"].items():
            printings[(shard["setCode"], base, printing["hash128"])] = (printing, shard.get("sharedComposite"))
        if shard.get("sharedComposite"):
            reference = shard["sharedComposite"]
            shared[reference["url"]] = reference
    return printings, shared


def classify_live_reference(url, printings):
    ref = urlsplit(url)
    parts = ref.path.strip("/").split("/")
    if ref.scheme != "ptl-tcgl" or ref.query or ref.fragment or len(parts) != 4:
        return None
    base, digest, variant, role = parts
    pair = printings.get((ref.netloc, base, digest))
    if not pair:
        return None
    printing, composite = pair
    if role == "front" and variant == "_shared":
        plan = printing["variants"][sorted(printing["variants"])[0]]
    elif role in ("whiteplate", "etch") and variant in printing["variants"]:
        plan = printing["variants"][variant]
        if not plan["foil" if role == "whiteplate" else "etch"]:
            return None
    else:
        return None
    return printing["url"], {"role": role, "asset": printing["asset"], "hash128": digest,
                             "plan": plan, "composite": composite}


def job_plan(inventory, catalog, index):
    printings, shared = live_lookup(catalog, index)
    jobs = {}
    invalid = {}
    def add(url, priority):
        if not url:
            return
        if urlsplit(url).scheme == "ptl-tcgl":
            identified = classify_live_reference(url, printings)
            if not identified:
                invalid[url] = {"status": "invalid_reference", "reason": "Live reference not in verified shard"}
                return
            source, ref = identified
            job = jobs.setdefault(source, Job(source, "live", {}, priority))
            job.priority = min(job.priority, priority)
            job.refs[url] = ref
            plan, composite = ref["plan"], ref["composite"]
            if ref["role"] == "whiteplate" and plan.get("compositeTexture") and composite:
                dependency = composite["url"]
                compositeJob = jobs.setdefault(dependency, Job(dependency, "shared", {}, -1))
                compositeJob.refs[dependency] = composite
            return
        if not safe_https(url):
            invalid[url] = {"status": "invalid_reference", "reason": "non-HTTPS candidate"}
            return
        source = source_url(url)
        job = jobs.setdefault(source, Job(source, "image", {}, priority))
        job.priority = min(job.priority, priority)
        job.refs[url] = {}
    # Start with current visible winners; alternates and masks get lower
    # priority so a time-limited run still covers as many cards as possible.
    for row in inventory["cards"]:
        increment = 0 if row["visible"] else 50
        for field in ("gridCandidates", "detailCandidates"):
            for i, url in enumerate(row[field]):
                add(url, increment + i)
        for field in ("live", "malie"):
            if row.get(field):
                for role in ("foil", "etch"):
                    add(row[field].get(role), increment + 20)
        for url in row.get("storedCandidates", []):
            add(url, increment + 10)
    for row in inventory["sets"]:
        for i, url in enumerate(row["candidates"]):
            add(url, i)
        # Separate raw logo/symbol evidence even when a series/parent fallback wins.
        add(row.get("logoURL"), 1)
        add(row.get("symbolURL"), 1)
    return jobs, invalid


def texture_bundle(raw):
    import UnityPy
    if UnityPy.__version__ != "1.25.4" or not raw.startswith(b"UnityFS\x00"):
        raise ValueError("invalid UnityFS card bundle")
    textures, materials = {}, {}
    for obj in UnityPy.load(raw).objects:
        if obj.type.name == "Texture2D":
            texture = obj.read()
            if texture.m_Name in textures:
                raise ValueError("duplicate texture")
            if texture.m_Width <= 0 or texture.m_Height <= 0 or texture.m_Width * texture.m_Height > MAX_PIXELS:
                raise ValueError("texture over pixel cap")
            textures[texture.m_Name] = texture
        elif obj.type.name == "MonoBehaviour":
            tree = obj.read_typetree()
            name = tree.get("m_Name", "")
            if name.startswith("MaterialManifest"):
                if name in materials:
                    raise ValueError("duplicate material")
                materials[name] = tree
    return textures, materials


def effect_matches(raw, expected):
    if raw == expected:
        return True
    if not isinstance(raw, str):
        return False
    return raw.removeprefix("HoloFoil_").removesuffix("_J").removesuffix("_Amplify") == expected


def decode_texture(texture):
    im = texture.image
    im.load()
    return {"status": SUCCESS, "width": im.width, "height": im.height,
            "format": f"Unity Texture2D {texture.m_TextureFormat}",
            "pixel_sha256": sha(im.convert("RGBA").tobytes()),
            "decoder": "UnityPy decoded exact manifest texture (native renderer not invoked)"}


def decode_live(job, raw, shared_results):
    """Verify the exact front/material/finish named by the app's Live shard."""
    base_meta = {"bytes": len(raw), "bundle_sha256": sha(raw)}
    try:
        textures, materials = texture_bundle(raw)
        decoded = {}
        if job.kind == "shared":
            reference = next(iter(job.refs.values()))
            if sha(raw) != reference["sha256"]:
                raise ValueError("shared bundle SHA mismatch")
            required = ("TEX_SVPokeBall", "TEX_SVMasterBall")
            info = {}
            for name in required:
                info[name] = decode_texture(textures[name])
            return {job.url: dict(base_meta, status=SUCCESS, patterns=info)}
        for url, ref in job.refs.items():
            try:
                role, plan, asset = ref["role"], ref["plan"], ref["asset"]
                if role == "front":
                    if not any(material.get("_c") == asset for material in materials.values()):
                        raise ValueError("manifest lacks matching front")
                    texture_name = asset
                else:
                    material = materials[plan["material"]]
                    if material.get("_c") != asset or not effect_matches(material.get("_f"), plan["effect"]):
                        raise ValueError("material identity/effect mismatch")
                    if plan["foil"] and not material.get("_w"):
                        raise ValueError("expected whiteplate unavailable")
                    if plan["etch"] and not material.get("_e"):
                        raise ValueError("expected etch unavailable")
                    texture_name = material.get("_w" if role == "whiteplate" else "_e")
                    if role == "whiteplate" and plan.get("compositeTexture"):
                        expected = plan["compositeTexture"]
                        reference = ref["composite"]
                        if material.get("_cc") != expected or not reference:
                            raise ValueError("composite material mismatch")
                        dependency = shared_results.get(reference["url"], {})
                        if dependency.get("status") != SUCCESS or expected not in dependency.get("patterns", {}):
                            decoded[url] = dict(base_meta, status="inconclusive_dependency", reason="shared laminate not verified")
                            continue
                        # Both components decoded and dimensions validated;
                        # compositing is performed on-device, not in this audit.
                if texture_name not in textures:
                    raise ValueError("missing exact texture")
                if texture_name not in decoded:
                    decoded[texture_name] = decode_texture(textures[texture_name])
                decoded[url] = dict(base_meta, **decoded[texture_name], role=role, texture=texture_name)
            except Exception as exc:
                decoded[url] = dict(base_meta, status="invalid_bundle", reason=f"{type(exc).__name__}: {str(exc)[:100]}")
        return {url: decoded[url] for url in job.refs}
    except Exception as exc:
        return {url: dict(base_meta, status="invalid_bundle", reason=type(exc).__name__) for url in job.refs}


class Checkpoint:
    def __init__(self, path, inventory_hash, catalog_hash):
        self.db = sqlite3.connect(path, timeout=30, check_same_thread=False)
        self.lock = threading.RLock()
        self.db.execute("PRAGMA journal_mode=WAL")
        self.db.execute("PRAGMA synchronous=NORMAL")
        self.db.executescript("""
            CREATE TABLE IF NOT EXISTS meta (key TEXT PRIMARY KEY, value TEXT NOT NULL);
            CREATE TABLE IF NOT EXISTS jobs (url TEXT PRIMARY KEY, host TEXT NOT NULL, kind TEXT NOT NULL, status TEXT NOT NULL, checkedAt TEXT NOT NULL);
            CREATE TABLE IF NOT EXISTS candidates (url TEXT PRIMARY KEY, sourceURL TEXT NOT NULL, resultJSON TEXT NOT NULL);
            CREATE TABLE IF NOT EXISTS host_stop (host TEXT PRIMARY KEY, resultJSON TEXT NOT NULL);
        """)
        for key, value in (("inventory_sha256", inventory_hash), ("catalog_sha256", catalog_hash)):
            old = self.db.execute("SELECT value FROM meta WHERE key=?", (key,)).fetchone()
            if old and old[0] != value:
                raise ValueError("checkpoint belongs to another inventory/catalog; choose a different output")
            self.db.execute("INSERT OR REPLACE INTO meta VALUES (?,?)", (key, value))
        self.db.commit()
        self.done = {r[0] for r in self.db.execute("SELECT url FROM jobs")}
        self.stops = {r[0]: json.loads(r[1]) for r in self.db.execute("SELECT host,resultJSON FROM host_stop")}
        self.results = {r[0]: json.loads(r[1]) for r in self.db.execute("SELECT url,resultJSON FROM candidates")}
        self.job_status = Counter({r[0]: r[1] for r in self.db.execute("SELECT status,count(*) FROM jobs GROUP BY status")})
        self.pending = 0

    def stop_host(self, host, meta):
        with self.lock:
            if host and host not in self.stops:
                notice = dict(meta, stoppedAt=NOW())
                self.stops[host] = notice
                self.db.execute("INSERT OR REPLACE INTO host_stop VALUES (?,?)", (host, json.dumps(notice)))
                self.db.commit()
                print(f"Provider stopped: {host}, HTTP {meta.get('http')}", flush=True)

    def put(self, job, results):
        host = urlsplit(job.url).hostname or ""
        summary = SUCCESS if all(r.get("status") == SUCCESS for r in results.values()) else (
            "partial" if any(r.get("status") == SUCCESS for r in results.values()) else next(iter(results.values())).get("status", "inconclusive")
        )
        with self.lock:
            now = NOW()
            self.db.execute("INSERT OR REPLACE INTO jobs VALUES (?,?,?,?,?)", (job.url, host, job.kind, summary, now))
            for url, result in results.items():
                entry = dict(result, sourceURL=job.url, checkedAt=now, provider=host)
                self.db.execute("INSERT OR REPLACE INTO candidates VALUES (?,?,?)", (url, job.url, json.dumps(entry, ensure_ascii=False)))
                self.results[url] = entry
            self.done.add(job.url)
            self.job_status[summary] += 1
            self.pending += 1
            if self.pending >= 20:
                self.db.commit()
                self.pending = 0

    def invalid(self, results):
        with self.lock:
            for url, result in results.items():
                entry = dict(result, sourceURL=url, checkedAt=NOW(), provider=urlsplit(url).netloc)
                self.db.execute("INSERT OR REPLACE INTO candidates VALUES (?,?,?)", (url, url, json.dumps(entry)))
                self.results[url] = entry
            self.db.commit()

    def flush(self):
        with self.lock:
            self.db.commit()
            self.pending = 0


class HostGate:
    def __init__(self, host, interval, checkpoint):
        self.host = host
        self.interval = interval
        self.checkpoint = checkpoint
        self.lock = threading.Lock()
        self.next = 0.0

    def wait(self):
        with self.lock:
            if self.host in self.checkpoint.stops:
                return False
            now = time.monotonic()
            delay = max(0, self.next - now)
            if delay:
                time.sleep(delay)
            self.next = time.monotonic() + self.interval
            return self.host not in self.checkpoint.stops


def result_status(candidates, results):
    if not candidates:
        return "missing_reference", None
    cached = None
    any_unknown = False
    for url in candidates:
        result = results.get(url, {"status": "unchecked"})
        status = result.get("status")
        if status == SUCCESS:
            return SUCCESS, url
        if cached is None and result.get("cache", {}).get("status") == SUCCESS:
            cached = url
        if status not in DEFINITE_FAILURES:
            any_unknown = True
    if cached:
        return "cached_only", cached
    if any_unknown:
        return "inconclusive", None
    return "unavailable", None


def language_result(row, url):
    if not url:
        return None
    for source in ("live", "malie"):
        if (row.get(source) or {}).get("front") == url:
            return "exact_declared"
    stored = row.get("storedCandidates", [])
    language = row.get("storedArtworkLanguage")
    if url in stored:
        if stored.index(url) > 0:
            return "english_fallback" if row["language"] != "en-US" else "exact_declared"
        if language:
            return "exact_declared" if language == row["language"] else ("english_fallback" if language == "en-US" else "other_language")
    parsed = urlsplit(url)
    if parsed.hostname == "assets.tcgdex.net":
        segment = parsed.path.split("/")[1].lower()
        if segment == row["language"].split("-")[0].lower():
            return "exact_declared"
        if segment == "en":
            return "english_fallback" if row["language"] != "en-US" else "exact_declared"
    # Pocket may use English artwork when localized image is absent; the
    # inventory records the localized/English order and declaration.
    return "catalog_reference_language_unverified"


def branding_role(url):
    path = urlsplit(url).path.lower()
    name = path.rsplit("/", 1)[-1]
    if "symbol" in name:
        return "symbol"
    if "logo" in name or "wordmark" in name:
        return "logo"
    return "branding"


def evaluate(inventory, results):
    counts = defaultdict(Counter)
    rows = []
    collision_sources = defaultdict(set)
    for card in inventory["cards"]:
        scope = f"{card['catalog']}|{card['language']}|{'visible' if card['visible'] else 'hidden_alias'}"
        gs, gw = result_status(card["gridCandidates"], results)
        ds, dw = result_status(card["detailCandidates"], results)
        gl, dl = language_result(card, gw), language_result(card, dw)
        counts[scope]["records"] += 1
        counts[scope][f"grid:{gs}"] += 1
        counts[scope][f"detail:{ds}"] += 1
        if gl:
            counts[scope][f"grid_language:{gl}"] += 1
        if dl:
            counts[scope][f"detail_language:{dl}"] += 1
        if gs != ds:
            counts[scope]["grid_detail_status_mismatch"] += 1
        if gs == ds == SUCCESS and gl != dl:
            counts[scope]["grid_detail_language_mismatch"] += 1
        masks = []
        for field in ("live", "malie"):
            source = card.get(field) or {}
            for role in ("foil", "etch"):
                url = source.get(role)
                if url:
                    status = results.get(url, {}).get("status", "unchecked")
                    counts[scope][f"{field}_{role}:{status}"] += 1
                    masks.append({"source": field, "role": role, "url": url, "status": status})
        for url in card["gridCandidates"] + card["detailCandidates"]:
            if urlsplit(url).scheme == "https":
                # Language variants and finishes share one numbered printing;
                # distinct set/number/catalog sharing a front deserve review.
                collision_sources[url].add((card["catalog"], card["set"].lower(), card["number"].lstrip("0") or "0"))
        rows.append(dict(catalog=card["catalog"], kind="card", id=card["id"], language=card["language"],
                         set=card["set"], number=card["number"], name=card["name"], visible=card["visible"],
                         grid_status=gs, grid_winner=gw, grid_language=gl, detail_status=ds, detail_winner=dw,
                         detail_language=dl, grid_candidates=card["gridCandidates"], detail_candidates=card["detailCandidates"],
                         material_checks=masks, stored_front=card.get("storedFront")))
    for expansion in inventory["sets"]:
        scope = f"{expansion['catalog']}|{expansion['language']}|branding"
        all_urls = list(dict.fromkeys(expansion["candidates"] + [u for u in (expansion.get("logoURL"), expansion.get("symbolURL")) if u]))
        status, winner = result_status(expansion["candidates"], results)
        logos = [u for u in all_urls if u == expansion.get("logoURL") or branding_role(u) == "logo"]
        symbols = [u for u in all_urls if u == expansion.get("symbolURL") or branding_role(u) == "symbol"]
        logo_status, logo_winner = result_status(logos, results)
        symbol_status, symbol_winner = result_status(symbols, results)
        counts[scope]["sets"] += 1
        counts[scope][f"branding:{status}"] += 1
        counts[scope][f"logo:{logo_status}"] += 1
        counts[scope][f"symbol:{symbol_status}"] += 1
        rows.append(dict(catalog=expansion["catalog"], kind="branding", id=expansion["code"],
                         language=expansion["language"], set=expansion["code"], number="", name=expansion["name"], visible=True,
                         grid_status=status, grid_winner=winner, grid_language=None, detail_status=status,
                         detail_winner=winner, detail_language=None, grid_candidates=expansion["candidates"],
                         detail_candidates=expansion["candidates"], material_checks=[],
                         logo_status=logo_status, logo_winner=logo_winner, logo_candidates=logos,
                         symbol_status=symbol_status, symbol_winner=symbol_winner, symbol_candidates=symbols))
    collisions = [{"url": url, "printing_identities": sorted(values)} for url, values in collision_sources.items() if len(values) > 1]
    return counts, rows, collisions


def summary_report(inventory, checkpoint, jobs, output, state, *, full=False):
    with checkpoint.lock:
        results = dict(checkpoint.results)
        stops = dict(checkpoint.stops)
        done = len(checkpoint.done)
        job_status = dict(checkpoint.job_status)
    counts, rows, collisions = evaluate(inventory, results)
    by_host = defaultdict(Counter)
    for url, info in results.items():
        by_host[info.get("provider", urlsplit(url).netloc)][info["status"]] += 1
    summary = {"state": state, "generatedAt": NOW(), "catalogRevision": inventory["catalogRevision"],
               "physical_raw": inventory["rawPhysicalCount"], "physical_visible": inventory["visiblePhysicalCount"],
               "pocket": sum(c["catalog"] == "pocket" for c in inventory["cards"]), "sets": len(inventory["sets"]),
               "network_jobs_planned": len(jobs), "network_jobs_completed": done, "job_counts": job_status,
               "candidate_status_counts": dict(Counter(x["status"] for x in results.values())),
               "counts_by_scope": {key: dict(value) for key, value in counts.items()},
               "counts_by_host": {key: dict(value) for key, value in by_host.items()},
               "provider_stops": stops, "potential_cross_print_url_collisions": len(collisions),
               "note": "Scope is the exact current QA database plus bundled Pocket; all raw aliases checked, visible rows separate. URL/decoder proof is not an OCR proof of card language/content."}
    json_atomic(output / "summary.json", summary)
    lines = ["# Audit delle immagini Poké TrainerLab", "", f"Stato: **{state}** · {summary['generatedAt']}",
             f"Revisione catalogo: `{inventory['catalogRevision']}`",
             f"Physical: {summary['physical_raw']:,} record grezzi, {summary['physical_visible']:,} visibili. Pocket: {summary['pocket']:,}. Espansioni: {summary['sets']}.",
             f"Risorse HTTP/Unity deduplicate: {done:,} / {len(jobs):,} elaborate.",
             "", "## Copertura per catalogo, lingua e superficie",
             "", "| Ambito | Record | Griglia online | Dettaglio online | Assenti griglia | Inconclusivi griglia | Solo cache griglia |",
             "|---|---:|---:|---:|---:|---:|---:|"]
    for scope, c in sorted(counts.items()):
        if scope.endswith("|branding"):
            continue
        lines.append(f"| {scope.replace('|',' / ')} | {c['records']} | {c['grid:available']} | {c['detail:available']} | {c['grid:unavailable'] + c['grid:missing_reference']} | {c['grid:inconclusive']} | {c['grid:cached_only']} |")
    lines += ["", "## Branding", "", "| Ambito | Set | Branding online | Logo candidato online | Simbolo candidato online | Inconclusivi branding |",
              "|---|---:|---:|---:|---:|---:|"]
    for scope,c in sorted(counts.items()):
        if scope.endswith("|branding"):
            lines.append(f"| {scope.replace('|',' / ')} | {c['sets']} | {c['branding:available']} | {c['logo:available']} | {c['symbol:available']} | {c['branding:inconclusive']} |")
    lines += ["", "## Limiti e prossime azioni", "",
              "- Le URL con risposta 404/410 sono assenze verificate; 401/403/429, timeout e errori transitori restano inconclusivi. Nessun bypass o riutilizzo di vecchie prove come disponibilità online.",
              "- Il download è limitato in RAM; Pillow effettua il decode completo, UnityPy verifica texture e materiali esatti del manifest Live. Il compositing/renderer nativo non viene invocato: i relativi componenti sono verificati separatamente.",
              "- Il fallback inglese dichiarato e la lingua non verificata sono conteggiati separatamente nel JSON; le immagini non sono sottoposte a OCR.",
              "- Logo/simbolo sono candidati distinti: un branding visibile tramite simbolo, parent/serie o confezione non dimostra l'esistenza del logo originale.",
              f"- {len(collisions)} URL condivisi tra identità distinte richiedono riscontro puntuale; non sono automaticamente errori.",
              "- Per recuperare assenze reali, cercare fonti esatte per set/numero/lingua/finitura; per gli inconclusivi, ripetere soltanto quando il provider consente l'accesso."]
    if stops:
        lines += ["", "### Provider che hanno interrotto l'audit", ""]
        lines += [f"- {host}: HTTP {reason.get('http')}, Retry-After {reason.get('retry_after') or 'non dichiarato'}" for host, reason in sorted(stops.items())]
    lines += ["", "File dettagliati: `summary.json`, `progress.json`, `checks.sqlite`, `all-records.csv`, `anomalies.csv`, `anomalies.jsonl`, `url-collisions.json`."]
    path = output / "SUMMARY.md"
    tmp = path.with_suffix(".tmp"); tmp.write_text("\n".join(lines)+"\n"); tmp.replace(path)
    if full:
        fields = ["catalog","kind","id","language","set","number","name","visible","grid_status","grid_winner","grid_language",
                  "detail_status","detail_winner","detail_language","logo_status","logo_winner","symbol_status","symbol_winner",
                  "grid_candidates","detail_candidates","logo_candidates","symbol_candidates","material_checks","stored_front","candidate_evidence"]
        with (output / "all-records.csv").open("w", newline="") as all_file, (output / "anomalies.csv").open("w",newline="") as anomaly_file, (output / "anomalies.jsonl").open("w") as jsonfile:
            writers = [csv.DictWriter(f, fieldnames=fields, extrasaction="ignore") for f in (all_file, anomaly_file)]
            for writer in writers: writer.writeheader()
            for row in rows:
                references = set(row.get("grid_candidates",[]) + row.get("detail_candidates",[]) + row.get("logo_candidates",[]) + row.get("symbol_candidates",[]))
                references.update(m["url"] for m in row["material_checks"])
                evidence = {url: results.get(url, {"status":"unchecked"}) for url in sorted(references)}
                row["candidate_evidence"] = evidence
                flat = {key: json.dumps(value, ensure_ascii=False, sort_keys=True) if isinstance(value, (list, dict)) else value for key,value in row.items()}
                writers[0].writerow(flat)
                issue = row["grid_status"] != SUCCESS or row["detail_status"] != SUCCESS or row.get("grid_language") == "english_fallback" or row.get("detail_language") == "english_fallback" or row.get("grid_language") != row.get("detail_language")
                issue = issue or any(check["status"] != SUCCESS for check in row["material_checks"])
                if row["kind"] == "branding":
                    issue = issue or row["logo_status"] != SUCCESS or (row["catalog"] != "pocket" and row["symbol_status"] != SUCCESS)
                if issue:
                    writers[1].writerow(flat); jsonfile.write(json.dumps(row, ensure_ascii=False, sort_keys=True)+"\n")
        json_atomic(output / "url-collisions.json", collisions)
    return summary


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--inventory", type=Path, required=True)
    parser.add_argument("--catalog", type=Path, required=True, help="Installed verified Catalog directory")
    parser.add_argument("--cache", type=Path, required=True, help="QA ImageCache directory (read-only)")
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--deadline", required=True, help="ISO timestamp with timezone")
    parser.add_argument("--global-workers", type=int, default=8, choices=range(1,9))
    parser.add_argument("--report-only", action="store_true")
    args = parser.parse_args()
    output = args.output.resolve()
    if not output.is_relative_to((ROOT / "build").resolve()):
        raise ValueError("audit output must remain under ignored build/")
    output.mkdir(parents=True, exist_ok=True)
    raw_inventory = args.inventory.read_bytes()
    inventory = json.loads(raw_inventory)
    catalog_raw = (args.catalog / "index.json").read_bytes()
    index = json.loads(catalog_raw)
    if index["revision"] != inventory["catalogRevision"]:
        raise ValueError("inventory and installed bundled catalog differ")
    deadline = datetime.fromisoformat(args.deadline)
    if deadline.tzinfo is None:
        raise ValueError("deadline must specify timezone")
    jobs, invalid = job_plan(inventory, args.catalog, index)
    checkpoint = Checkpoint(output / "checks.sqlite", sha(raw_inventory), sha(catalog_raw))
    checkpoint.invalid(invalid)
    if args.report_only:
        summary_report(inventory, checkpoint, jobs, output, "partial report from checkpoint", full=True)
        return
    print(f"Inventory: {len(inventory['cards'])} cards, {len(inventory['sets'])} sets; {len(jobs)} deduplicated HTTP jobs; {len(checkpoint.done)} resumed", flush=True)
    global_gate = threading.BoundedSemaphore(args.global_workers)
    shared_results = {url: result for url,result in checkpoint.results.items() if result.get("patterns")}
    queues = defaultdict(deque)
    for job in sorted(jobs.values(), key=lambda job: (job.priority, job.url)):
        if job.url not in checkpoint.done:
            queues[urlsplit(job.url).hostname].append(job)
    queue_lock = threading.Lock()
    finished = threading.Event()
    started = time.monotonic()

    def process(job):
        host = urlsplit(job.url).hostname
        if host in checkpoint.stops:
            meta = {"status": "provider_blocked", "reason": f"provider previously returned HTTP {checkpoint.stops[host].get('http')}"}
            raw = None
        else:
            raw, meta = fetch(job.url, MAX_IMAGE_BYTES if job.kind == "image" else MAX_BUNDLE_BYTES,
                              no_redirect=job.kind != "image")
            if meta.get("status") == "provider_denied":
                checkpoint.stop_host(host, meta)
                checkpoint.stop_host(meta.get("response_host"), meta)
        if raw is None:
            results = {url: dict(meta) for url in job.refs}
        elif job.kind == "image":
            decoded = dict(meta, **decode_image(raw))
            results = {url: dict(decoded) for url in job.refs}
        else:
            results = {url: dict(meta, **result) for url,result in decode_live(job, raw, shared_results).items()}
            if job.kind == "shared":
                shared_results[job.url] = results[job.url]
        for url, result in results.items():
            if result.get("status") != SUCCESS:
                result["cache"] = cache_probe(url, args.cache)
        checkpoint.put(job, results)

    # Per-provider worker limits: 2–3 concurrent for high-volume static art,
    # one for Live bundles (which also preserves shared laminate ordering).
    def limits(host):
        if host == "cdn.studio-prod.pokemon.com": return 1, 0.75
        if host in ("assets.tcgdex.net", "images.pokemontcg.io"): return 3, 0.30
        if host in ("cdn.malie.io", "img.cardcorpus.com", "cdn.pokemon-tcg.exchange"): return 2, 0.45
        return 1, 0.60

    gates = {host: HostGate(host, limits(host)[1], checkpoint) for host in queues}
    # Each worker only consumes its own provider queue; global permits limit
    # simultaneous streams across all hosts, no large executor backlog.
    def worker(host):
        while datetime.now(timezone.utc) < deadline:
            with queue_lock:
                if not queues[host]:
                    return
                job = queues[host].popleft()
            with global_gate:
                gates[host].wait()
                if datetime.now(timezone.utc) >= deadline:
                    return
                try:
                    process(job)
                except Exception as exc:
                    checkpoint.put(job, {url: {"status": "inconclusive_internal", "reason": type(exc).__name__} for url in job.refs})

    def reporter():
        last_summary = 0.0
        last_count = -1
        while not finished.is_set():
            checkpoint.flush()
            with checkpoint.lock:
                count = len(checkpoint.done)
                progress = {"state":"running", "updatedAt":NOW(), "jobs_completed":count,
                            "jobs_total":len(jobs), "candidate_results":len(checkpoint.results), "job_counts":dict(checkpoint.job_status),
                            "provider_stops":checkpoint.stops, "elapsed_seconds":int(time.monotonic()-started)}
            json_atomic(output / "progress.json", progress)
            if count != last_count:
                print(f"{count}/{len(jobs)} jobs; {progress['candidate_results']} candidate results", flush=True)
                last_count = count
            if time.monotonic() - last_summary >= 300:
                summary_report(inventory, checkpoint, jobs, output, "partial (running)")
                last_summary = time.monotonic()
            finished.wait(15)

    # First partial summary is durable before requests begin.
    summary_report(inventory, checkpoint, jobs, output, "partial (starting)")
    thread = threading.Thread(target=reporter, daemon=True); thread.start()
    try:
        with ThreadPoolExecutor(max_workers=sum(limits(host)[0] for host in queues) or 1) as pool:
            futures = [pool.submit(worker, host) for host in queues for _ in range(limits(host)[0])]
            for future in futures:
                future.result()
    finally:
        finished.set(); thread.join()
        checkpoint.flush()
        state = "complete" if len(checkpoint.done) == len(jobs) else "partial (deadline/interrupted; resume from checkpoint)"
        summary = summary_report(inventory, checkpoint, jobs, output, state, full=True)
        json_atomic(output / "progress.json", {"state":state,"updatedAt":NOW(),"jobs_completed":len(checkpoint.done),"jobs_total":len(jobs),
                                               "candidate_results":len(checkpoint.results),"provider_stops":checkpoint.stops})
        print(f"{state}: {len(checkpoint.done)}/{len(jobs)} jobs; {summary['candidate_status_counts']}", flush=True)


if __name__ == "__main__":
    main()
