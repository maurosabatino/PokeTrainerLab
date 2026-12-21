#!/usr/bin/env python3
"""Index publisher-exported foil layers for exact, unambiguous physical variants."""
import argparse
import collections
import concurrent.futures
import json
import pathlib
import re
import runpy

common = runpy.run_path(str(pathlib.Path(__file__).with_name("generate-malie-reprint-index.py")))
ROOT = common["OUT"].parent
MALIE = common["MALIE"]
ASSET_PREFIX = "https://cdn.malie.io/file/malie-io/tcgl/cards/png/"
SUPPORTED = {"en-US", "it-IT", "fr-FR", "de-DE", "es-ES", "pt-BR", "es-419"}
SET_ALIASES = common["SET_ALIASES"]
PLAIN_HOLO_FOILS = {
    "SV_HOLO", "SUN_PILLAR", "SV_ULTRA", "SV_ULTRA_SCODIX", "ACE_FOIL",
    "ULTRA_GOLD_RAINBOW", "TINSEL", "RAINBOW"
}
HOLO_MASKS = {"HOLO", "ETCHED", "COLD_FOIL_ETCHED"}


def asset(url):
    if not isinstance(url, str) or not url.startswith(ASSET_PREFIX):
        return None
    path = url.removeprefix(ASSET_PREFIX)
    return path if re.fullmatch(r"[a-z0-9-]+/[a-z0-9-]+/[a-z0-9_.-]+[.]png", path) else None


def finish(variant, kind, mask, long_id):
    if variant in ("sph", "mph"):
        key, marker = ("pokeBall", "PokeBall") if variant == "sph" else ("masterBall", "MasterBall")
        if marker in long_id and (kind, mask) in {("RAINBOW", "ETCHED"), ("FLAT_SILVER", "REVERSE")}:
            return key
    if variant in ("ph", "ph2") and (kind, mask) == ("FLAT_SILVER", "REVERSE"):
        # Numbered parallel issues without a matching TCGdex name must
        # make the generic reverse bucket ambiguous, not pick a winner.
        return "reverse"
    if variant == "std" and mask in HOLO_MASKS and kind in PLAIN_HOLO_FOILS:
        return "holo"
    if variant == "std" and mask in HOLO_MASKS and kind in {"COSMOS", "CRACKED_ICE"}:
        return {"COSMOS": "cosmosHolo", "CRACKED_ICE": "iceHolo"}[kind]
    if variant in ("std", "ph") and mask == "REVERSE" and kind in {"COSMOS", "CRACKED_ICE"}:
        return {"COSMOS": "cosmosReverse", "CRACKED_ICE": "iceReverse"}[kind]
    return None


def source_card(card):
    ext = card.get("ext", {}).get("tcgl") or {}
    foil = card.get("foil") or {}
    match = re.fullmatch(r"([a-z0-9-]+)_([a-zA-Z0-9.-]+)(?:_([a-z0-9]+))?", ext.get("cardID", ""))
    if not match or not foil:
        return None
    set_code, number, variant = match.groups()
    if ext.get("key") != set_code or not ext.get("archetypeID"):
        return None
    number = common["number"](number)
    if number != common["number"]((card.get("collector_number") or {}).get("numerator")):
        return None
    kind, mask = foil.get("type"), foil.get("mask")
    key = finish(variant or "std", kind, mask, ext.get("longFormID", ""))
    if SET_ALIASES.get(set_code) == "30th" and key == "holo":
        # The 30C standard foil is the stamped physical issue. Keep it
        # separate from plain holo and the unrelated 30C-M RGB export.
        key = "anniversaryHolo"
    return ((set_code, number, key), (ext["archetypeID"], ext["cardID"], kind, mask)) if key else None


def normalized(code):
    return re.sub(r"(?<=[a-z-])0+(?=[0-9])", "", code.lower().replace(".", "-"))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--export-cache", type=pathlib.Path, help="Reuse a prior set of public manifest JSON responses")
    cache = parser.parse_args().export_cache
    exports = json.loads((cache / "index.json").read_text()) if cache else common["read"](MALIE + "index.json")
    reprints = json.loads(common["OUT"].read_text())

    def load(job):
        lang, code, entry = job
        return json.loads((cache / f"{lang}_{code}.json").read_text()) if cache else common["read"](MALIE + entry["path"])

    tcgdex = collections.defaultdict(list)
    for identifier, (_, archetype) in reprints.items():
        code, number = identifier.rsplit("-", 1)
        tcgdex[(normalized(code), common["number"](number), archetype)].append((code, identifier))
    english_rows = collections.defaultdict(set)
    rows = collections.defaultdict(lambda: collections.defaultdict(set))
    jobs = [(lang, code, entries[code]) for lang, entries in sorted(exports.items()) if lang in SUPPORTED
            for code in sorted(entries) if entries[code].get("num")]
    english = [j for j in jobs if j[0] == "en-US"]
    localized = [j for j in jobs if j[0] != "en-US"]
    with concurrent.futures.ThreadPoolExecutor(max_workers=8) as pool:
        english_data = list(pool.map(load, english))
        for cards in english_data:
            for card in cards:
                if proof := source_card(card):
                    english_rows[proof[0]].add(proof[1])

        for (lang, code, _), cards in zip(english + localized, (*english_data, *pool.map(load, localized))):
            for card in cards:
                if card.get("lang") != lang or not (proof := source_card(card)):
                    continue
                key, raw = proof
                if key[0] != code or english_rows[key] != {raw}:
                    continue
                candidates = tcgdex[(normalized(SET_ALIASES.get(code, code)), key[1], raw[0])]
                if len(candidates) != 1:
                    continue
                raw_images = ((card.get("images") or {}).get("tcgl") or {}).get("png") or {}
                paths = tuple(asset(raw_images.get(k)) for k in ("front", "foil", "etch"))
                if not all(paths[:2]) or ("ETCHED" in raw[3] and not paths[2]):
                    continue
                set_code, identifier = candidates[0]
                rows[set_code][f"{identifier}|{lang}|{key[2]}"].add(paths)

    snapshots = {}
    for set_code, candidates in rows.items():
        result = {k: next(iter(v)) for k, v in candidates.items() if len(v) == 1}
        if result:
            snapshots[set_code] = result
    if not snapshots:
        raise ValueError("No verified textures found")
    dest = ROOT / "MalieFinishes"
    dest.mkdir(exist_ok=True)
    for set_code, result in sorted(snapshots.items()):
        lines = (json.dumps(k) + ":" + json.dumps(result[k], separators=(",", ":")) for k in sorted(result))
        (dest / f"malie-finishes-{set_code}.json").write_text("{\n" + ",\n".join(lines) + "\n}\n", encoding="utf-8")
    print("verified sets:", len(snapshots))
    counts = collections.Counter(k.split("|")[-1] for result in snapshots.values() for k in result)
    print("localized variant layers:", sum(counts.values()), dict(counts))


if __name__ == "__main__":
    main()
