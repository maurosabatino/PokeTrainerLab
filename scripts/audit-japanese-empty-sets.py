#!/usr/bin/env python3
"""Public-only audit: can empty Japanese sets be reconstructed from known data?
No user files, card inserts, or changes to the archive. Counts distinguish a
roster from exact-number gameplay text; text status is source-reported evidence,
not an assertion that the full transcription or printing is accurate.
"""
import argparse
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
import hashlib
import json
from pathlib import Path
import re
import unicodedata
from urllib.error import HTTPError, URLError
from urllib.parse import quote
from urllib.request import urlopen

import catalog_layout as layout

REVISION = 'eddbb9e207f9717c7b6872d94d7fe607ad30e273'
BASE = f'https://raw.githubusercontent.com/cardcorpus/pokemon-card-dataset/{REVISION}/v1/'
DEFAULT_OUTPUT = layout.ROOT / 'build/JapaneseEmptySets'


def normalized(text):
    return ''.join(c for c in unicodedata.normalize('NFKC', text or '').casefold() if c.isalnum())


def fetch(path, cache):
    url = BASE + path
    target = cache / (hashlib.sha256(url.encode()).hexdigest() + '.json')
    if not target.exists():
        with urlopen(url, timeout=20) as response:
            if response.geturl() != url or response.status != 200:
                raise ValueError('unexpected source response')
            raw = response.read(16 * 1024 * 1024 + 1)
        if len(raw) > 16 * 1024 * 1024:
            raise ValueError('source response too large')
        layout.write(target, raw)
    raw = target.read_bytes()
    return json.loads(raw), {'url': url, 'sha256': hashlib.sha256(raw).hexdigest()}


def select_set(local, public):
    matches = [
        row for row in public if row.get('catalog') == 'japanese' and row.get('language') == 'ja'
        and normalized(row.get('name')) == normalized(local['name'])
        and ((row.get('code') or '').casefold() == local['code'].casefold()
             or (local.get('releaseDate') and row.get('released', {}).get('date') == local['releaseDate']))
    ]
    return matches[0] if len(matches) == 1 else None


def gameplay_status(card, text):
    if not text:
        return 'missing_text'
    if (text.get('id') != card.get('id') or text.get('number', {}).get('printed') != card.get('number', {}).get('printed')
            or normalized(text.get('name')) != normalized(card.get('name'))):
        return 'identity_mismatch'
    if text.get('unsure') or text.get('checked') not in ('source', 'agreed', 'judged', 'picture'):
        return 'uncertain_transcription'
    data = text.get('text') or {}
    kind = data.get('kind')
    if kind == 'pokemon':
        if (not isinstance(data.get('hp'), int) or not data.get('types') or not data.get('stage')
                or not isinstance(data.get('retreat'), int)
                or not all(isinstance(data.get(key), list) for key in ('weakness', 'resistance', 'attacks', 'abilities', 'rules'))
                or not (data['attacks'] or data['abilities'])
                or (data['stage'].casefold() != 'basic' and not data.get('evolvesFrom'))):
            return 'incomplete_gameplay'
        if any(not a.get('name') or not isinstance(a.get('cost'), list) or not (a.get('damage') or a.get('text')) for a in data['attacks']):
            return 'incomplete_gameplay'
        if any(not a.get('name') or not a.get('text') for a in data['abilities']):
            return 'incomplete_gameplay'
    elif kind in ('trainer', 'energy'):
        if not data.get('subtype') or not isinstance(data.get('effect'), list):
            return 'incomplete_gameplay'
        if not data['effect'] and 'basic' not in data['subtype'].casefold():
            return 'incomplete_gameplay'
    else:
        return 'incomplete_gameplay'
    return 'structurally_complete'


def inspect(local, public, cache):
    row = {'code': local['code'], 'name': local['name'], 'status': 'unmatched_or_ambiguous'}
    source = select_set(local, public)
    if source is None:
        return row
    slug = source['id'].removeprefix('japanese/')
    if not re.fullmatch(r'[a-z0-9][a-z0-9+._-]*', slug):
        raise ValueError('invalid public set slug')
    row['publicSet'] = source['id']
    try:
        roster, proof = fetch('sets/japanese/' + quote(slug, safe='') + '.json', cache)
    except (HTTPError, URLError, TimeoutError) as exc:
        row.update(status='roster_unavailable', reason=str(exc))
        return row
    if roster.get('id') != source['id']:
        raise ValueError('public roster set mismatch')
    cards = roster['cards']
    row.update(status='roster_only', roster=proof, rosterCount=len(cards))
    try:
        text, proof = fetch('text/japanese/' + quote(slug, safe='') + '.json', cache)
    except (HTTPError, URLError, TimeoutError) as exc:
        row['reason'] = str(exc)
        return row
    if isinstance(text, list):
        text_rows = text
    else:
        text_rows = text.get('cards', [])
    by_id = {}
    duplicates = set()
    for entry in text_rows:
        key = entry.get('id')
        if key in by_id:
            duplicates.add(key)
        by_id[key] = entry
    counts = Counter()
    for card in cards:
        key = card.get('id')
        entry = by_id.get(key)
        status = 'identity_mismatch' if key in duplicates or (entry and entry.get('set') != source['id']) else gameplay_status(card, entry)
        counts[status] += 1
    row.update(status='text_audited', text=proof, textCount=len(text_rows), coverage=dict(counts))
    return row


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output-dir', type=Path, default=DEFAULT_OUTPUT)
    args = parser.parse_args()
    output = args.output_dir.resolve()
    if not output.is_relative_to((layout.ROOT / 'build').resolve()):
        raise ValueError('audit output must remain in ignored build/')
    index = layout.read(layout.CATALOG / 'index.json')
    cache = output / 'public' / REVISION
    cache.mkdir(parents=True, exist_ok=True)
    public, proof = fetch('sets/japanese.json', cache)
    selected = [s for s in index['paper']['sets'] if s['language'] == 'ja-JP' and s['coverage'] == 'empty']
    with ThreadPoolExecutor(max_workers=3) as executor:
        records = list(executor.map(lambda local: inspect(local, public['sets'], cache), selected))
    result = {'catalogRevision': index['revision'], 'publicRevision': REVISION, 'index': proof, 'sets': records}
    layout.write(output / 'audit.json', layout.encode_index(result))
    print('set statuses:', dict(Counter(r['status'] for r in records)))
    counts = Counter()
    for row in records:
        counts.update(row.get('coverage', {}))
        print(row['code'], row['status'], row.get('rosterCount'), row.get('coverage'))
    print('gameplay statuses:', dict(counts))


if __name__ == '__main__':
    main()
