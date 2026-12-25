#!/usr/bin/env python3
"""Replay verified original transparent logo references; never edit artwork.

Offline and idempotent by default. Optional --assets verifies SHA-256 and
real pixel alpha against previously downloaded public images (Pillow needed
only for that check). Unrelated cards, sets, locales and URLs stay unchanged.
"""
import argparse
import hashlib
from pathlib import Path
import re
from urllib.parse import urlparse
import catalog_layout as layout

EVIDENCE = Path(__file__).parent / 'catalog-evidence/transparent-set-branding-v1.json'


def verify_asset(asset, folder):
    from PIL import Image
    raw = folder / layout.token(asset['assetFile'])
    if hashlib.sha256(raw.read_bytes()).hexdigest() != asset['sha256']:
        raise ValueError(f'Asset checksum changed: {raw.name}')
    with Image.open(raw) as image:
        alpha = image.convert('RGBA').getchannel('A')
        histogram = alpha.histogram()
        if list(image.size) != asset['size'] or alpha.getextrema() != (0, 255):
            raise ValueError(f'Asset is not transparent: {raw.name}')
        if histogram[0] != asset['transparentPixels'] or histogram[255] != asset['opaquePixels']:
            raise ValueError(f'Asset alpha distribution changed: {raw.name}')


def apply(root, entries, assets=None, check=False):
    changes = {}
    for entry in entries:
        language, code = entry['language'], entry['setCode']
        key = f'{language}|{code}'
        row = layout.read(root / 'paper' / layout.paper_path(language, code))['set']
        identity = (row['language'], row['code'], row['name'], row['abbreviation'], row['release_date'], row['total_count'])
        expected = (language, code, entry['name'], entry['abbreviation'], entry['releaseDate'], entry['totalCount'])
        if identity != expected or not entry['sourceIdentity']:
            raise ValueError(f'Set identity mismatch: {key}')
        preferred = []
        for asset in entry['preferred']:
            url = urlparse(asset['url'])
            provider_path = f'/{language.split("-")[0]}/{row["series_id"]}/{code}/logo'
            valid_url = ((url.hostname == 'assets.tcgdex.net' and url.path in (provider_path + '.webp', provider_path + '.png'))
                         or (url.hostname == 'img.cardcorpus.com' and re.fullmatch(r'/s1/240/[a-f0-9]{32}\.avif', url.path)))
            if (not valid_url or url.scheme != 'https' or url.username or url.password or url.query or url.fragment
                or not re.fullmatch(r'[a-f0-9]{64}', asset['sha256'])
                or min(asset['transparentPixels'], asset['opaquePixels']) <= 0):
                raise ValueError(f'Invalid logo evidence: {key}')
            if assets:
                verify_asset(asset, assets)
            preferred.append(asset['url'])
        if not preferred or len(set(preferred)) != len(preferred):
            raise ValueError(f'Invalid preferred URLs: {key}')
        path = root / layout.artwork_path(language, code)
        shard = layout.read(path)
        prior = shard['branding'][key]
        if entry['opaqueURL'] not in prior:
            raise ValueError(f'Original fallback missing: {key}')
        # Preserve the opaque source as a last resort, after a symbol or
        # other known fallback. New ordered chains invalidate old cached winners.
        new = list(dict.fromkeys(preferred + [url for url in prior if url != entry['opaqueURL']] + [entry['opaqueURL']]))
        if check and new != prior:
            raise ValueError(f'Stale logo chain: {key}')
        if new != prior:
            shard['branding'][key] = new
            changes[path] = shard
    if not check:
        for path, shard in changes.items():
            layout.write(path, layout.encode(shard))
        layout.refresh_index(root)
    return len(changes)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--assets', type=Path)
    parser.add_argument('--check', action='store_true')
    args = parser.parse_args()
    evidence = layout.read(EVIDENCE)
    if evidence['schemaVersion'] != 1:
        raise ValueError('Unsupported evidence schema')
    count = apply(layout.CATALOG, evidence['entries'], args.assets, args.check)
    print(f'{len(evidence["entries"])} transparent set logos verified; {count} changed')


if __name__ == '__main__':
    main()
