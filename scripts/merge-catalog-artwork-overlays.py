#!/usr/bin/env python3
"""Deterministically merge already verified exact-printing overlays.

Input order determines fallback priority. No lookups, network, guesses or
manual card-specific corrections. Invalid/non-direct URLs are rejected.
"""
import argparse
import json
from pathlib import Path
from urllib.parse import urlparse

HOSTS = {
    'img.cardcorpus.com', 'assets.tcgdex.net', 'images.pokemontcg.io',
    'cdn.pokemon-france.com', 'www.pokemon.com', 's3.limitlesstcg.com',
    'limitlesstcg.nyc3.cdn.digitaloceanspaces.com',
}


def merge(paths):
    result = {'schemaVersion': 1, 'cards': {}, 'branding': {}}
    for path in paths:
        data = json.loads(path.read_text(encoding='utf-8'))
        if data.get('schemaVersion') != 1:
            raise ValueError(f'Unsupported schema: {path}')
        for field in ('cards', 'branding'):
            for key, candidates in data[field].items():
                parts = key.split('|')
                if len(parts) != (3 if field == 'cards' else 2) or not all(parts):
                    raise ValueError(f'Invalid key: {key}')
                if not isinstance(candidates, list) or not candidates:
                    raise ValueError(f'Invalid candidate list: {key}')
                merged = result[field].setdefault(key, [])
                for candidate in candidates:
                    url = urlparse(candidate)
                    if url.scheme != 'https' or url.hostname not in HOSTS or url.username or url.password or url.fragment:
                        raise ValueError(f'Unverified or indirect asset URL: {key}')
                    if candidate not in merged:
                        merged.append(candidate)
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--input', type=Path, action='append', required=True)
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    result = merge(args.input)
    args.output.write_text(json.dumps(result, sort_keys=True, ensure_ascii=False, separators=(',', ':')) + '\n', encoding='utf-8')
    print(f'{len(result["cards"])} cards; {len(result["branding"])} branding keys')

if __name__ == '__main__':
    main()
