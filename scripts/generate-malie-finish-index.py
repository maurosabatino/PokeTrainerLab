#!/usr/bin/env python3
"""Index exact Poké Ball / Master Ball layer triples; never saves image bytes."""
import collections
import concurrent.futures
import json
import pathlib
import re
import runpy
import sys

common = runpy.run_path(str(pathlib.Path(__file__).with_name("generate-malie-reprint-index.py")))
ROOT = common["OUT"].parent
MALIE = common["MALIE"]
ASSET_PREFIX = "https://cdn.malie.io/file/malie-io/tcgl/cards/png/"
SUPPORTED = {"en-US", "it-IT", "fr-FR", "de-DE", "es-ES", "pt-BR", "es-419"}


def asset(url):
    if not isinstance(url, str) or not url.startswith(ASSET_PREFIX):
        return None
    path = url.removeprefix(ASSET_PREFIX)
    return path if re.fullmatch(r"[a-z0-9-]+/[a-z0-9-]+/[a-z0-9_.-]+[.]png", path) else None


def source_card(card):
    ext = card.get("ext", {}).get("tcgl") or {}
    foil = card.get("foil") or {}
    match = re.fullmatch(r"([a-z0-9-]+)_(.+)_(sph|mph)", ext.get("cardID", ""))
    if not match or foil.get("type") != "RAINBOW" or foil.get("mask") != "ETCHED":
        return None
    set_code, number, variant = match.groups()
    if ext.get("key") != set_code or not ext.get("archetypeID"):
        return None
    number = common["number"](number)
    if number != common["number"]((card.get("collector_number") or {}).get("numerator")):
        return None
    finish, marker = ("pokeBall", "PokeBall") if variant == "sph" else ("masterBall", "MasterBall")
    if marker not in ext.get("longFormID", ""):
        return None
    return (set_code, number, finish), ext["archetypeID"]


def load_set(entry):
    return common["read"](MALIE + entry["path"])


def main():
    exports = common["read"](MALIE + "index.json")
    reprints = json.loads(common["OUT"].read_text())
    # No per-card allowlist. Only reuse the prevalidated English join and
    # require the same archetype on both EN and the localized asset row.
    set_aliases = {"svbsp": "svp", "mebsp": "mep", "zsv10-5": "sv10.5b", "rsv10-5": "sv10.5w"}

    def normalized(code):
        return re.sub(r"(?<=[a-z-])0+(?=[0-9])", "", code.lower().replace(".", "-"))

    tcgdex = collections.defaultdict(list)
    for identifier, (_, archetype) in reprints.items():
        code, number = identifier.rsplit("-", 1)
        tcgdex[(normalized(code), common["number"](number), archetype)].append(identifier)

    local_rows = {}
    english_rows = collections.defaultdict(set)
    english_exports = [(code, e) for code, e in sorted(exports["en-US"].items()) if e.get("num")]
    with concurrent.futures.ThreadPoolExecutor(max_workers=5) as pool:
        for (code, _), cards in zip(english_exports, pool.map(load_set, [e for _, e in english_exports])):
            local_rows[("en-US", code)] = cards
            for card in cards:
                if proof := source_card(card):
                    english_rows[proof[0]].add(proof[1])

        sets_with_masks = {key[0] for key in english_rows}
        jobs = [(lang, code, entries[code]) for lang, entries in exports.items() if lang in SUPPORTED - {"en-US"}
                for code in sorted(sets_with_masks) if entries.get(code, {}).get("num")]
        for (lang, code, _), cards in zip(jobs, pool.map(load_set, [e for _, _, e in jobs])):
            local_rows[(lang, code)] = cards

    rows = collections.defaultdict(set)
    for (lang, code), cards in local_rows.items():
        for card in cards:
            if card.get("lang") != lang or not (proof := source_card(card)):
                continue
            key, archetype = proof
            if key[0] != code or english_rows[key] != {archetype}:
                continue
            candidates = tcgdex[(normalized(set_aliases.get(code, code)), key[1], archetype)]
            if len(candidates) != 1:
                continue
            raw_images = ((card.get("images") or {}).get("tcgl") or {}).get("png") or {}
            paths = tuple(asset(raw_images.get(k)) for k in ("front", "foil", "etch"))
            if not all(paths):
                continue
            rows[f"{candidates[0]}|{lang}|{key[2]}"].add(paths)

    result = {k: next(iter(v)) for k, v in rows.items() if len(v) == 1}
    if not result:
        raise ValueError("No verified textures found")
    lines = (json.dumps(k) + ":" + json.dumps(result[k], separators=(",", ":")) for k in sorted(result))
    (ROOT / "malie-special-finishes-v1.json").write_text("{\n" + ",\n".join(lines) + "\n}\n", encoding="utf-8")
    print("verified sets:", ", ".join(sorted(sets_with_masks)))
    print("localized variant triples:", len(result))


if __name__ == "__main__":
    main()
