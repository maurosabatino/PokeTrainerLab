#!/usr/bin/env python3
"""Repair orphan set metadata from pinned public TCGdex evidence.

Default = deterministic offline reproduction. --refresh-evidence queries only
the affected set metadata endpoints, preferring the catalog locale and using
English only for an exact matching roster. No personal data or card edits.
"""
import argparse, collections, hashlib, json, pathlib, sys, urllib.error, urllib.request
import catalog_layout as layout

ROOT=layout.CATALOG
EVIDENCE=pathlib.Path(__file__).resolve().parent/'catalog-evidence'/'orphan-set-metadata-v1.json'

def norm(number):
    number=str(number).strip().lower()
    return str(int(number)) if number.isdecimal() else number

def fetch(language, code):
    preferred=language.split('-')[0]
    for locale in dict.fromkeys([preferred,'en'] if preferred != 'ja' else ['ja']):
        url=f'https://api.tcgdex.net/v2/{locale}/sets/{layout.token(code)}'
        try:
            with urllib.request.urlopen(url,timeout=20) as response:
                raw=response.read(5*1024*1024)
        except urllib.error.HTTPError as error:
            if error.code==404: continue
            raise
        data=json.loads(raw)
        if data['id']!=code: raise ValueError(f'provider identity mismatch: {code}')
        return dict(source=url,sourceSHA256=hashlib.sha256(raw).hexdigest(),locale=locale,
                    detail={k:data[k] for k in ('id','name','cardCount','releaseDate','serie','abbreviation','legal','logo','symbol') if k in data},
                    numbers=sorted({str(card['localId']) for card in data['cards']}))
    raise ValueError(f'no verified set metadata for {language}/{code}')

def asset(url):
    if not url:return None
    if not url.startswith('https://assets.tcgdex.net/') or '?' in url or '#' in url:
        raise ValueError('unexpected branding source')
    return url if url.endswith(('.webp','.png','.jpg')) else url+'.webp'

def apply(snapshot, manifest, evidence):
    series={x['id'] for x in layout.read(snapshot/'series.json')['records']}
    existing=[]
    for shard in manifest['shards']:
        row=layout.read(snapshot/shard['path'])
        if row['set']:existing.append(row['set'])
    total=0
    for shard in manifest['shards']:
        key=shard['language']+'|'+shard['setCode']
        entry=evidence.get(key)
        if not entry:continue
        row=layout.read(snapshot/shard['path'])
        # Existing metadata from the catalog is authoritative. Never overwrite.
        if row['set'] is not None:continue
        detail=entry['detail']; code=shard['setCode']; language=shard['language']
        roster={norm(c['collector_number_numerator']) for c in row['cards']}
        actual={norm(n) for n in entry['numbers']}
        series_id=detail['serie']['id']; abbreviation=detail['abbreviation']['official']
        if detail['id']!=code or series_id not in series or roster!=actual or not roster:
            raise ValueError(f'cannot corroborate exact set roster: {key}')
        if {c['set_abbreviation'] for c in row['cards']}!={abbreviation}:
            raise ValueError(f'collector abbreviation mismatch: {key}')
        count=detail['cardCount']; total_count=max(count.get('total',0),count.get('official',0),len(actual))
        official=count.get('official',total_count)
        legal=detail.get('legal',{}); logo=detail.get('logo'); symbol=detail.get('symbol'); date=detail.get('releaseDate')
        # Date is the primary displayed ordering; choose adjacent stable sort value.
        preceding=[s['sort_order'] for s in existing if s['language']==language and s['series_id']==series_id and (s.get('release_date') or '')<=(date or '')]
        order=max(preceding,default=0)+1
        row['set']=dict(code=code,language=language,name=detail['name'],abbreviation=abbreviation,records_count=official,total_count=total_count,release_date=date,
                        legal_standard=bool(legal.get('standard',False)),legal_expanded=bool(legal.get('expanded',False)),resource_path='',
                        hash='|'.join([code,detail['name'],str(official),str(total_count),logo or '',symbol or '']),
                        logo_url=asset(logo),symbol_url=asset(symbol),series_id=series_id,sort_order=order)
        raw=layout.encode(row);layout.write(snapshot/shard['path'],raw)
        shard.update(size=len(raw),sha256=hashlib.sha256(raw).hexdigest(),expectedNumbers=total_count,
                      coverage='atLeastExpected' if len(roster)>=total_count else 'belowExpected')
        existing.append(row['set']);total+=1
    manifest['setCount']=sum(x['coverage']!='orphanSetMetadata' for x in manifest['shards'])
    manifest['coverage']=dict(collections.Counter(x['coverage'] for x in manifest['shards']))
    layout.write(snapshot/layout.PHYSICAL_MANIFEST,layout.encode(manifest))
    return total

def main():
    parser=argparse.ArgumentParser(description=__doc__);parser.add_argument('--refresh-evidence',action='store_true');args=parser.parse_args()
    snapshot=ROOT/'paper';manifest=layout.read(snapshot/layout.PHYSICAL_MANIFEST)
    evidence=layout.read(EVIDENCE) if EVIDENCE.exists() else {'schemaVersion':1,'entries':{}}
    if evidence['schemaVersion']!=1:raise ValueError('invalid evidence schema')
    if args.refresh_evidence:
        keys=set(evidence['entries'])|{s['language']+'|'+s['setCode'] for s in manifest['shards'] if s['coverage']=='orphanSetMetadata'}
        for key in sorted(keys):
            language,code=key.split('|');evidence['entries'][key]=fetch(language,code)
        layout.write(EVIDENCE,layout.encode_index(evidence))
    count=apply(snapshot,manifest,evidence['entries']);index=layout.refresh_index()
    print(f'{count} orphan set(s) repaired; public catalog revision {index["revision"]}')
if __name__=='__main__':
    try:main()
    except (ValueError,OSError) as exc:sys.exit(str(exc))
