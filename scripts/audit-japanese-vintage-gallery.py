#!/usr/bin/env python3
"""Find verified direct artwork for missing Japanese catalog slots.

Source pages are Japanese set galleries whose displayed checklist is TCGdex
and whose original scans are attributed to TCG Collector. Match complete
set identity, number and normalized display name. Multiple physical finishes
are reported separately; never project an unqualified scan to every edition.
Downloads go to an ignored cache; only evidence and URL metadata are outputs.
"""
import argparse
import collections
import hashlib
import html.parser
import json
import re
import sqlite3
import subprocess
import time
import unicodedata
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

GALLERIES = {
    "PMCG1": "expansion-pack", "PMCG3": "mystery-of-the-fossils",
    "PMCG5": "leaders-stadium", "PMCG6": "challenge-from-the-darkness",
    "neo1": "neo-genesis", "neo2": "neo-discovery",
    "neo3": "neo-revelation", "neo4": "neo-destiny",
}
SITE = "https://www.satoshifinds.org/book/jp/"
CDN = "static.tcgcollector.com"
MAX_BYTES = 16 * 1024 * 1024


def normalize(text):
    return "".join(unicodedata.normalize("NFKC", text).casefold().split())


class GalleryParser(html.parser.HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.active = None
        self.entries = collections.defaultdict(list)

    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        if tag == "button" and re.fullmatch(r"card-\d+", attrs.get("id", "")):
            number = attrs["id"][5:]
            label = attrs.get("aria-label", "")
            match = re.fullmatch(r"(.*), No\. (\d+), Open in 3D, full screen", label)
            self.active = (number, match.group(1).strip()) if match and match.group(2) == number else None
        elif tag == "img" and self.active:
            src = attrs.get("src", "")
            query = urllib.parse.parse_qs(urllib.parse.urlparse(src).query)
            original = query.get("url", [])
            if len(original) == 1:
                url = urllib.parse.urlparse(original[0])
                if (url.scheme == "https" and url.hostname == CDN
                        and re.fullmatch(r"/content/images/(?:[0-9a-f]{2}/){3}[0-9a-f]{64}\.webp", url.path)
                        and not (url.query or url.fragment or url.username or url.password)):
                    self.entries[self.active[0]].append((self.active[1], original[0]))

    def handle_endtag(self, tag):
        if tag == "button":
            self.active = None


def get(url, cache, suffix):
    key = hashlib.sha256(url.encode()).hexdigest()
    path = cache / (key + suffix)
    if path.exists():
        return path
    time.sleep(0.35)
    with urllib.request.urlopen(url, timeout=20) as response:
        if response.status != 200:
            raise ValueError(f"HTTP {response.status}")
        # Redirecting to a new provider is not evidence that the asset is exact.
        if urllib.parse.urlparse(response.geturl()).hostname != urllib.parse.urlparse(url).hostname:
            raise ValueError("unexpected redirect")
        data = response.read(MAX_BYTES + 1)
        if len(data) > MAX_BYTES or not data:
            raise ValueError("empty or oversized response")
    path.write_bytes(data)
    return path


def decode(path):
    converted = path.with_suffix(".decoded.png")
    result = subprocess.run(["sips", "-s", "format", "png", str(path), "--out", str(converted)],
                            capture_output=True, timeout=20)
    if result.returncode or not converted.is_file():
        raise ValueError("image decode failed")
    # PNG IHDR: exact dimensions after full conversion.
    data = converted.read_bytes()
    if data[:8] != b"\x89PNG\r\n\x1a\n" or len(data) < 24:
        raise ValueError("not a decoded PNG")
    width, height = (int.from_bytes(data[x:x+4], "big") for x in (16, 20))
    if not (width >= 180 and height >= 250 and 0.60 < width/height < 0.82):
        raise ValueError(f"unexpected card aspect/dimensions {width}x{height}")
    return width, height


def run(args):
    args.cache.mkdir(parents=True, exist_ok=True)
    audit = json.loads(args.audit.read_text())
    missing = [row for row in audit["assets"] if row["kind"] == "card"
               and row["language"] == "ja-JP" and not row["candidates"]]
    db = sqlite3.connect(args.database.resolve().as_uri() + "?mode=ro&immutable=1", uri=True)
    db.row_factory = sqlite3.Row
    result = {"schemaVersion": 1, "source": "Satoshi Finds Japanese galleries / TCG Collector scans",
              "missingRows": len(missing), "sources": {}, "cards": {}}
    grouped = collections.defaultdict(list)
    for row in missing:
        card = db.execute("SELECT id, name, set_code, collector_number_numerator, foil_type, variant_id "
                          "FROM pokemon_card WHERE id=? AND language='ja-JP'", (row["id"],)).fetchone()
        if card is None:
            raise ValueError(f"missing database row {row['id']}")
        grouped[(card["set_code"], card["collector_number_numerator"])].append(dict(card))
    blocked = set()
    for (set_code, number), rows in sorted(grouped.items()):
        key = f"ja-JP|{set_code.lower()}|{int(number) if number.isdigit() else number.lower()}"
        record = {"rows": rows, "status": "noSupportedGallery"}
        result["cards"][key] = record
        slug = GALLERIES.get(set_code)
        if not slug:
            continue
        page = SITE + slug
        record["page"] = page
        if slug not in result["sources"]:
            try:
                raw = get(page, args.cache, ".html")
                parser = GalleryParser()
                parser.feed(raw.read_text(encoding="utf-8"))
                gallery = {n: sorted(set(items)) for n, items in parser.entries.items()}
                result["sources"][slug] = {"page": page, "sha256": hashlib.sha256(raw.read_bytes()).hexdigest(),
                                           "scanCount": len(gallery), "entries": gallery}
            except (OSError, ValueError, UnicodeError) as exc:
                result["sources"][slug] = {"page": page, "error": str(exc)}
        source = result["sources"][slug]
        label = f"{int(number):03d}" if number.isdigit() else number
        candidates = source.get("entries", {}).get(label, [])
        exact = [(name, url) for name, url in candidates
                 if all(normalize(row["name"]) == normalize(name) for row in rows)]
        if len(exact) != 1:
            record.update(status="missingOrConflictingIdentity", candidates=candidates)
            continue
        name, url = exact[0]
        record.update(name=name, url=url)
        if CDN in blocked:
            record["status"] = "providerBlocked"
            continue
        try:
            path = get(url, args.cache, ".webp")
            width, height = decode(path)
            record.update(status="verifiedSinglePrinting" if len(rows) == 1 else "decodedEditionUnconfirmed",
                          width=width, height=height, bytes=path.stat().st_size,
                          sha256=hashlib.sha256(path.read_bytes()).hexdigest())
        except urllib.error.HTTPError as exc:
            record.update(status="providerBlocked" if exc.code in (403, 429) else "httpError", http=exc.code)
            if exc.code in (403, 429):
                blocked.add(CDN)
        except (OSError, ValueError, subprocess.SubprocessError) as exc:
            record.update(status="invalidOrUnavailable", error=str(exc))
        # Persist every checked result so partial runs remain inspectable.
        args.report.write_text(json.dumps(result, ensure_ascii=False, sort_keys=True, indent=2) + "\n")
    args.report.write_text(json.dumps(result, ensure_ascii=False, sort_keys=True, indent=2) + "\n")
    overlay = {"schemaVersion": 1, "cards": {key: [row["url"]] for key, row in result["cards"].items()
                                              if row["status"] == "verifiedSinglePrinting"}, "branding": {}}
    args.output.write_text(json.dumps(overlay, ensure_ascii=False, sort_keys=True, separators=(",", ":")) + "\n")
    print(collections.Counter(row["status"] for row in result["cards"].values()))
    print(f"{len(overlay['cards'])} uniquely scoped direct artwork references")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("database", "audit", "cache", "report", "output"):
        parser.add_argument("--" + name, type=Path, required=True)
    run(parser.parse_args())


if __name__ == "__main__":
    main()
