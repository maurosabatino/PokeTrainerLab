#!/usr/bin/env python3
"""Generate conservative exact-printing relabels from public datasets alone.

The local Dex audit suggested areas to examine; this generator never reads it.
Require exact paper set/card identity, a one-to-one finish layout, and either
matching marketplace product IDs or a uniquely determined complement whose
other products match. Generic/unknown reverses are not guessed by set or rarity.
"""
import argparse
import collections
from concurrent.futures import ThreadPoolExecutor
import hashlib
import json
from pathlib import Path
import threading
import time
import unicodedata
from urllib.error import HTTPError
from urllib.parse import quote,urlparse
from urllib.request import urlopen
import catalog_layout as layout

ROOT=layout.ROOT
REVISION='eddbb9e207f9717c7b6872d94d7fe607ad30e273'
BASE=f'https://raw.githubusercontent.com/cardcorpus/pokemon-card-dataset/{REVISION}/v1/'
TCGDEX='https://api.tcgdex.net/v2/ja/cards/'
PUBLIC_FINISH={'non_holo':'normal','holo':'holo','reverse_holo':'reverse','poke_ball':'reverse+foil-pokeball','master_ball':'reverse+foil-masterball','energy_symbol':'reverse+foil-energy','friend_ball':'reverse+foil-friendball','dusk_ball':'reverse+foil-duskball','quick_ball':'reverse+foil-quickball','love_ball':'reverse+foil-loveball'}
PATTERN=set(PUBLIC_FINISH.values())-{'normal','holo','reverse'}
MARKETS=('cardmarket','tcgplayer','cardtrader')
DENIED=set();LOCK=threading.Lock()


def norm(value):return ''.join(c for c in unicodedata.normalize('NFKC',value or '').casefold() if c.isalnum())
def num(value):return str(int(value)) if str(value).isascii() and str(value).isdigit() else str(value).casefold()
def digest(value):return hashlib.sha256(layout.encode(value)).hexdigest()


def fetch(url,cache):
    p=cache/(hashlib.sha256(url.encode()).hexdigest()+'.json');host=urlparse(url).hostname
    if not p.exists():
        with LOCK:
            if host in DENIED:raise ValueError('Provider declined automated access; no retries')
        time.sleep(.25)
        try:
            with urlopen(url,timeout=25) as response:
                if response.status!=200 or urlparse(response.geturl()).hostname!=host:raise ValueError('Unexpected public source response')
                raw=response.read(12*1024*1024+1)
        except HTTPError as exc:
            if exc.code in (403,429):
                with LOCK:DENIED.add(host)
            raise
        if len(raw)>12*1024*1024:raise ValueError('oversized response')
        layout.write(p,raw)
    return layout.read(p)


def same_set(local,source):
    return source.get('catalog')=='japanese' and source.get('language')=='ja' and norm(local['name'])==norm(source.get('name')) and (source.get('code') or '').casefold()==local['code'].casefold() and source.get('released',{}).get('date')==local.get('releaseDate')


def match_metadata(row,public):
    if norm(row['name'])!=norm(public.get('name')) or row['card_type']!=public.get('cardType'):return False
    artist=norm(row.get('illustrator'));artists={norm(a.get('name')) for a in public.get('artists',[])};artists.discard('')
    dex=set((row.get('pokemon_details_json') or {}).get('dexIDs',[]));species={s['id'] for s in public.get('species',[])}
    if artist and artists and artist not in artists:return False
    if dex and species and dex!=species:return False
    return bool((artist and artist in artists) or (dex and dex==species))


def raw_slug(variant):
    if variant.get('size') not in (None,'standard') or variant.get('stamp') or variant.get('subtype'):return None
    t=variant.get('type');foil=variant.get('foil')
    return t+'+foil-'+foil.casefold().replace(' ','-').replace('_','-') if isinstance(t,str) and foil else t


def products(variant,public=False):
    if public:return {m:[v['product']] for m in MARKETS if (v:=variant.get(m)) and isinstance(v.get('product'),int) and v['product']>0}
    return {m:[v] for m in MARKETS if isinstance(v:=(variant.get('thirdParty') or {}).get(m),int) and v>0}


def shares_product(a,b):
    common=set(a)&set(b)
    return bool(common and all(set(a[k])==set(b[k]) for k in common))


def match_layout(rows,public):
    """The current catalog has exactly one generic reverse standing for one
    explicit pattern. All other finish identities agree, no inferred additions."""
    actual=collections.Counter(r.get('foil_type') or 'normal' for r in rows)
    patterns=[(v,PUBLIC_FINISH.get(v.get('finish'))) for v in public.get('variants',[])]
    if not patterns or any(t is None for _,t in patterns):return None
    expected=collections.Counter(t for _,t in patterns)
    if actual['reverse']!=1 or expected['reverse']!=0 or len(rows)!=len(patterns) or any(v!=1 for v in expected.values()):return None
    generic=next(r for r in rows if r.get('foil_type')=='reverse')
    if generic['foil_mask']!='reverse' or not generic['id'].endswith('__reverse') or generic['id']!=generic['variant_id']:return None
    missing={t for _,t in patterns if t in PATTERN and not actual[t]}
    if len(missing)!=1:return None
    target=next(iter(missing))
    variant=next(v for v,t in patterns if t==target)
    return generic,target,variant,patterns


def verify_marketplace_join(detail,match,public_market):
    generic,target,public_variant,patterns=match
    source_id=generic['id'].split('_ja-JP')[0]
    if detail.get('id')!=source_id or norm(detail.get('name'))!=norm(generic['name']) or num(detail.get('localId'))!=num(generic['collector_number_numerator']):return None,'detail_identity'
    raw=detail.get('variants_detailed') or []
    groups=collections.defaultdict(list)
    for variant in raw:groups[raw_slug(variant)].append(variant)
    if any(len(v)!=1 for v in groups.values()) or len(raw)!=len(patterns) or 'reverse' not in groups or target in groups:return None,'upstream_finish_layout'
    provider=groups['reverse'][0];provider_products=products(provider);pmarket=public_market.get('variants',{})
    independent=products(pmarket.get(public_variant['id'],{}),public=True)
    if not provider.get('variantId') or not provider_products or not independent:return None,'missing_product_identity'
    # Any shared marketplace disagreement rejects the correction.
    if set(provider_products)&set(independent) and not shares_product(provider_products,independent):return None,'marketplace_conflict'
    if shares_product(provider_products,independent):mode='same_marketplace_product'
    else:
        # Distinct marketplace namespaces: verify every other physical row
        # via a shared product and ensure the one remaining row is unique.
        paired=set()
        for variant,slug in patterns:
            if slug==target:continue
            other=products(pmarket.get(variant['id'],{}),public=True)
            candidates=[(key,products(rows[0])) for key,rows in groups.items() if key!='reverse' and shares_product(products(rows[0]),other)]
            if len(candidates)!=1 or candidates[0][0] in paired:return None,'complement_unproven'
            key,live=candidates[0];paired.add(key)
            if any(set(value)&set(live.get(m,[])) for m,value in provider_products.items()):return None,'provider_product_not_unique'
            if any(set(value)&set(other.get(m,[])) for m,value in independent.items()):return None,'public_product_not_unique'
        if len(paired)!=len(groups)-1:return None,'complement_unproven'
        mode='unique_complement_with_other_products_matched'
    return dict(providerCardID=source_id,fromType='reverse',toType=target,mask='reverse',providerVariantID=provider['variantId'],providerProducts=provider_products,publicVariantID=public_variant['id'],publicProducts=independent,evidence=mode,providerIdentitySHA256=digest({'id':detail['id'],'variants':[{'slug':raw_slug(v),'variantId':v.get('variantId'),'products':products(v)} for v in raw]})),None


def generate(codes,archive,cache):
    index=layout.read(archive/'index.json');catalog={x['code']:x for x in index['paper']['sets'] if x['language']=='ja-JP'}
    corpus=fetch(BASE+'sets/japanese.json',cache)['sets'];reports=[];outputs={}
    for code in codes:
        row=catalog[code]; candidates=[r for r in corpus if same_set(row,r)]
        if len(candidates)!=1:raise ValueError(f'No exact public set match: {code}')
        sid=candidates[0]['id'];slug=sid.split('/')[1];public=fetch(BASE+'sets/japanese/'+quote(slug,safe='')+'.json',cache)
        marketplace=fetch(BASE+'marketplaces/japanese/'+quote(slug,safe='')+'.json',cache)
        if public['id']!=sid or marketplace['set']!=sid:raise ValueError('Public identity mismatch')
        public_cards=collections.defaultdict(list)
        for card in public['cards']:public_cards[num(card['number']['short'])].append(card)
        shard=layout.verified(archive,row['file']);families=collections.defaultdict(list)
        for card in shard['cards']:families[card['id'].split('_ja-JP')[0]].append(card)
        work=[];skips=collections.Counter()
        for sourceID,cards in sorted(families.items()):
            if not any(r['foil_type']=='reverse' for r in cards):continue
            possible=public_cards[num(cards[0]['collector_number_numerator'])]
            if len(possible)!=1 or not all(match_metadata(r,possible[0]) for r in cards):skips['metadata_identity_unproven']+=1;continue
            pub=possible[0];match=match_layout(cards,pub)
            if match is None:skips['layout_not_one_to_one']+=1;continue
            work.append((sourceID,pub,match))
        def process(item):
            sourceID,pub,match=item
            try:
                detail=fetch(TCGDEX+quote(sourceID,safe=''),cache)
                correction,reason=verify_marketplace_join(detail,match,marketplace['cards'].get(pub['id'],{}))
                if correction:correction['publicCardID']=pub['id']
                return match[0]['id'],correction,reason
            except (ValueError,HTTPError,OSError) as exc:return match[0]['id'],None,'source_unavailable:'+type(exc).__name__
        with ThreadPoolExecutor(4) as pool:out=list(pool.map(process,work))
        corrections={key:entry for key,entry,_ in out if entry};skips.update(reason for _,entry,reason in out if entry is None)
        counts=collections.Counter(v['evidence'] for v in corrections.values());print(code,len(corrections),dict(counts),'skips',dict(skips),flush=True)
        outputs[code]={'schemaVersion':1,'language':'ja-JP','setCode':code,'source':{'publicRevision':REVISION,'publicSet':sid,'publicSetSHA256':digest(public),'marketplacesSHA256':digest(marketplace)},'entries':corrections}
        reports.append({'set':code,'accepted':len(corrections),'evidence':dict(counts),'skipped':dict(skips),'skippedPrintings':{key:reason for key,entry,reason in out if not entry}})
    return outputs,reports


def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--sets',nargs='+',required=True);p.add_argument('--apply',action='store_true');p.add_argument('--cache',type=Path,default=ROOT/'build/Recovery/japanese-finish-corrections/cache');args=p.parse_args();args.cache.mkdir(parents=True,exist_ok=True)
    data,report=generate(args.sets,layout.CATALOG,args.cache);layout.write(args.cache.parent/'report.json',layout.encode_index(report))
    if args.apply:
        for code,value in data.items():
            if not value['entries']:raise ValueError(f'No verified corrections for {code}; refuse overwrite')
            layout.write(layout.CATALOG/'printing-corrections'/layout.paper_path('ja-JP',code),layout.encode(value))
        layout.refresh_index()

if __name__=='__main__':main()
