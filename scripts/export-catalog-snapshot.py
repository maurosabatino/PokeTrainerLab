#!/usr/bin/env python3
"""Deterministic public catalogue export from a read-only QA SQLite snapshot."""
import argparse
import collections
import hashlib
import json
from pathlib import Path
import re
import sqlite3
import sys
from urllib.parse import urlsplit
import catalog_layout

ROOT=Path(__file__).resolve().parents[1]
DEFAULT=catalog_layout.CATALOG/'paper'
SERIES='id name number_of_set sort_order'.split()
SETS='code language name abbreviation records_count total_count release_date legal_standard legal_expanded resource_path hash logo_url symbol_url series_id sort_order'.split()
CARDS='id language set_code set_abbreviation name card_type regulation_mark collector_number_full collector_number_numerator collector_number_denominator collector_number_numeric rarity_designation rarity_icon foil_type foil_mask illustrator variant_id functional_card_id deck_limit_id localized_name_key archetype_id source_provider image_front image_foil image_etch pokemon_details_json trainer_details_json energy_details_json rule_marks_json rules_json'.split()
JSON_COLS={'pokemon_details_json','trainer_details_json','energy_details_json','rule_marks_json','rules_json'}
PUBLIC_HOSTS={'assets.tcgdex.net','www.pokemon-card.com'}
MANIFEST='snapshot-manifest-v1.json'


def encoded(value):return (json.dumps(value,ensure_ascii=False,sort_keys=True,separators=(',',':'),allow_nan=False)+'\n').encode()


def public_url(value):
    if value is None:return
    u=urlsplit(value)
    if u.scheme!='https' or u.hostname not in PUBLIC_HOSTS or u.username or u.password or u.port or u.query or u.fragment:raise ValueError('Non-allowlisted/public asset URL; review source policy, not data')


def read_rows(db,table,columns,order):
    return [dict(row) for row in db.execute(f'SELECT {", ".join(columns)} FROM {table} ORDER BY {order}')]


def snapshot(db):
    db.row_factory=sqlite3.Row
    db.execute('BEGIN') # one consistent read-only snapshot
    if db.execute('PRAGMA quick_check').fetchone()[0]!='ok':raise ValueError('DB quick_check failed')
    series=read_rows(db,'series',SERIES,'id')
    series_ids={r['id'] for r in series}
    sets={}
    for r in read_rows(db,'card_set',SETS,'language,code'):
        if r['series_id'] not in series_ids:raise ValueError('Unknown series for set')
        if r['resource_path']:raise ValueError('Nonempty resource_path requires review before publication')
        for k in ('legal_standard','legal_expanded'):
            if r[k] not in (0,1):raise ValueError('Invalid legality flag')
            r[k]=bool(r[k])
        for k in ('logo_url','symbol_url'):public_url(r[k])
        sets[r['language'],r['code']]=r
    groups=collections.defaultdict(list); excluded=0
    for r in read_rows(db,'pokemon_card',CARDS,'language,set_code,id'):
        # Dex imports can persist synthetic variants with source_provider tcgDex.
        # Never publish derived user-specific card records or their identifiers.
        if '__dex_' in r['id'] or '__dex_' in r['variant_id']:
            excluded+=1; continue
        if r['source_provider']!='tcgDex' or r['id']!=r['variant_id']:raise ValueError('Unexpected public provider identity; review before publishing')
        if r['language'] not in ('it-IT','ja-JP'):raise ValueError('Unexpected locale outside declared QA scope')
        for k in ('image_front','image_foil','image_etch'):public_url(r[k])
        for k in JSON_COLS:
            if r[k] is not None:r[k]=json.loads(r[k])
            if k in ('rule_marks_json','rules_json'):
                if not isinstance(r[k],list):raise ValueError('Expected rules array')
            elif r[k] is not None and not isinstance(r[k],dict):raise ValueError('Expected detail object')
        groups[r['language'],r['set_code']].append(r)
    db.rollback()
    payloads={'series.json':encoded({'schemaVersion':1,'records':series})}; shards=[]
    for key in sorted(sets.keys() | groups.keys()):
        language,code=key; metadata=sets.get(key); cards=groups.get(key,[])
        if language not in ('it-IT','ja-JP') or not re.fullmatch(r'[A-Za-z0-9._+\-]+',code) or code in ('.','..'):raise ValueError('Invalid shard identity')
        path=catalog_layout.paper_path(language,code)
        numbers=len({r['collector_number_numerator'] for r in cards})
        expected=max(metadata['records_count'],metadata['total_count']) if metadata else None
        status=('orphanSetMetadata' if metadata is None else 'empty' if not cards else 'belowExpected' if numbers<expected else 'atLeastExpected')
        raw=encoded({'schemaVersion':1,'language':language,'setCode':code,'set':metadata,'cards':cards})
        payloads[path]=raw
        shards.append(dict(path=path,language=language,setCode=code,sha256=hashlib.sha256(raw).hexdigest(),size=len(raw),cardCount=len(cards),distinctNumbers=numbers,expectedNumbers=expected,coverage=status))
    raw=payloads['series.json']; manifest=dict(schemaVersion=2,kind='scopedSnapshot',source='public TCGdex records from expanded QA snapshot',completeGlobalCatalog=False,languages=['it-IT','ja-JP'],series=dict(path='series.json',sha256=hashlib.sha256(raw).hexdigest(),size=len(raw),count=len(series)),shards=shards,setCount=len(sets),cardCount=sum(len(v) for v in groups.values()),coverage=dict(collections.Counter(s['coverage'] for s in shards)))
    payloads[MANIFEST]=encoded(manifest)
    return payloads,manifest,excluded


def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--db',type=Path,required=True);p.add_argument('--output',type=Path,default=DEFAULT);p.add_argument('--check',action='store_true');args=p.parse_args()
    with sqlite3.connect(args.db.resolve().as_uri()+'?mode=ro',uri=True) as db:payloads,manifest,excluded=snapshot(db)
    root=args.output
    if args.check:
        if not root.is_dir() or {p.relative_to(root).as_posix() for p in root.rglob('*') if p.is_file()}!=set(payloads):raise ValueError('Missing/unlisted snapshot file')
        for name,value in payloads.items():
            if (root/name).read_bytes()!=value:raise ValueError(f'Stale snapshot: {name}')
    else:
        root.mkdir(parents=True,exist_ok=True)
        extra={p.relative_to(root).as_posix() for p in root.rglob('*') if p.is_file()}-set(payloads)
        if extra:raise ValueError(f'Refusing to overwrite snapshot with extra files: {sorted(extra)}')
        # Publish manifest last; an interrupted run cannot falsely validate.
        for name,value in payloads.items():
            catalog_layout.write(root/name,value)
        if root.resolve()==DEFAULT.resolve() and (catalog_layout.CATALOG/'index.json').exists():catalog_layout.refresh_index()
    print(f'{manifest["cardCount"]} public cards, {manifest["setCount"]} sets, {len(manifest["shards"])} shards, {sum(map(len,payloads.values())):,} bytes; filtered {excluded} synthetic records (not exported)')
    print(json.dumps(manifest['coverage'],sort_keys=True))


if __name__=='__main__':
    try:main()
    except (ValueError,OSError,sqlite3.Error) as e:sys.exit(str(e))
