#!/usr/bin/env python3
"""Corroborate selected local audit candidates with pinned public CardCorpus data.

This is a second witness, not a bulk import and not guaranteed independent in
both datasets' original source ancestry. No Dex data is transmitted. Only
public set identities are used to fetch the published JSON. Results stay under
ignored build/ and never modify the application's catalog.
"""
import argparse
import collections
import hashlib
import importlib.util
import json
from pathlib import Path
import sys
from urllib.parse import quote,urlparse
from urllib.request import urlopen

import catalog_layout as layout

spec=importlib.util.spec_from_file_location('audit_dex_catalog',Path(__file__).with_name('audit-dex-catalog.py'))
audit=importlib.util.module_from_spec(spec);sys.modules[spec.name]=audit;spec.loader.exec_module(audit)
REVISION='eddbb9e207f9717c7b6872d94d7fe607ad30e273'
BASE=f'https://raw.githubusercontent.com/cardcorpus/pokemon-card-dataset/{REVISION}/v1/'
FINISH={'pokeBallHolo':'poke_ball','masterBallHolo':'master_ball','friendBallHolo':'friend_ball',
        'duskBallHolo':'dusk_ball','quickBallHolo':'quick_ball','loveBallHolo':'love_ball',
        'cosmosHolo':'cosmos_holo','crackedIceHolo':'cracked_ice'}


def fetch(path,cache):
    url=BASE+path;target=cache/(hashlib.sha256(url.encode()).hexdigest()+'.json')
    if not target.exists():
        with urlopen(url,timeout=25) as response:
            if response.status!=200 or urlparse(response.geturl()).hostname!='raw.githubusercontent.com':raise ValueError('Unexpected public source response')
            raw=response.read(16*1024*1024+1)
        if len(raw)>16*1024*1024:raise ValueError('Public set too large')
        layout.write(target,raw)
    raw=target.read_bytes();return json.loads(raw),{'url':url,'sha256':hashlib.sha256(raw).hexdigest()}


def choose_public_set(paper_set,source_rows):
    matches=[row for row in source_rows if row.get('catalog')=='japanese' and row.get('language')=='ja'
             and audit.normalized(row.get('name'))==audit.normalized(paper_set['name'])
             and ((row.get('code') or '').casefold()==paper_set['code'].casefold()
                  or (paper_set.get('releaseDate') and row.get('released',{}).get('date')==paper_set['releaseDate']))]
    return matches[0] if len(matches)==1 else None


def exact_identity(dex,public):
    name1=audit.normalized(dex.get('name'));name2=audit.normalized(public.get('englishName'))
    if not name1 or not name2 or name1!=name2:return 'name_conflict_or_missing'
    expected_type=audit.TYPE_MAP.get(dex.get('supertype'))
    if expected_type and public.get('cardType') and expected_type!=public['cardType']:return 'type_conflict'
    artist=audit.normalized(dex.get('artist'));artists={audit.normalized(a.get('name')) for a in public.get('artists',[])};artists.discard('')
    old_species=set(dex.get('nationalPokedexNumbers',[]));public_species={s['id'] for s in public.get('species',[])}
    if artist and artists and artist not in artists:return 'artist_conflict'
    if old_species and public_species and old_species!=public_species:return 'species_conflict'
    if (artist and artist in artists) or (old_species and old_species==public_species):return 'corroborated'
    return 'name_number_only'


def action_hint(row,public,finish):
    """Distinguish a missing row from a generic reverse that may need relabeling."""
    actual=set(row['ptl_finish_codes'])
    types={v.get('finish') for v in public.get('variants',[])}
    if 'reverse' not in actual:return 'possible_missing_printing'
    if 'reverse_holo' in types:return 'possible_additional_parallel'
    source_to_ptl={source:audit.FINISH_MAP[dex] for dex,source in FINISH.items()}
    source_to_ptl.update({'energy_symbol':'reverse+foil-energy','non_holo':'normal','holo':'holo','reverse_holo':'reverse'})
    parallels=[v for v in public.get('variants',[]) if v.get('role')=='parallel']
    unrepresented={v.get('finish') for v in parallels if source_to_ptl.get(v.get('finish')) not in actual}
    if unrepresented=={FINISH[finish]}:return 'possible_reclassify_generic_reverse'
    return 'ambiguous_generic_reverse'


def run(codes,archive,report,detached_byid,cache):
    idx=layout.read(archive/'index.json');paper={x['code']:x for x in idx['paper']['sets'] if x['language']=='ja-JP'}
    if idx['revision']!=report['catalog_revision']:raise ValueError('Audit was run against a different catalog revision')
    source,source_proof=fetch('sets/japanese.json',cache)
    results=[]
    for code in codes:
        set_row=paper.get(code)
        if not set_row:raise ValueError(f'Unknown Japanese set {code}')
        candidate=choose_public_set(set_row,source['sets'])
        if candidate is None:results.append(dict(code=code,status='unmatched_public_set'));continue
        sid=candidate['id'];parts=sid.split('/')
        if len(parts)!=2 or parts[0]!='japanese':raise ValueError('Invalid source ID')
        data,proof=fetch('sets/japanese/'+quote(parts[1],safe='')+'.json',cache)
        if data['id']!=sid:raise ValueError('Public source set identity mismatch')
        public_numbers=collections.defaultdict(list)
        for card in data['cards']:public_numbers[audit.number(card['number']['short'])].append(card)
        outcomes=[];checklist=[]
        def locate(dex_id):
            d=detached_byid[dex_id];found=public_numbers.get(audit.number(d['number']),[])
            if len(found)!=1:return None,'number_missing_or_ambiguous'
            return found[0],exact_identity(d,found[0])
        for row in report['variant_review']:
            if row['region']!='japanese' or row['ptl_set']!=code:continue
            for finish in row['missing_candidates']:
                if finish not in FINISH:continue
                public,status=locate(row['dex_id']);record=dict(dex_id=row['dex_id'],ptl=row['ptl'],finish=finish,identity=status)
                if status=='corroborated':
                    pattern=[v for v in public.get('variants',[]) if v.get('finish')==FINISH[finish]]
                    record['status']='public_finish_agrees' if len(pattern)==1 else 'public_finish_not_explicit' if not pattern else 'ambiguous_public_finish'
                    if len(pattern)==1:
                        record['source_card']=public['id'];record['public_variant']=pattern[0]['id'];record['action_hint']=action_hint(row,public,finish)
                else:record['status']='identity_review'
                outcomes.append(record)
        for row in report['japanese_sets']:
            if row['code']!=code or row['kind'] not in ('aligned_candidate','empty_checklist_candidate'):continue
            for did in row['missing_number_candidates']:
                public,status=locate(did);entry=dict(dex_id=did,status=status)
                if public is not None:entry['public_card']=public['id']
                checklist.append(entry)
        results.append(dict(code=code,public_set=sid,public_rows=len(data['cards']),source=proof,variant_summary=dict(collections.Counter(x['status'] for x in outcomes)),checklist_summary=dict(collections.Counter(x['status'] for x in checklist)),action_hints=dict(collections.Counter(x['action_hint'] for x in outcomes if 'action_hint' in x)),variants=outcomes,checklist=checklist))
    return dict(schema_version=1,public_revision=REVISION,public_index=source_proof,catalog_revision=idx['revision'],dex_input_sha256=report['dex_input_sha256'],sets=results)


def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--dex-cards',type=Path,required=True);p.add_argument('--catalog',type=Path,default=layout.CATALOG);p.add_argument('--sets',nargs='+',required=True);p.add_argument('--output-dir',type=Path,default=layout.ROOT/'build/DexAudit');args=p.parse_args()
    out=args.output_dir.resolve()
    if not out.is_relative_to((layout.ROOT/'build').resolve()):raise ValueError('Corroboration output must remain in ignored build/')
    report=layout.read(out/'audit.json');_,byid,_,sha=audit.load_dex(args.dex_cards.resolve())
    if sha!=report['dex_input_sha256']:raise ValueError('Dex input changed; rerun the offline audit first')
    cache=out/'public-cardcorpus'/REVISION;cache.mkdir(parents=True,exist_ok=True)
    result=run(args.sets,args.catalog,report,byid,cache);layout.write(out/'corroboration.json',layout.encode_index(result))
    for row in result['sets']:print(row['code'],row.get('public_rows'),row.get('variant_summary'),row.get('action_hints'),row.get('checklist_summary'))

if __name__=='__main__':main()
