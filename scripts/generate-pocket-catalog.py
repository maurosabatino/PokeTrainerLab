#!/usr/bin/env python3
"""Generate the offline digital Pocket roster from a pinned, public dataset.

Use the source's exact set/collector-number keys. TCGdex's Italian set-list
card names and explicit image references enrich only a matching Pocket key.
The English image fallback is a documented provider path, not scraped
artwork. No physical card IDs, placeholder scans or guessed translations.
"""
import argparse
import collections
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
    return dict(schemaVersion=1, sources=sources, sets=result_sets)


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source-ref', default='2.15.0')
    parser.add_argument('--output', type=Path, default=Path('PokeTrainerLabData/Sources/PokeTrainerLabData/Resources/pocket-catalog-v1.json'))
    args=parser.parse_args()
    snapshot=generate(args.source_ref)
    args.output.write_text(json.dumps(snapshot, ensure_ascii=False, sort_keys=True, separators=(',', ':'))+'\n', encoding='utf-8')
    print(f"{len(snapshot['sets'])} sets, {sum(len(s['cards']) for s in snapshot['sets'])} cards")

if __name__ == '__main__':
    main()
