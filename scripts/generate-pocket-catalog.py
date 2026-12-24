#!/usr/bin/env python3
"""Generate the offline digital Pocket roster from a pinned, public dataset.

Use the source's exact set/collector-number keys. TCGdex's Italian set-list
card names and explicit image references enrich only a matching Pocket key.
The English image fallback is a documented provider path, not scraped
artwork. No physical card IDs, placeholder scans or guessed translations.
"""
import argparse
import catalog_layout
import collections
import concurrent.futures
import hashlib
import re
from urllib.request import urlopen
import json
from pathlib import Path
import sys
import importlib.util
import urllib.parse
sys.dont_write_bytecode = True

spec = importlib.util.spec_from_file_location('audit_sources', Path(__file__).with_name('audit-pocket-sources.py'))
audit_sources = importlib.util.module_from_spec(spec)
spec.loader.exec_module(audit_sources)
load, canonical_set = audit_sources.load, audit_sources.canonical_set


def key(row):
    return canonical_set(row['set']), int(row['number'])


def indexed(rows):
    result = {key(row): row for row in rows}
    if len(result) != len(rows):
        raise ValueError('Duplicate Pocket card identity')
    return result


def github_ref(ref):
    if not ref or any(c not in 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.-_' for c in ref):
        raise ValueError('Use a release tag or commit hash')
    return ref


def enrich_set_branding(snapshot, ref):
    """Use exact logo filenames from the pinned roster's published inventory.

    Compare downloaded bytes to each Git blob hash, rejecting invalid WebP
    payloads. Missing localized assets remain explicit (English fallback).
    No card artwork is ever selected in place of a set logo.
    """
    ref = github_ref(ref)
    expected_roster = f'https://raw.githubusercontent.com/flibustier/pokemon-tcg-pocket-database/{ref}/dist/sets.json'
    if snapshot['sources']['sets']['url'] != expected_roster:
        raise ValueError('Branding source ref must match the existing roster')
    inventory_url = f'https://api.github.com/repos/flibustier/pokemon-tcg-pocket-database/contents/dist/images/sets?ref={ref}'
    inventory, provenance = load(inventory_url)
    logos = {}
    for item in inventory:
        match = re.fullmatch(r'LOGO_expansion_([A-Za-z0-9-]+)_(it_IT|en_US)\.webp', item['name'])
        if item['type'] != 'file' or not match:
            continue
        code, locale = match.groups()
        identity = canonical_set(code), locale
        if identity in logos:
            raise ValueError(f'Duplicate set logo identity: {identity}')
        logos[identity] = item

    def verify(identity):
        item = logos[identity]
        # Construct only from an exact, pinned inventory filename.
        url = f'https://raw.githubusercontent.com/flibustier/pokemon-tcg-pocket-database/{ref}/dist/images/sets/{item["name"]}'
        with urlopen(url, timeout=30) as response:
            data = response.read(2 * 1024 * 1024 + 1)
        if (len(data) > 2 * 1024 * 1024 or len(data) < 12
                or data[:4] != b'RIFF' or data[8:12] != b'WEBP'
                or len(data) != item['size']):
            raise ValueError(f'Invalid logo payload: {identity}')
        blob = hashlib.sha1(f'blob {len(data)}\0'.encode() + data).hexdigest()
        if blob != item['sha']:
            raise ValueError(f'Logo differs from pinned Git blob: {identity}')
        return identity, url

    requested = sorted({(s['code'], lang) for s in snapshot['sets'] for lang in ('it_IT', 'en_US')} & logos.keys())
    with concurrent.futures.ThreadPoolExecutor(max_workers=4) as executor:
        verified = dict(executor.map(verify, requested))
    for set_ in snapshot['sets']:
        code = set_['code']
        set_['localizedLogo'] = verified.get((code, 'it_IT'))
        set_['englishLogo'] = verified.get((code, 'en_US'))
    snapshot['sources']['set_logos'] = provenance
    print(f'{len(verified)} exact set logo references verified', file=sys.stderr)
    return snapshot


def generate(ref):
    base = f'https://raw.githubusercontent.com/flibustier/pokemon-tcg-pocket-database/{github_ref(ref)}/dist/'
    sources = {}
    sets, sources['sets'] = load(base + 'sets.json')
    en, sources['cards_en'] = load(base + 'cards.json')
    it, sources['cards_it'] = load(base + 'cards.it.json')
    extra, sources['extra'] = load(base + 'cards.extra.json')
    details, names = indexed(extra), indexed(it)
    english = indexed(en)
    if set(english) != set(names):
        raise ValueError('Italian and English keys differ')
    manifest, sources['tcgdex_it'] = load('https://api.tcgdex.net/v2/it/series/tcgp')
    localized = {}
    localized_sets = {}
    for brief in manifest['sets']:
        code = canonical_set(brief['id'])
        detail, sources[f'tcgdex_it/{code}'] = load('https://api.tcgdex.net/v2/it/sets/' + urllib.parse.quote(brief['id']))
        if canonical_set(detail['id']) != code:
            raise ValueError(f'Wrong TCGdex set: {code}')
        localized_sets[code] = detail
        for row in detail.get('cards', []):
            number = row['localId']
            if not number.isascii() or not number.isdigit():
                continue
            k = (code, int(number))
            if k in localized:
                raise ValueError(f'Duplicate TCGdex card: {k}')
            localized[k] = row
    result_sets = []
    for group, definitions in sets.items():
        for definition in definitions:
            original = definition['code']
            code = canonical_set(original)
            rows = []
            for k, card in sorted(english.items()):
                if k[0] != code:
                    continue
                number = k[1]
                local = localized.get(k, {})
                image = local.get('image')
                # Explicit, language-scoped TCGdex asset only.
                if not image or not image.startswith('https://assets.tcgdex.net/it/tcgp/'):
                    image = None
                else:
                    image += '/high.webp'
                # Source's documented "cards-by-set" URL pattern; the
                # independent site directly serves this directory.
                fallback = f'https://cdn.pokemon-tcg.exchange/images/cards-by-set/{urllib.parse.quote(original)}/{number}.webp' if card.get('image') else None
                e = details.get(k, {})
                rows.append(dict(number=number, name=local.get('name') or names[k]['name'], englishName=card['name'],
                                 rarity=card.get('rarity'), packs=card.get('packs', []), localizedImage=image, englishImage=fallback,
                                 element=e.get('element'), cardType=e.get('type'), stage=str(e['stage']) if e.get('stage') is not None else None, health=e.get('health'),
                                 retreatCost=e.get('retreatCost'), weakness=e.get('weakness')))
            if len(rows) != definition.get('count', len(rows)):
                raise ValueError(f'Set size mismatch: {code}')
            result_sets.append(dict(code=code, series=group, name=definition['name'].get('it', definition['name']['en']),
                                    englishName=definition['name']['en'], releaseDate=definition['releaseDate'], cards=rows))
    if sum(len(s['cards']) for s in result_sets) != len(english):
        raise ValueError('Incomplete roster')
    return enrich_set_branding(dict(schemaVersion=1, sources=sources, sets=result_sets), ref)


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source-ref', default='2.15.0')
    parser.add_argument('--output', type=Path, help='Optional legacy export; default writes per-set catalog shards')
    parser.add_argument('--branding-only', action='store_true', help='Enrich the existing roster without changing any cards')
    args=parser.parse_args()
    if args.branding_only:
        snapshot = enrich_set_branding(json.loads(args.output.read_text(encoding='utf-8')) if args.output else catalog_layout.read_pocket(), args.source_ref)
    else:
        snapshot = generate(args.source_ref)
    if args.output:
        args.output.write_text(json.dumps(snapshot, ensure_ascii=False, sort_keys=True, separators=(',', ':'))+'\n', encoding='utf-8')
    else:
        catalog_layout.replace_pocket(snapshot)
    print(f"{len(snapshot['sets'])} sets, {sum(len(s['cards']) for s in snapshot['sets'])} cards")

if __name__ == '__main__':
    main()
