"""Versioned per-expansion catalogue layout, reusable by all generators.

No network. Only dataset metadata and public reference maps are handled. The
archive index is published last, after checksums are recalculated. All source
records and lookup keys survive the v1 migration exactly.
"""
import argparse
import collections
import hashlib
import json
from pathlib import Path
import re

ROOT=Path(__file__).resolve().parents[1]
DATA=ROOT/'PokeTrainerLabData/Sources/PokeTrainerLabData'
CATALOG=DATA/'Catalog'
PHYSICAL_MANIFEST='snapshot-manifest-v1.json'
OLD_FILES=['catalog-repair-v1.json','english-artwork-v1.json','localized-artwork-v1.json','pocket-catalog-v1.json']

def encode(value):
    return (json.dumps(value,ensure_ascii=False,sort_keys=True,separators=(',',':'),allow_nan=False)+'\n').encode()

def encode_index(value):
    return (json.dumps(value,ensure_ascii=False,sort_keys=True,indent=2,allow_nan=False)+'\n').encode()

def read(path):
    def unique(pairs):
        result={}
        for k,v in pairs:
            if k in result: raise ValueError(f'duplicate key {k} in {path}')
            result[k]=v
        return result
    return json.loads(path.read_bytes(),object_pairs_hook=unique)

def write(path, raw):
    if path.exists() and path.read_bytes()==raw: return
    path.parent.mkdir(parents=True,exist_ok=True)
    temp=path.with_suffix('.tmp');temp.write_bytes(raw);temp.replace(path)

def token(value):
    if not isinstance(value,str) or not re.fullmatch(r'[A-Za-z0-9._+\-]+',value) or value in ('.','..'):
        raise ValueError(f'unsafe catalog component {value!r}')
    return value

def paper_path(language, code):
    language=token(language);code=token(code)
    return f'japanese/sets/{code}.json' if language=='ja-JP' else f'international/{language}/sets/{code}.json'

def artwork_path(language, code):
    return 'artwork/'+paper_path(language,code)

def pocket_path(code):
    return f'pocket/sets/{token(code)}.json'

def descriptor(root,path):
    p=root/path
    if p.is_symlink() or not p.is_file():raise ValueError(f'not a regular file: {path}')
    raw=p.read_bytes()
    return dict(path=path,size=len(raw),sha256=hashlib.sha256(raw).hexdigest())

def verified(root,desc):
    path=desc['path']; parts=path.split('/')
    if not parts or any(token(x)!=x for x in parts):raise ValueError('invalid path')
    if descriptor(root,path)!=desc:raise ValueError(f'stale descriptor {path}')
    return read(root/path)

def legacy_parts(key,count):
    parts=key.split('|')
    if len(parts)!=count or not all(parts):raise ValueError(f'bad repair key {key}')
    return parts

def set_for_lookup(key):
    # The legacy flat key is SET-NUMBER. Retain the whole key in the shard;
    # lookup uses this same partition even for punctuation in a set code.
    code,sep,number=key.rpartition('-')
    if not sep or not number:raise ValueError(f'invalid legacy artwork key {key}')
    return token(code)

def partition_artwork(repair,english,localized):
    if any(x['schemaVersion']!=1 for x in (repair,english,localized)):raise ValueError('unknown legacy artwork version')
    parts={}
    def part(language,code):
        return parts.setdefault((language,code),dict(schemaVersion=1,language=language,setCode=code,cards={},branding={},printings={},englishEntries={},numericAliases={},ambiguousNumericKeys=[],localizedEntries={}))
    for field,n in (('cards',3),('branding',2),('printings',4)):
        for key,value in repair.get(field,{}).items():
            language,code,*_=legacy_parts(key,n);part(language,code)[field][key]=value
    for field,dest in (('entries','englishEntries'),('numericAliases','numericAliases')):
        for key,value in english[field].items():part('en-US',set_for_lookup(key))[dest][key]=value
    for key in english['ambiguousNumericKeys']:part('en-US',set_for_lookup(key))['ambiguousNumericKeys'].append(key)
    for language,entries in localized['entries'].items():
        for key,value in entries.items():part(language,set_for_lookup(key))['localizedEntries'][key]=value
    return parts

def assemble_artwork(parts,provenance):
    repair=dict(schemaVersion=1,cards={},branding={});english=dict(schemaVersion=1,source=provenance['englishSource'],entries={},numericAliases={},ambiguousNumericKeys=[])
    localized=dict(schemaVersion=1,evidence=provenance['localizedEvidence'],entries={language:{} for language in provenance['localizedLanguages']})
    if provenance['hasPrintings']:repair['printings']={}
    def append(destination,source):
        if destination.keys() & source.keys():raise ValueError('duplicate artwork key across shards')
        destination.update(source)
    for part in parts:
        for field in ('cards','branding','printings'):
            if field in repair:append(repair[field],part[field])
            elif part[field]:raise ValueError('unexpected printing map')
        append(english['entries'],part['englishEntries']);append(english['numericAliases'],part['numericAliases']);english['ambiguousNumericKeys'].extend(part['ambiguousNumericKeys'])
        if part['localizedEntries']:append(localized['entries'].setdefault(part['language'],{}),part['localizedEntries'])
    english['ambiguousNumericKeys'].sort()
    return repair,english,localized

def artwork_provenance(repair,english,localized):
    return dict(englishSource=english['source'],localizedEvidence=localized['evidence'],localizedLanguages=sorted(localized['entries']),hasPrintings='printings' in repair)

def build_index(root,provenance,pocket_sources):
    paper=read(root/'paper'/PHYSICAL_MANIFEST); paper_sets=[]
    for shard in paper['shards']:
        path='paper/'+shard['path']; desc=descriptor(root,path)
        if any(desc[k]!=shard[k] for k in ('size','sha256')):raise ValueError(f'paper manifest mismatch {path}')
        row=read(root/path); metadata=row['set']
        if row['language']!=shard['language'] or row['setCode']!=shard['setCode'] or len(row['cards'])!=shard['cardCount']:raise ValueError('paper shard identity/count mismatch')
        paper_sets.append(dict(language=shard['language'],code=shard['setCode'],name=metadata['name'] if metadata else None,series=metadata['series_id'] if metadata else None,releaseDate=metadata['release_date'] if metadata else None,cardCount=shard['cardCount'],coverage=shard['coverage'],file=desc))
    series=descriptor(root,'paper/'+paper['series']['path'])
    if any(series[k]!=paper['series'][k] for k in ('size','sha256')):raise ValueError('series manifest mismatch')
    artwork=[]; parts=[]
    for path in sorted((root/'artwork').rglob('*.json')):
        row=read(path);lang,code=row['language'],row['setCode'];relative=path.relative_to(root).as_posix()
        if relative!=artwork_path(lang,code) or row['schemaVersion']!=1:raise ValueError('artwork path/identity mismatch')
        for field,n in [('cards',3),('branding',2),('printings',4)]:
            if any(legacy_parts(k,n)[:2]!=[lang,code] for k in row[field]):raise ValueError('mispartitioned repair key')
        for field in ('englishEntries','numericAliases','ambiguousNumericKeys','localizedEntries'):
            if any(set_for_lookup(k)!=code for k in row[field]):raise ValueError('mispartitioned lookup key')
            if field!='localizedEntries' and lang!='en-US' and row[field]:raise ValueError('non-English lookup key')
        artwork.append(dict(language=lang,code=code,file=descriptor(root,relative),entryCount=sum(len(row[k]) for k in ('cards','branding','printings','englishEntries','numericAliases','ambiguousNumericKeys','localizedEntries'))));parts.append(row)
    assemble_artwork(parts,provenance) # duplicate keys across shards fail closed
    pockets=[]
    for path in sorted((root/'pocket'/'sets').glob('*.json')):
        row=read(path);code=row['code'];relative=path.relative_to(root).as_posix()
        if relative!=pocket_path(code) or len({c['number'] for c in row['cards']})!=len(row['cards']):raise ValueError('Pocket path or identity mismatch')
        metadata={k:v for k,v in row.items() if k!='cards'}
        pockets.append(dict(metadata=metadata,cardCount=len(row['cards']),file=descriptor(root,relative)))
    # Explicit order retained from legacy roster for exact round-trip, not sorted display ordering.
    order=pocket_sources.get('order',[]);lookup={p['metadata']['code']:p for p in pockets}
    if len(order)!=len(lookup) or set(order)!=set(lookup):raise ValueError('Pocket ordering mismatch')
    pockets=[lookup[c] for c in order]
    result=dict(schemaVersion=1,completeGlobalCatalog=False,paper=dict(manifest=descriptor(root,'paper/'+PHYSICAL_MANIFEST),series=series,setCount=paper['setCount'],cardCount=paper['cardCount'],sets=paper_sets),artwork=dict(provenance=provenance,sets=artwork),pocket=dict(sources=pocket_sources['sources'],schemaVersion=1,sets=pockets))
    corrections=[]
    for path in sorted((root/'printing-corrections').rglob('*.json')):
        row=read(path);lang,code=row['language'],row['setCode'];relative=path.relative_to(root).as_posix()
        if relative!='printing-corrections/'+paper_path(lang,code) or row['schemaVersion']!=1:raise ValueError('printing correction identity mismatch')
        if not row['entries']:raise ValueError('empty printing correction shard')
        for key,entry in row['entries'].items():
            if key!=entry['providerCardID']+'_'+lang+'__reverse' or not entry['providerCardID'].startswith(code+'-') or entry['fromType']!='reverse' or entry['mask']!='reverse' or not entry['toType'].startswith('reverse+foil-') or not entry['providerProducts'] or not entry['publicProducts']:raise ValueError('invalid printing correction')
        corrections.append(dict(language=lang,code=code,entryCount=len(row['entries']),file=descriptor(root,relative)))
    if corrections:result['printingCorrections']=corrections
    live=[]
    for path in sorted((root/'live-artwork').rglob('*.json')):
        row=read(path);lang,code=row['language'],row['setCode'];relative=path.relative_to(root).as_posix()
        if relative!='live-artwork/'+paper_path(lang,code) or row['schemaVersion']!=1 or not row['entries']:raise ValueError('invalid Live artwork shard')
        for base,entry in row['entries'].items():
            if not base.startswith(code+'-') or not entry['variants'] or not re.fullmatch('[a-f0-9]{32}',entry['hash128']):raise ValueError('invalid Live printing')
            if any(not (v==base+'_'+lang or v.startswith(base+'_'+lang+'__')) for v in entry['variants']):raise ValueError('invalid Live variant')
        live.append(dict(language=lang,code=code,entryCount=len(row['entries']),file=descriptor(root,relative)))
    if live:result['liveArtwork']=live
    result['revision']=hashlib.sha256(encode(result)).hexdigest()
    expected={'index.json',result['paper']['manifest']['path'],series['path'],*(x['file']['path'] for x in paper_sets+artwork+pockets+corrections+live)}
    actual={p.relative_to(root).as_posix() for p in root.rglob('*') if p.is_file()}
    if actual-{'index.json'}!=expected-{'index.json'}:raise ValueError(f'unlisted catalog files: {actual^expected}')
    return result

def refresh_index(root=CATALOG,provenance=None,pocket_sources=None):
    if provenance is None or pocket_sources is None:
        old=read(root/'index.json')
        provenance=provenance or old['artwork']['provenance']
        pocket_sources=pocket_sources or dict(sources=old['pocket']['sources'],order=[x['metadata']['code'] for x in old['pocket']['sets']])
    idx=build_index(root,provenance,pocket_sources);write(root/'index.json',encode_index(idx));return idx

def read_artwork(root=CATALOG):
    idx=read(root/'index.json')['artwork']
    return assemble_artwork([verified(root,entry['file']) for entry in idx['sets']],idx['provenance'])

def write_artwork(repair,english,localized,root=CATALOG):
    parts=partition_artwork(repair,english,localized);prov=artwork_provenance(repair,english,localized)
    expected={artwork_path(*key) for key in parts}
    old_paths={artwork_path(entry['language'],entry['code']) for entry in read(root/'index.json')['artwork']['sets']} if (root/'index.json').exists() else set()
    for key,row in sorted(parts.items()):write(root/artwork_path(*key),encode(row))
    for path in old_paths-expected:(root/path).unlink()
    return prov

def replace_repair(repair,root=CATALOG):
    _,english,localized=read_artwork(root);prov=write_artwork(repair,english,localized,root);refresh_index(root,provenance=prov)

def read_pocket(root=CATALOG):
    index=read(root/'index.json')['pocket'];return dict(schemaVersion=index['schemaVersion'],sources=index['sources'],sets=[verified(root,e['file']) for e in index['sets']])

def write_pocket(snapshot,root=CATALOG):
    if snapshot['schemaVersion']!=1:raise ValueError('invalid Pocket schema')
    order=[s['code'] for s in snapshot['sets']];paths={pocket_path(c) for c in order}
    if len(paths)!=len(order):raise ValueError('duplicate Pocket code')
    old_paths={pocket_path(e['metadata']['code']) for e in read(root/'index.json')['pocket']['sets']} if (root/'index.json').exists() else set()
    for s in snapshot['sets']:write(root/pocket_path(s['code']),encode(s))
    for path in old_paths-paths:(root/path).unlink()
    return dict(sources=snapshot['sources'],order=order)

def replace_pocket(snapshot,root=CATALOG):
    sources=write_pocket(snapshot,root);refresh_index(root,pocket_sources=sources)

def migrate(data=DATA):
    root=data/'Catalog'; legacy=data/'CatalogSnapshot'; resources=data/'Resources'
    if (root/'index.json').exists():raise ValueError('catalog already migrated')
    repair,english,localized,pocket=[read(resources/x) for x in OLD_FILES]
    manifest=read(legacy/PHYSICAL_MANIFEST)
    expected={PHYSICAL_MANIFEST,'series.json',*(f'set-{s["language"]}--{s["setCode"]}.json' for s in manifest['shards'])}
    if {p.name for p in legacy.iterdir()}!=expected or any(not p.is_file() or p.is_symlink() for p in legacy.iterdir()):raise ValueError('unexpected legacy files; refusing migration')
    for shard in manifest['shards']:
        raw=(legacy/shard['path']).read_bytes()
        if len(raw)!=shard['size'] or hashlib.sha256(raw).hexdigest()!=shard['sha256']:raise ValueError('legacy paper checksum mismatch')
        shard['path']=paper_path(shard['language'],shard['setCode']);write(root/'paper'/shard['path'],raw)
    manifest['schemaVersion']=2
    write(root/'paper'/'series.json',(legacy/'series.json').read_bytes())
    write(root/'paper'/PHYSICAL_MANIFEST,encode(manifest))
    prov=write_artwork(repair,english,localized,root);sources=write_pocket(pocket,root)
    idx=refresh_index(root,prov,sources)
    if read_artwork(root)!=(repair,english,localized) or read_pocket(root)!=pocket:raise ValueError('lossless migration check failed')
    # Remove only source files whose bytes were verified and reproduced.
    for name in OLD_FILES:(resources/name).unlink()
    for name in sorted(expected):(legacy/name).unlink()
    legacy.rmdir();return idx

def main():
    parser=argparse.ArgumentParser(description=__doc__);commands=parser.add_mutually_exclusive_group(required=True);commands.add_argument('--migrate-v1',action='store_true');commands.add_argument('--check',action='store_true');commands.add_argument('--refresh-index',action='store_true');commands.add_argument('--import-repair',type=Path);args=parser.parse_args()
    if args.migrate_v1:idx=migrate()
    elif args.import_repair:replace_repair(read(args.import_repair));idx=read(CATALOG/'index.json')
    elif args.refresh_index:idx=refresh_index()
    else:
        idx=read(CATALOG/'index.json');actual=build_index(CATALOG,idx['artwork']['provenance'],dict(sources=idx['pocket']['sources'],order=[p['metadata']['code'] for p in idx['pocket']['sets']]))
        if idx!=actual or (CATALOG/'index.json').read_bytes()!=encode_index(actual):raise ValueError('stale catalog index')
    print(f"{idx['paper']['setCount']} paper sets / {idx['paper']['cardCount']} cards; {len(idx['artwork']['sets'])} artwork shards; {len(idx['pocket']['sets'])} Pocket sets; revision {idx['revision']}")

if __name__=='__main__':main()
