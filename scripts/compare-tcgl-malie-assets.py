#!/usr/bin/env python3
"""Compare local Live texture PNGs to already available Malie PNGs.

Read-only: no network or asset output. Requires Pillow==12.2.0.
Example: python scripts/compare-tcgl-malie-assets.py --live raw.png --malie crop.png
Batch: --mapping pairs.json, a list of {"live": "path", "malie": "path"}
with optional "label" and "offset": [x, y]. Paths relative to the mapping file.
Default tests center-crop alignments (floor/ceil); no resampling, no guessed
arbitrary translations. Supply --offset X Y for an explicit alignment.
Exit 1 when any comparison is not pixel-exact in visible RGB, or input fails.
"""
import argparse
import hashlib
import json
from pathlib import Path
import sys

from PIL import Image, ImageChops

MAX_BYTES = 16 * 1024 * 1024
MAX_PIXELS = 4 * 1024 * 1024


def load_png(path):
    path = Path(path).expanduser()
    if not path.is_file() or path.stat().st_size > MAX_BYTES:
        raise ValueError(f'not a bounded image: {path.name}')
    raw = path.read_bytes()
    import io
    with Image.open(io.BytesIO(raw)) as image:
        if image.format != 'PNG' or image.width * image.height > MAX_PIXELS:
            raise ValueError(f'not a bounded PNG: {path.name}')
        rgba = image.convert('RGBA')
    return rgba, hashlib.sha256(raw).hexdigest()


def compare(live, malie, offset=None):
    w, h = malie.size
    dx, dy = live.width - w, live.height - h
    if dx < 0 or dy < 0:
        raise ValueError('Malie image larger than Live image; resizing is not comparison')
    if offset is not None:
        candidates = [tuple(offset)]
    else:
        candidates = sorted({(x, y) for x in (dx // 2, (dx + 1) // 2)
                             for y in (dy // 2, (dy + 1) // 2)})
    alpha = malie.getchannel('A')
    alpha_hist = alpha.histogram()
    visible = w * h - alpha_hist[0]
    if not visible:
        raise ValueError('no visible pixels to compare')
    mask = alpha.point([0] + [255] * 255)
    results = []
    for x, y in candidates:
        if not (0 <= x <= dx and 0 <= y <= dy):
            raise ValueError('crop offset out of bounds')
        raw = live.crop((x, y, x + w, y + h))
        difference = ImageChops.difference(raw.convert('RGB'), malie.convert('RGB'))
        channels = difference.split()
        maximum = ImageChops.lighter(ImageChops.lighter(channels[0], channels[1]), channels[2])
        hist = maximum.histogram(mask=mask)
        channel_hists = [channel.histogram(mask=mask) for channel in channels]
        results.append({
            'crop': [x, y, w, h],
            'visible_rgb_equal': hist[0],
            'visible_rgb_different': visible - hist[0],
            'visible_rgb_max_absolute_error': max(i for i, count in enumerate(hist) if count),
            'visible_rgb_mean_absolute_error': sum(i * count for hist in channel_hists
                                                    for i, count in enumerate(hist)) / (3 * visible),
            'live_crop_alpha': {'transparent': raw.getchannel('A').histogram()[0],
                                'opaque': raw.getchannel('A').histogram()[255]},
        })
    best = min(results, key=lambda row: (row['visible_rgb_different'],
                                        row['visible_rgb_mean_absolute_error']))
    return {
        'live_size': list(live.size), 'malie_size': list(malie.size),
        'malie_alpha': {'transparent': alpha_hist[0], 'opaque': alpha_hist[255],
                        'partial': sum(alpha_hist[1:255])},
        'visible_pixels': visible,
        'tested_offsets': [list(candidate) for candidate in candidates],
        'exact_visible_rgb': best['visible_rgb_different'] == 0,
        **best,
    }


def self_check():
    source = Image.new('RGBA', (9, 6), 'white')
    source.putdata([(x * 20, y * 30, x + y, 255) for y in range(6) for x in range(9)])
    crop = source.crop((2, 0, 7, 6))
    crop.putpixel((0, 0), (0, 0, 0, 0))
    crop.putpixel((1, 0), (*crop.getpixel((1, 0))[:3], 127))
    exact = compare(source, crop)
    assert exact['exact_visible_rgb'] and exact['crop'] == [2, 0, 5, 6]
    assert exact['visible_pixels'] == 29 and exact['malie_alpha']['partial'] == 1
    crop.putpixel((1, 0), (0, 0, 0, 127))
    assert compare(source, crop)['visible_rgb_different'] == 1
    assert not compare(source, crop, (1, 0))['exact_visible_rgb']
    print('self-check passed (transparent RGB ignored, partial alpha RGB compared, wrong crop detected)')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--live', type=Path)
    parser.add_argument('--malie', type=Path)
    parser.add_argument('--offset', nargs=2, type=int)
    parser.add_argument('--mapping', type=Path)
    parser.add_argument('--self-check', action='store_true')
    args = parser.parse_args()
    if args.self_check:
        if args.mapping or args.live or args.malie or args.offset:
            parser.error('--self-check is standalone')
        self_check()
        return 0
    if args.mapping:
        if args.live or args.malie or args.offset:
            parser.error('--mapping is exclusive with single-pair arguments')
        pairs = json.loads(args.mapping.read_text())
        if not isinstance(pairs, list) or not pairs:
            parser.error('mapping must be a non-empty list of pairs')
        base = args.mapping.resolve().parent
    else:
        if not args.live or not args.malie:
            parser.error('provide both --live and --malie, or --mapping')
        pairs = [{'live': str(args.live), 'malie': str(args.malie), 'offset': args.offset}]
        base = Path.cwd()
    results = []
    for pair in pairs:
        live, live_hash = load_png(base / Path(pair['live']).expanduser())
        malie, malie_hash = load_png(base / Path(pair['malie']).expanduser())
        results.append({'label': pair.get('label', Path(pair['live']).name),
                        'live_sha256': live_hash, 'malie_sha256': malie_hash,
                        **compare(live, malie, pair.get('offset'))})
    print(json.dumps(results, indent=2))
    return int(not all(result['exact_visible_rgb'] for result in results))


if __name__ == '__main__':
    try:
        sys.exit(main())
    except (OSError, ValueError, TypeError, KeyError) as error:
        sys.exit(f'error: {error}')
