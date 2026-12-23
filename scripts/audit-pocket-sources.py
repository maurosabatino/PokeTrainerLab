#!/usr/bin/env python3
"""Compare live TCGdex Pocket manifests with a versioned independent roster.

This is a metadata audit, not a bulk image downloader. Run with a selected
release tag (or commit SHA); the output includes SHA-256 for reproducibility.
"""
import argparse
import collections
import hashlib
import json
from pathlib import Path
from urllib.request import urlopen


def load(url):
    with urlopen(url, timeout=30) as response:
        raw = response.read(16 * 1024 * 1024 + 1)
    if len(raw) > 16 * 1024 * 1024:
        raise ValueError(f"Oversize manifest: {url}")
    return json.loads(raw), {"url": url, "sha256": hashlib.sha256(raw).hexdigest()}


def canonical_set(code):
    return code.replace("PROMO-", "P-") if code.startswith("PROMO-") else code


def card_keys(rows):
    keys = [(canonical_set(row["set"]), int(row["number"])) for row in rows]
    if len(set(keys)) != len(keys):
        raise ValueError("Duplicate Pocket set/collector-number key")
    return set(keys)


def audit(ref):
    base = f"https://raw.githubusercontent.com/flibustier/pokemon-tcg-pocket-database/{ref}/dist/"
    sources, tcgdex = {}, {}
    for lang in ("it", "en"):
        doc, sources[f"tcgdex_{lang}"] = load(f"https://api.tcgdex.net/v2/{lang}/series/tcgp")
        if doc.get("id") != "tcgp":
            raise ValueError("Wrong TCGdex series")
        tcgdex[lang] = {canonical_set(s["id"]): s["cardCount"]["total"] for s in doc["sets"]}
    sets, sources["roster_sets"] = load(base + "sets.json")
    cards, sources["roster_en"] = load(base + "cards.json")
    italian, sources["roster_it"] = load(base + "cards.it.json")
    en_keys, it_keys = card_keys(cards), card_keys(italian)
    if en_keys != it_keys:
        raise ValueError("Localized roster keys differ from English roster")
    counts = collections.Counter(key[0] for key in en_keys)
    definitions = {canonical_set(s["code"]): s for group in sets.values() for s in group}
    if set(counts) != set(definitions):
        raise ValueError("Roster set definitions differ from card keys")
    for code, count in counts.items():
        if definitions[code].get("count", count) != count:
            raise ValueError(f"Declared count differs from actual cards: {code}")
    result = {
        "sources": sources,
        "independent": {"sets": len(counts), "cards": len(en_keys),
                        "image_references": sum(bool(c.get("image")) for c in cards)},
        "tcgdex": {lang: {"sets": len(rows), "reported_cards": sum(rows.values()),
                           "missing_sets": sorted(set(counts) - set(rows)),
                           "count_differences": {code: counts[code] - rows[code] for code in sorted(set(counts) & set(rows)) if counts[code] != rows[code]}}
                   for lang, rows in tcgdex.items()},
        "per_set": dict(sorted(counts.items())),
    }
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source-ref", default="2.15.0", help="Pinned release tag or commit")
    parser.add_argument("--output", type=Path, help="Optional JSON path")
    args = parser.parse_args()
    result = json.dumps(audit(args.source_ref), ensure_ascii=False, indent=2, sort_keys=True) + "\n"
    if args.output:
        args.output.write_text(result, encoding="utf-8")
    else:
        print(result, end="")


if __name__ == "__main__":
    main()
