#!/usr/bin/env python3
"""Read-only Prize Pack coverage against exact CardCorpus original printing pointers.
Source label translation (play_pokemon_stamp vs player-rewards-program) is a
candidate, not identity proof. Deduplicate base/finish/stamp across products;
series memberships remain separate. Use only public catalog columns in QA.
"""
import argparse
import collections
import csv
import importlib.util
import re
import sqlite3
import unicodedata
from pathlib import Path

spec=importlib.util.spec_from_file_location('coverage',Path(__file__).with_name('audit-catalog-coverage.py'))
audit=importlib.util.module_from_spec(spec);spec.loader.exec_module(audit)
REF='eddbb9e207f9717c7b6872d94d7fe607ad30e273'
FINISH={'non_holo':'normal','holo':'holo','cosmos_holo':'holo+foil-cosmos','reverse_holo':'reverse'}

def norm(value):return "".join(c for c in unicodedata.normalize("NFKC",value or "").casefold() if c.isalnum())

def candidate_token(finish):
    value=FINISH.get(finish)
    if value is None:return None
    return frozenset(value.split('+')+['stamp-player-rewards-program'])

def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--db',type=Path,required=True);p.add_argument('--scope',type=Path,required=True);p.add_argument('--output-dir',type=Path,required=True);p.add_argument('--online',action='store_true');a=p.parse_args();out=a.output_dir.resolve()
    if not out.is_relative_to(audit.ROOT/'build'):raise ValueError('ignored output required')
    scope=audit.read_json(a.scope);fetch=audit.Fetcher(out,a.online,2.0)
    by_source={r['source_id']:r['exact_local_candidates'] for r in scope['sets'] if r['language']=='italian'}
    eligible=[r for r in scope['sets'] if r['language']=='italian' and r['name'].startswith('Buste premio Play! Pokémon serie ')]
    by_slot=collections.defaultdict(list)
    with sqlite3.connect(a.db.resolve().as_uri()+'?mode=ro',uri=True) as db:
        db.execute('PRAGMA query_only=ON')
        for code,number,variant,finish,artist in db.execute("SELECT set_code,collector_number_numerator,variant_id,foil_type,illustrator FROM pokemon_card WHERE language='it-IT'"):
            if '__dex_' in variant:continue
            by_slot[(code,audit.nkey(number))].append((variant,finish or '',artist or ''))
    rows=[];sets=[]
    for r in eligible:
        path=r['source_id'];
        if not re.fullmatch(r'italian/[a-z0-9-]+',path):raise ValueError('unsafe source identity')
        payload,proof=fetch.get(f'https://raw.githubusercontent.com/cardcorpus/pokemon-card-dataset/{REF}/v1/sets/{path}.json')
        if not isinstance(payload,dict) or payload.get('id')!=path or len(payload.get('cards',[]))!=r['declared_cards']:
            sets.append({'source_id':path,'status':'roster_unverified','source_evidence':proof});continue
        cards=payload['cards'];start=len(rows)
        for card in cards:
            original=card.get('picture',{}).get('front',{}).get('of',{})
            target=original.get('set');number=audit.nkey(original.get('card'));exact=by_source.get(target,[])
            # Missing/ambiguous source identity still counted in report, not auto-joined.
            set_code=exact[0] if len(exact)==1 else None
            local=by_slot.get((set_code,number),[]) if number and set_code and original.get('relation')=='original' else []
            credits={norm(x.get('name')) for x in card.get('artists',[]) if x.get('name')}|({norm(card.get('credit'))} if card.get('credit') else set())
            local_credits={norm(x[2]) for x in local if x[2]}
            anchor='artist_agrees' if credits&local_credits else 'artist_conflict_review' if credits and local_credits else 'artist_unavailable'
            identity_collision=len({x[0].split('__',1)[0] for x in local})>1
            for v in card.get('variants',[]):
                stamp=v.get('stamp');finish=v.get('finish');token=candidate_token(finish)
                matches=[x[0] for x in local if token is not None and frozenset(x[1].split('+'))==token]
                other_stamp=[x[0] for x in local if 'stamp-player-rewards-program' in x[1].split('+') or 'play! pokémon'==x[1].casefold()]
                status=('stamp_schema_unmapped' if stamp!='play_pokemon_stamp' or token is None else 'source_identity_unmapped' if not set_code or not number or original.get('relation')!='original' else 'base_slot_absent' if not local else 'base_identity_collision_review' if identity_collision else 'artist_conflict_review' if anchor=='artist_conflict_review' else 'same_stamp_finish_candidate' if matches else 'other_finish_stamp_candidate' if other_stamp else 'stamp_not_found_candidate')
                rows.append({'series':path,'base_source_set':target,'base_source_number':number,'local_set':set_code,'stamp':stamp,'finish':finish,'status':status,'artist_anchor':anchor,'variant_candidates':matches,'other_stamp_candidates':other_stamp})
        sets.append({'source_id':path,'status':'verified_roster','roster_rows':len(cards),'variant_associations':len(rows)-start,'source_evidence':proof})
    key=lambda r:(r['base_source_set'],r['base_source_number'],r['stamp'],r['finish'])
    distinct={key(r):r for r in rows if r['base_source_set'] and r['base_source_number']}
    result={'checked_at':audit.utc(),'catalog_revision':scope['catalog_revision'],'source_ref':REF,'series':sets,'variant_associations':len(rows),'unique_base_stamp_finish_candidates':len(distinct),'association_status':dict(collections.Counter(r['status'] for r in rows)),'unique_candidate_status':dict(collections.Counter(r['status'] for r in distinct.values())),'candidate_artist_anchors':dict(collections.Counter(r['artist_anchor'] for r in distinct.values())),'rows':rows}
    audit.json_write(out/'prize-pack-coverage.json',result)
    with (out/'prize-pack-coverage.csv').open('w',encoding='utf-8',newline='') as f:
        fields=['series','base_source_set','base_source_number','local_set','stamp','finish','status','artist_anchor','variant_candidates','other_stamp_candidates'];w=csv.DictWriter(f,fieldnames=fields);w.writeheader();w.writerows(rows)
    print({k:v for k,v in result.items() if k not in ('rows','series')})

if __name__=='__main__':main()
