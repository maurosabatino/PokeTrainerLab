#!/usr/bin/env python3
"""Replay reviewed exact-printing front references into existing artwork shards.

Only additive references. Source images are never versioned; pass --assets
with downloaded reviewed images named by URL basename to verify their hashes.
Existing variant artwork entries and unrelated shards remain unchanged.
"""
import argparse
import hashlib
import re
from pathlib import Path
from urllib.parse import urlparse
import catalog_layout as layout


def apply(root, entries, assets=None):
    changes = {}
    seen = set()
    for entry in entries:
        language, code, number = (entry[key] for key in ("artworkLanguage", "setCode", "number"))
        variant_id, url = entry["variantID"], entry["url"]
        if not number.isdigit() or not variant_id.startswith(f"{code}-{number}_{language}__"):
            raise ValueError(f"edition key mismatch: {variant_id}")
        if not all(entry.get(key) for key in ("identity", "sourcePage", "releaseEvidence", "finishCaveat")):
            raise ValueError("reviewed provenance is required")
        parsed = urlparse(url)
        if (parsed.scheme != "https" or parsed.netloc != "media.pokumon.com"
            or parsed.query or parsed.fragment
            or not re.fullmatch(r"/card-images/special-print-[0-9]{8}/[0-9]+[.]webp", parsed.path)):
            raise ValueError("not a reviewed direct special-print reference")
        digest = entry["sha256"]
        if not re.fullmatch(r"[a-f0-9]{64}", digest):
            raise ValueError("invalid evidence hash")
        if assets and hashlib.sha256((assets / Path(parsed.path).name).read_bytes()).hexdigest() != digest:
            raise ValueError(f"reviewed asset bytes changed: {url}")
        shard_path = root / layout.artwork_path(language, code)
        shard = changes.setdefault(shard_path, layout.read(shard_path))
        normalized = str(int(number))
        key = f"{language}|{code}|{normalized}|{variant_id}"
        if key in seen:
            raise ValueError(f"duplicate evidence: {key}")
        seen.add(key)
        existing = shard["printings"].setdefault(key, [])
        if existing and existing != [url]:
            raise ValueError(f"conflicting printing image: {key}")
        shard["printings"][key] = [url]
    for path, shard in changes.items():
        layout.write(path, layout.encode(shard))
    layout.refresh_index(root)
    return len(seen)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--evidence", required=True, type=Path)
    parser.add_argument("--assets", required=True, type=Path)
    args = parser.parse_args()
    evidence = layout.read(args.evidence)
    if evidence["schemaVersion"] != 1:
        raise ValueError("unsupported evidence schema")
    print(f"{apply(layout.CATALOG, evidence['entries'], args.assets)} reviewed printing(s)")


if __name__ == "__main__":
    main()
