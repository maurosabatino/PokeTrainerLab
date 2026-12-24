#!/usr/bin/env python3
"""Generate metadata-only historical trainer reprint links from audited local Live tables.

Exact source code/number, bilingual name, trainer subtype and existing
authoritative family required. No assets, gameplay text, raw catalog or
individual card exceptions are distributed. Source file stays local.
"""
import argparse
import collections
import hashlib
import pathlib
import re
import runpy

import catalog_layout as layout

identity = runpy.run_path(str(pathlib.Path(__file__).with_name("generate-malie-reprint-index.py")))
normal_name = identity["canonical_name"]
number = identity["number"]
aliases = {**identity["SET_ALIASES"], "swshbsp": "swshp", "swsh11a": "swsh11tg"}
SUBTYPE = {"I": "item", "S": "supporter", "T": "stadium"}
# Source subset/promo database stores just the numeric portion; printed prefixes
# are retained in the app identity and validated before the exact slot join.
NUMBER_PREFIXES = {"swsh11tg": "TG", "swshp": "SWSH"}


def code_key(code):
    return re.sub(r"(?<=[a-z-])0+(?=[0-9])", "", code.lower().replace(".", "-"))


def slot(card_id):
    match = re.fullmatch(r"([a-z0-9-]+)_([A-Za-z0-9]+)(?:_(std|ph|ph2|sph|mph))?", card_id)
    if not match:
        return None
    code, num, _ = match.groups()
    return code_key(aliases.get(code, code)), number(num)


def english_name(deck, subtype):
    if not deck.startswith("decklimit_trainer_"):
        return ""
    title = deck.removeprefix("decklimit_trainer_").replace("-", " ")
    if subtype == "supporter":
        title = re.sub(r" \([^()]+\)$", "", title)
    return normal_name(title)


def generate(local, root, pinned):
    families = collections.defaultdict(set)
    for deck, arc in pinned.values():
        if deck.startswith("decklimit_trainer_"):
            families[arc].add(english_name(deck, "supporter"))
    rows = collections.defaultdict(list)
    quarantine = {slot(r["cardID"]) for r in local["quarantined"] if r["language"] in ("it", "en")}
    for entry in local["rows"]:
        row = entry["data"]
        key = slot(row["cardID"])
        if entry["language"] not in ("it", "en") or key is None:
            continue
        if key[1] != number(row["EN Card #"]) or key[0] != code_key(aliases.get(row["setCode"].lower(), row["setCode"])):
            quarantine.add(key)
            continue
        rows[key].append((entry["language"], row))
    result = {}
    stats = collections.Counter()
    for path in sorted((root / "paper/international/it-IT/sets").glob("*.json")):
        shard = layout.read(path)
        # Exact set code join only; subset numbering aliases are intentionally
        # not inferred from number alone.
        code = shard["setCode"]
        groups = collections.defaultdict(list)
        for card in shard["cards"]:
            base = card["id"].partition("_it-IT")[0]
            groups[base].append(card)
        for base, cards in groups.items():
            first = cards[0]
            if base in pinned or first["card_type"] != "trainer":
                continue
            printed = first["collector_number_numerator"]
            prefix = NUMBER_PREFIXES.get(code)
            if prefix and not printed.startswith(prefix):
                continue
            key = code_key(code), number(printed.removeprefix(prefix) if prefix else printed)
            candidates = rows.get(key, [])
            if key in quarantine or {lang for lang, _ in candidates} != {"it", "en"}:
                continue
            subtype = (first["trainer_details_json"] or {}).get("subtype")
            title = english_name(first["deck_limit_id"], subtype)
            ids = {row["archetypeID"] for _, row in candidates}
            if len(ids) != 1 or not title:
                continue
            arc = next(iter(ids))
            if not isinstance(arc, str) or not re.fullmatch(r"0x[0-9a-f]{8}", arc) or title not in families.get(arc, set()):
                continue
            if len({normal_name(row["EN Attack Text"]) for _, row in candidates}) != 1 or not first["rules_json"]:
                continue
            if any(row["EN Type"] or SUBTYPE.get(row["EN Format"]) != subtype or
                   normal_name(row["EN Card Name"]) != title for _, row in candidates):
                continue
            it_titles = {normal_name(row["IT Card Name"] or row["LocalizedCardName"])
                         for lang, row in candidates if lang == "it"}
            if len(it_titles) != 1 or normal_name(first["name"]) not in it_titles | {title}:
                continue
            if any(card["source_provider"] != "tcgDex" or card["id"] != card["variant_id"]
                   or card["language"] != "it-IT" or "__dex_" in card["id"]
                   or card["collector_number_numerator"] != first["collector_number_numerator"]
                   or card["rules_json"] != first["rules_json"]
                   or card["rule_marks_json"] != first["rule_marks_json"]
                   or card["card_type"] != first["card_type"]
                   or card["deck_limit_id"] != first["deck_limit_id"]
                   or card["archetype_id"] not in (None, arc)
                   or (card["trainer_details_json"] or {}).get("subtype") != subtype
                   for card in cards):
                continue
            if base != code + "-" + first["collector_number_numerator"]:
                continue
            result[base] = [first["deck_limit_id"], arc]
            stats[code] += 1
    return result, stats


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--local", required=True, type=pathlib.Path)
    parser.add_argument("--apply", action="store_true")
    args = parser.parse_args()
    pinned = layout.read(layout.DATA / "Resources/malie-reprints-v1.json")
    result, stats = generate(layout.read(args.local), layout.CATALOG, pinned)
    print(f"Source SHA-256: {hashlib.sha256(args.local.read_bytes()).hexdigest()}")
    print(f"{len(result)} qualified historical entries: {dict(sorted(stats.items()))}")
    for base, (deck, arc) in sorted(result.items()):
        print(base, deck, arc)
    if args.apply:
        layout.write(layout.DATA / "Resources/malie-historical-reprints-v1.json", layout.encode(result))


if __name__ == "__main__":
    main()
