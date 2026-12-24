#!/usr/bin/env python3
"""Reconcile exact public set identity candidates in CardCorpus IT/EN indices.
Pin public sources; compare code+title or exact title+release. Split sets,
product families and missing corroboration stay candidates, never new cards.
"""
import argparse
import collections
import csv
import importlib.util
import re
import unicodedata
from pathlib import Path

spec=importlib.util.spec_from_file_location('coverage',Path(__file__).with_name('audit-catalog-coverage.py'))
audit=importlib.util.module_from_spec(spec);spec.loader.exec_module(audit)
REF='eddbb9e207f9717c7b6872d94d7fe607ad30e273'

def norm(value):return ''.join(c for c in unicodedata.normalize('NFKC',value or '').casefold() if c.isalnum())

def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--output-dir',type=Path,required=True);p.add_argument('--online',action='store_true');a=p.parse_args();out=a.output_dir.resolve()
    if not out.is_relative_to(audit.ROOT/'build'):raise ValueError('ignored output required')
    fetch=audit.Fetcher(out,a.online,2.0)
    local,_,manifest=audit.local_catalog();local=[item['set'] for (lang,code),item in local.items() if lang=='it-IT' and item['set']]
    result={'checked_at':audit.utc(),'catalog_revision':manifest['revision'],'pinned_ref':REF,'sources':{},'sets':[]}
    for language in ('italian','english'):
        url=f'https://raw.githubusercontent.com/cardcorpus/pokemon-card-dataset/{REF}/v1/sets/{language}.json'
        data,proof=fetch.get(url);result['sources'][language]=proof
        if not isinstance(data,dict):continue
        rows=data.get('sets',[])
        if data.get('setCount')!=len(rows) or len({r['id'] for r in rows})!=len(rows):raise ValueError('invalid source index')
        for r in rows:
            if r.get('catalog')!=language or r.get('language')!=('it' if language=='italian' else 'en'):raise ValueError('unexpected source catalog')
            cc_code=norm(r.get('code'));cc_name=norm(r.get('name'));date=r.get('released',{}).get('date');exact=[];overlap=[]
            for item in local:
                code=norm(item.get('abbreviation'));name=norm(item.get('name'));same_date=bool(date and item.get('release_date')==date)
                if cc_code and cc_code==code and (same_date or cc_name==name):exact.append(item['code'])
                elif cc_name and name==cc_name and same_date:exact.append(item['code'])
                elif (cc_code and cc_code==code) or (cc_name and cc_name==name):overlap.append(item['code'])
            result['sets'].append({'language':language,'source_id':r['id'],'code':r.get('code'),'name':r['name'],'release_date':date,'type':r.get('type'),'declared_cards':r.get('cardCount'),'exact_local_candidates':exact,'overlap_candidates':overlap,'status':'exact_candidate' if len(exact)==1 else 'multiple_local_candidates_review' if exact else 'overlap_review' if overlap else 'no_exact_local_candidate_not_proof_missing'})
    audit.json_write(out/'international-scope.json',result)
    with (out/'international-product-candidates.csv').open('w',encoding='utf-8',newline='') as f:
        fields=['language','source_id','code','name','release_date','type','declared_cards','status','exact_local_candidates','overlap_candidates'];w=csv.DictWriter(f,fieldnames=fields);w.writeheader();w.writerows(result['sets'])
    print(collections.Counter((r['language'],r['status']) for r in result['sets']))

if __name__=='__main__':main()
