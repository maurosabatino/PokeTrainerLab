#!/usr/bin/env python3
"""Verify official publisher roster for exact Japanese product labels; metadata only.
Fetch the publisher's documented public web search options, then paginate the
selected exact product. Distinguish public results from full physical roster;
secret-rarity cards omitted by the archive remain unverified. No image bytes.
"""
import argparse
import collections
import importlib.util
import re
from pathlib import Path
from urllib.parse import urlencode
from html import unescape

ROOT=Path(__file__).resolve().parents[1]
spec=importlib.util.spec_from_file_location('coverage',Path(__file__).with_name('audit-catalog-coverage.py'))
audit=importlib.util.module_from_spec(spec);spec.loader.exec_module(audit)
audit.ALLOWED_HOSTS |= {'www.pokemon-card.com','limitlesstcg.com','www.limitlesstcg.com'}
BASE='https://www.pokemon-card.com'
OPTIONS=re.compile(r'\{\s*name:\s*"pg",\s*value:\s*"([^"\s]+)",\s*group:\s*"group-item-name",\s*label:\s*"([^"]+)"\s*\}')


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--output-dir',type=Path,required=True)
    p.add_argument('--product-label',required=True)
    p.add_argument('--set-code',required=True)
    p.add_argument('--cardcorpus-set-id',help='Optional independently pinned Japanese roster and text')
    p.add_argument('--page-budget',type=int,default=10)
    p.add_argument('--online',action='store_true')
    a=p.parse_args();out=a.output_dir.resolve()
    if not out.is_relative_to(ROOT/'build'):raise ValueError('ignored build output required')
    fetch=audit.Fetcher(out,a.online,2.0)
    website,proof=fetch.get(BASE+'/card-search/','html')
    result={'checked_at':audit.utc(),'code':audit.safe_token(a.set_code),'product_label':a.product_label,'option_evidence':proof}
    matches={key for key,label in OPTIONS.findall(website or '') if unescape(label)==a.product_label}
    result['matching_filter_ids']=sorted(matches)
    if len(matches)==1:
        pg=next(iter(matches));cards={};pages=[];total=None;maxpage=None
        for index in range(1,max(1,min(30,a.page_budget))+1):
            query=urlencode({'pg':pg,'regulation_sidebar_form':'all','se_ta':'','page':index})
            payload,proof=fetch.get(BASE+'/card-search/resultAPI.php?'+query)
            if not isinstance(payload,dict) or payload.get('result')!=1 or payload.get('thisPage')!=index:break
            if a.product_label not in payload.get('searchCondition',[]):break
            if total is None:total=payload.get('hitCnt');maxpage=payload.get('maxPage')
            if payload.get('hitCnt')!=total or payload.get('maxPage')!=maxpage:break
            for row in payload.get('cardList',[]):
                identity=audit.safe_token(row['cardID'])
                if identity in cards:raise ValueError('duplicate publisher card ID')
                cards[identity]={'publisher_id':identity,'artwork_reference':row.get('cardThumbFile'),'name':row.get('cardNameViewText')}
            pages.append(proof)
            if index>=maxpage:break
        result['official']={'declared_hits':total,'declared_pages':maxpage,'verified_pages':len(pages),'unique_ids':len(cards),'complete_search_result':len(pages)==maxpage and len(cards)==total,'roster':list(cards.values()),'page_evidence':pages}
        if cards:
            sample=next(iter(cards));detail,evidence=fetch.get(f'{BASE}/card-search/details.php/card/{sample}/regu/all','html')
            number=re.search(r'&nbsp;(\d+)&nbsp;/&nbsp;(\d+)&nbsp;',detail or '')
            code_match=re.search(r'class="img-regulation" alt="([^"]+)"',detail or '')
            result['detail_sample']={'publisher_id':sample,'evidence':evidence,'number':number.group(1) if number else None,'printed_denominator':number.group(2) if number else None,'printed_set_code':code_match.group(1) if code_match else None,'exact_set_match':bool(code_match and code_match.group(1)==a.set_code),'has_gameplay_sections':bool(detail and 'RightBox-inner' in detail and ('ワザ' in detail or 'トレーナーズ' in detail))}
    page,proof=fetch.get('https://limitlesstcg.com/cards/jp/'+audit.safe_token(a.set_code),'html')
    numbers=sorted({int(n) for n in re.findall(r'href="/cards/jp/'+re.escape(a.set_code)+r'/(\d+)"',page or '')})
    result['limitless']={'evidence':proof,'unique_numbered_links':len(numbers),'numbers':numbers}
    if a.cardcorpus_set_id:
        if not re.fullmatch(r'japanese/[a-z0-9-]+',a.cardcorpus_set_id):raise ValueError('invalid CardCorpus set ID')
        root='https://raw.githubusercontent.com/cardcorpus/pokemon-card-dataset/eddbb9e207f9717c7b6872d94d7fe607ad30e273/v1/'
        roster,proof=fetch.get(root+'sets/'+a.cardcorpus_set_id+'.json')
        text,text_proof=fetch.get(root+'text/'+a.cardcorpus_set_id+'.json')
        item={'roster_evidence':proof,'text_evidence':text_proof}
        if isinstance(roster,dict) and roster.get('id')==a.cardcorpus_set_id and roster.get('cardCount')==len(roster.get('cards',[])):
            entries=roster['cards'];nums=[audit.nkey(x.get('number',{}).get('short')) for x in entries]
            item.update(total_entries=len(entries),unique_numbers=len(set(nums)),rarities=dict(collections.Counter(x.get('rarity','unknown') for x in entries)),numbers_outside_limitless=sorted(set(nums)-{str(n) for n in numbers}))
        result['cardcorpus']=item
    audit.json_write(out/'publisher-roster.json',result)
    print('Official',result.get('official',{}).get('unique_ids'),'Limitless',len(numbers))

if __name__=='__main__':main()
