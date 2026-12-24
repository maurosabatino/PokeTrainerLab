#!/usr/bin/env python3
"""Fill absent public archetype IDs from the existing pinned, guarded Malie index.

No network, no re-export from a personal database, no changes to printing or
functional IDs. Exact provider ID + locale + deck-limit identity are required.
Within a printing, variant gameplay must agree; conflicting known archetypes
or an independently available Live manifest conflict reject the entire group.
Run only with the shared catalog writer lock/coordination; index published last.
"""
import argparse
import collections
import hashlib
import json
from pathlib import Path
import re
import sys

import catalog_layout

CROSSWALK = catalog_layout.DATA / "Resources/malie-reprints-v1.json"
LANGUAGES = {"it", "en", "fr", "es", "de", "pt"}
GAMEPLAY = (
    "card_type", "deck_limit_id", "pokemon_details_json", "trainer_details_json",
    "energy_details_json", "rule_marks_json", "rules_json",
)


def base_identity(row, language, code):
    identity = row["id"]
    marker = "_" + language
    if row["source_provider"] != "tcgDex" or row["variant_id"] != identity:
        return None
    if row["language"] != language or row["set_code"] != code or "__dex_" in identity:
        return None
    if language.split("-")[0] not in LANGUAGES or identity.count(marker) != 1:
        return None
    base, suffix = identity.split(marker)
    if base != code + "-" + row["collector_number_numerator"]:
        return None
    if suffix and (not suffix.startswith("__") or len(suffix) == 2):
        return None
    return base


def enrich(shard, crosswalk, live):
    language, code = shard["language"], shard["setCode"]
    groups = collections.defaultdict(list)
    for row in shard["cards"]:
        if base := base_identity(row, language, code):
            groups[base].append(row)
    changed = []
    rejected = []
    corroborated = 0
    for base, rows in groups.items():
        expected = crosswalk.get(base)
        missing = [row for row in rows if row["archetype_id"] is None]
        if not expected or not missing:
            continue
        if not isinstance(expected, list) or len(expected) != 2:
            raise ValueError(f"Malformed crosswalk entry: {base}")
        deck_limit, archetype = expected
        if not re.fullmatch("0x[0-9a-f]{8}", archetype):
            raise ValueError(f"Malformed archetype: {base}")
        if any(row["deck_limit_id"] != deck_limit for row in rows):
            rejected.append((base, "canonical identity"))
            continue
        gameplay = {catalog_layout.encode([row[field] for field in GAMEPLAY]) for row in rows}
        if len(gameplay) != 1 or any(row["archetype_id"] not in (None, archetype) for row in rows):
            rejected.append((base, "variant gameplay or conflicting known archetype"))
            continue
        independent = live.get(base)
        if independent and (independent["deckLimitID"] != deck_limit or independent["archetypeID"] != archetype):
            rejected.append((base, "Live identity conflict"))
            continue
        for row in missing:
            row["archetype_id"] = archetype
            changed.append(row["id"])
            corroborated += independent is not None
    return changed, rejected, corroborated


def plan(root, crosswalk):
    paper = root / "paper"
    manifest = catalog_layout.read(paper / catalog_layout.PHYSICAL_MANIFEST)
    output = {}
    report = {"changed": 0, "liveCorroborated": 0, "shards": {}, "rejected": []}
    for desc in manifest["shards"]:
        language, code = desc["language"], desc["setCode"]
        if language.split("-")[0] not in LANGUAGES:
            continue
        shard = catalog_layout.verified(paper, {k: desc[k] for k in ("path", "size", "sha256")})
        if shard["language"] != language or shard["setCode"] != code:
            raise ValueError("Shard identity mismatch")
        if shard["set"] is None:
            continue
        live_file = root / "live-artwork" / catalog_layout.paper_path(language, code)
        live = catalog_layout.read(live_file)["entries"] if live_file.exists() else {}
        changed, rejected, corroborated = enrich(shard, crosswalk, live)
        report["rejected"].extend({"set": code, "base": base, "reason": reason} for base, reason in rejected)
        if not changed:
            continue
        raw = catalog_layout.encode(shard)
        output[paper / desc["path"]] = raw
        desc.update(size=len(raw), sha256=hashlib.sha256(raw).hexdigest())
        report["shards"][desc["path"]] = changed
        report["changed"] += len(changed)
        report["liveCorroborated"] += corroborated
    if output:
        output[paper / catalog_layout.PHYSICAL_MANIFEST] = catalog_layout.encode(manifest)
    return output, report


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--catalog", type=Path, default=catalog_layout.CATALOG)
    parser.add_argument("--crosswalk", type=Path, default=CROSSWALK)
    parser.add_argument("--apply", action="store_true", help="Write guarded fields and refresh index")
    args = parser.parse_args()
    output, report = plan(args.catalog, catalog_layout.read(args.crosswalk))
    print(json.dumps(report, ensure_ascii=False, indent=2))
    if args.apply and output:
        for path, raw in output.items():
            catalog_layout.write(path, raw)
        catalog_layout.refresh_index(args.catalog)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError) as error:
        sys.exit(str(error))
