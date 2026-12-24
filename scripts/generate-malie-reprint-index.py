#!/usr/bin/env python3
"""Build a metadata-only TCGdex → Malie TCGL archetype crosswalk.

Refresh offline app data with this script. It does not merge physical variants
and drops ambiguous set matches, collector numbers, and archetype IDs.
"""
import collections
import concurrent.futures
import json
import pathlib
import re
import subprocess
import sys
import unicodedata

MALIE = "https://cdn.malie.io/file/malie-io/tcgl/export/"
TCGDEX = "https://api.tcgdex.net/v2/en/sets"
# Exact provider set aliases, not individual card exceptions.
SET_ALIASES = {
    "svbsp": "svp", "mebsp": "mep", "zsv10-5": "sv10.5b", "rsv10-5": "sv10.5w",
    "me5-5": "30th",  # both publishers use the same official 30C set abbreviation
}
OUT = (pathlib.Path(__file__).resolve().parents[1]
       / "PokeTrainerLabData/Sources/PokeTrainerLabData/Resources/malie-reprints-v1.json")


def read(url):
    return json.loads(subprocess.check_output(
        ["curl", "-fsSL", "--retry", "2", "--max-time", "25", url]
    ))


def number(raw):
    raw = str(raw or "").strip().casefold()
    return re.sub(r"(?<![a-z0-9])0+(?=[0-9])", "", raw)


def canonical_name(raw):
    text = unicodedata.normalize("NFD", raw or "").replace("’", "'")
    return " ".join("".join(c for c in text if not unicodedata.combining(c)).casefold().split())


def identity_name(raw):
    text = unicodedata.normalize("NFD", raw or "")
    return "".join(c for c in text if not unicodedata.combining(c)).lower().replace(" ", "-").strip()


def names(card):
    result = {canonical_name(card.get("name"))}
    if subtitle := card.get("subtitle"):
        result.add(canonical_name(f"{card['name']} ({subtitle})"))
    return result - {""}


BASIC_ENERGY_SYMBOLS = {
    "g": "grass", "r": "fire", "w": "water", "l": "lightning", "p": "psychic",
    "f": "fighting", "d": "darkness", "m": "metal", "y": "fairy",
}


def basic_energy_name(raw):
    """Recognize only explicit English Basic Energy names and their TCG tokens."""
    match = re.fullmatch(r"basic (?:\{([a-z])\}|([a-z]+)) energy", canonical_name(raw))
    if not match:
        return None
    symbol, word = match.groups()
    if symbol:
        return BASIC_ENERGY_SYMBOLS.get(symbol)
    return word if word in BASIC_ENERGY_SYMBOLS.values() else None


def matching_names(target_name, rows):
    name = canonical_name(target_name)
    if all(name in names(row) for row in rows):
        return True
    energy = basic_energy_name(name)
    return bool(energy) and all(
        str(row.get("card_type", "")).lower() == "energy"
        and str(row.get("subtype", "")).lower() == "basic"
        and basic_energy_name(row.get("name")) == energy
        and [t.lower() for t in (row.get("types") or [])] == [energy]
        for row in rows
    )


def build_set(set_code, entry):
    dex = read(f"{TCGDEX}/{set_code}")
    malie = read(MALIE + entry["path"])
    dex_abbr = ((dex.get("abbreviation") or {}).get("official") or "").upper()
    malie_abbr = (entry.get("abbr") or "").upper()
    if dex_abbr and malie_abbr and dex_abbr != malie_abbr and (dex_abbr, malie_abbr) not in {
        ("SVP", "PR-SV"), ("MEP", "PR-ME")
    }:
        return set_code, {}, f"different set abbreviations: {dex_abbr}/{malie_abbr}"
    by_number = collections.defaultdict(list)
    for card in dex.get("cards", []):
        by_number[number(card.get("localId"))].append(card)
    malie_by_number = collections.defaultdict(list)
    for card in malie:
        n = number((card.get("collector_number") or {}).get("numerator"))
        if n:
            malie_by_number[n].append(card)
    out = {}
    for n, rows in malie_by_number.items():
        matches = by_number[n]
        if len(matches) != 1:
            continue
        target = matches[0]
        if not target.get("id") or not target.get("name"):
            continue
        if not matching_names(target["name"], rows):
            continue
        kinds = {str(row.get("card_type", "")).lower() for row in rows}
        ids = {(row.get("ext", {}).get("tcgl") or {}).get("archetypeID") for row in rows}
        if len(kinds) != 1 or len(ids) != 1:
            continue
        kind, arc = next(iter(kinds)), next(iter(ids))
        if kind not in {"pokemon", "trainer", "energy"} or not re.fullmatch("0x[0-9a-f]{8}", arc or ""):
            continue
        out[target["id"]] = [f"decklimit_{kind}_{identity_name(target['name'])}", arc]
    if not out:
        return set_code, {}, "no unambiguous card matches"
    return set_code, out, f"{len(out)}/{len(by_number)} matched collector numbers"


def main():
    exports = read(MALIE + "index.json")["en-US"]
    sets = read(TCGDEX)
    # Normalize numeric segments (sv08.5 ↔ sv8-5) without guessing
    # publisher-specific promo, energy or split-set names.
    def key(code):
        return re.sub(r"(?<=[a-z-])0+(?=[0-9])", "", code.lower().replace(".", "-"))
    by_code = {key(x["id"]): x["id"] for x in sets}
    tasks = []
    for code, entry in sorted(exports.items()):
        if not entry.get("num"):
            continue
        match = by_code.get(key(code))
        target = match or SET_ALIASES.get(code)
        if target:
            # Promos/energy may have different or blank set abbreviations; a
            # matching normalized code or explicit set alias is authoritative.
            tasks.append((target, entry))
    result = {}
    with concurrent.futures.ThreadPoolExecutor(max_workers=5) as pool:
        for code, entries, note in pool.map(lambda args: build_set(*args), tasks):
            print(f"{code}: {note}", file=sys.stderr)
            if set(result).intersection(entries):
                raise ValueError(f"Duplicate crosswalk keys for {code}")
            result.update(entries)
    if not result:
        raise ValueError("Empty crosswalk; refusing to overwrite the snapshot")
    rows = (json.dumps(key) + ":" + json.dumps(result[key], ensure_ascii=False, separators=(",", ":"))
            for key in sorted(result))
    OUT.write_text("{\n" + ",\n".join(rows) + "\n}\n", encoding="utf-8")
    print(f"{len(result)} catalog printings -> {len({x[1] for x in result.values()})} archetypes")


if __name__ == "__main__":
    main()
