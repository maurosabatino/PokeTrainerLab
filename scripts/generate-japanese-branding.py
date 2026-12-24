#!/usr/bin/env python3
"""Generate verified JP set wordmarks and publisher packaging references.

Only exact identity joins: CardCorpus Japanese title plus full release date or exact set code; publisher Japanese title plus exact release date.
No fuzzy matching, no generated images, no series-logo substitution. Network
responses are cached under ignored build/; only URLs and provenance are saved.
"""
import argparse
import catalog_layout
import collections
from concurrent.futures import ThreadPoolExecutor
import datetime as dt
import hashlib
import html
import json
from pathlib import Path
import re
import subprocess
import time
import threading
import tempfile
import unicodedata
from urllib.parse import urlparse, urljoin, urlencode
from urllib.request import urlopen

ROOT = Path(__file__).resolve().parents[1]
DATA = ROOT / 'PokeTrainerLabData/Sources/PokeTrainerLabData'
CARD_CORPUS = 'https://raw.githubusercontent.com/cardcorpus/pokemon-card-dataset/eddbb9e207f9717c7b6872d94d7fe607ad30e273/v1/sets/japanese.json'
PUBLISHER = 'https://www.pokemon-card.com/products/resultAPI.php'
# The upstream code namespaces differ for split sets. These are source
# identity aliases, not runtime card exceptions. Validate the expected label
# against Limitless's published catalogue, never assume same-code equality.
LIMITLESS_ALIASES = {
    'BW1a': ('BW1b', 'Black Collection'), 'BW1b': ('BW1w', 'White Collection'),
    'BW3a': ('BW3p', 'Psycho Drive'), 'BW3b': ('BW3h', 'Hail Blizzard'),
    'BW5a': ('BW5z', 'Dragon Blast'), 'BW5b': ('BW5n', 'Dragon Blade'),
    'BW6a': ('BW6f', 'Freeze Bolt'), 'BW6b': ('BW6c', 'Cold Flare'),
    'BW8a': ('BW8f', 'Spiral Force'), 'BW8b': ('BW8n', 'Raiden Knuckle'),
    'XY1a': ('XY1x', 'Collection X'), 'XY1b': ('XY1y', 'Collection Y'),
    'XY5a': ('XY5g', 'Gaia Volcano'), 'XY5b': ('XY5t', 'Tidal Storm'),
    'XY8a': ('XY8b', 'Blue Counterattack'), 'XY8b': ('XY8r', 'Red Light Flash'),
    'XY11a': ('XY11b', 'Heat Burst Fighter'), 'XY11b': ('XY11r', 'Cruel Traitor'),
    'M-P': ('MP', 'Mega Promotional Cards'), 'SV-P': ('SVP', 'Scarlet & Violet Promotional Cards'),
    'SM1+': ('SM1p', 'Sun and Moon plus'), 'sm2+': ('SM2p', "Let's Face New Trials"),
    'SM4+': ('SM4p', 'GX Battle Boost'), 'SM5+': ('SM5p', 'Ultra Force'),
}

def normalize(text):
    return ''.join(c for c in unicodedata.normalize('NFKC', html.unescape(text)).casefold() if c.isalnum())

def fetch(url, cache, max_bytes=8*1024*1024):
    path = cache / (hashlib.sha256(url.encode()).hexdigest() + Path(urlparse(url).path).suffix)
    if path.exists(): return path
    time.sleep(.25)
    with urlopen(url, timeout=25) as response:
        if response.status != 200 or urlparse(response.geturl()).hostname != urlparse(url).hostname:
            raise ValueError(f'Unexpected response for {url}')
        data = response.read(max_bytes + 1)
    if len(data) > max_bytes: raise ValueError('Oversized source')
    path.write_bytes(data)
    return path

denied_hosts=set()
denied_lock=threading.Lock()

def verify_image(url, cache, minimum=20):
    if urlparse(url).hostname=='img.cardcorpus.com':
        path=cache/(hashlib.sha256(url.encode()).hexdigest()+'.avif')
        if not path.exists():
            with denied_lock:
                if 'img.cardcorpus.com' in denied_hosts: raise ValueError('Native CDN access declined; no retries')
            time.sleep(.25)
            result=subprocess.run([str(cache/'fetch-branding-image'),url,str(path)],capture_output=True,text=True)
            if result.returncode:
                if result.returncode==4:
                    with denied_lock:denied_hosts.add('img.cardcorpus.com')
                raise ValueError('Native image fetch: '+result.stderr.strip())
    else:
        path = fetch(url, cache)
    # Full decode, not HEAD/status. sips is included in macOS.
    with tempfile.TemporaryDirectory(dir=cache) as directory:
        output=Path(directory)/'decoded.png'
        proc=subprocess.run(['sips','-s','format','png',str(path),'--out',str(output)],capture_output=True)
        if proc.returncode or not output.exists(): raise ValueError(f'Not a decodable image: {url}')
        b=output.read_bytes()
    if b[:8] != b'\x89PNG\r\n\x1a\n' or len(b) < 24: raise ValueError(f'Invalid image: {url}')
    width, height = (int.from_bytes(b[i:i+4], 'big') for i in (16,20))
    if min(width,height) < minimum: raise ValueError(f'Image too small: {url}')
    return {'width':width,'height':height,'sha256':hashlib.sha256(path.read_bytes()).hexdigest()}

def product_date(s):
    m = re.fullmatch(r'\s*(\d{4})年\s*(\d{1,2})月\s*(\d{1,2})日.*', s)
    return dt.date(*map(int,m.groups())).isoformat() if m else None

def publisher_names(title):
    title = unicodedata.normalize('NFKC', title)
    names = re.findall(r'「([^」]+)」', title)
    return {normalize(title), *(normalize(x) for x in names),
            normalize(re.sub(r'^第\d+弾\s*','',title))}

def select_publisher(set_row, products):
    name = normalize(set_row['name']); date = set_row.get('release_date')
    rows = [p for p in products if date and product_date(p['releaseDate']) == date and name in publisher_names(p['productTitle'])]
    return rows[0] if len(rows) == 1 else None

def select_cardcorpus(set_row, source, english_name=None):
    name=normalize(set_row['name']); date=set_row.get('release_date'); code=set_row['code'].casefold()
    rows=[row for row in source if row.get('catalog')=='japanese' and row.get('language')=='ja'
          and normalize(row['name'])==name and (
              (date and row.get('released',{}).get('date')==date)
              or (row.get('code') or '').casefold()==code)]
    if len(rows)==1:return rows[0]
    if rows or not date or not english_name:return None
    # Existing display translation is an independent title witness. Strip only
    # the generic Pokémon Card Game prefix; still require the exact full date
    # and a unique Japanese source set, never fuzzy name similarity.
    def english(title):
        return re.sub(r'^pok[eé]moncard(?:game)?', 'pokémon', normalize(title))
    alternatives=[row for row in source if row.get('catalog')=='japanese' and row.get('language')=='ja'
                  and row.get('released',{}).get('date')==date
                  and english(row.get('englishName',''))==english(english_name)]
    return alternatives[0] if len(alternatives)==1 else None

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--cache',type=Path,default=ROOT/'build/Recovery/japanese-branding/cache')
    parser.add_argument('--report',type=Path,default=ROOT/'scripts/catalog-evidence/japanese-set-branding-v1.json')
    parser.add_argument('--apply',action='store_true')
    args=parser.parse_args(); cache=args.cache; cache.mkdir(parents=True,exist_ok=True)
    subprocess.run(['swiftc',str(ROOT/'scripts/fetch-branding-image.swift'),'-o',str(cache/'fetch-branding-image')],check=True)
    index=catalog_layout.read(catalog_layout.CATALOG/'index.json')
    sets=sorted([catalog_layout.verified(catalog_layout.CATALOG,e['file'])['set'] for e in index['paper']['sets'] if e['language']=='ja-JP' and e['name'] is not None],key=lambda x:x['code'].casefold())
    corpus=json.loads(fetch(CARD_CORPUS,cache).read_text())['sets']; assert len(corpus)>100
    mapfile=ROOT/'PokeTrainerLabDomain/Sources/PokeTrainerLabDomain/Models/Sets/JapaneseSetNames.swift'
    names=dict(re.findall(r'"([^"]+)": "([^"]+)"',mapfile.read_text().split('private static let names:',1)[1]))
    limitless='https://limitlesstcg.com/cards/jp'; limit_text=fetch(limitless,cache).read_text()
    limit_rows={code:(url,html.unescape(label.strip())) for code,url,label in re.findall(r'<a href="/cards/jp/([^"/]+)"><img[^>]*src="(https://s3\.limitlesstcg\.com/sets/jp/[^"/]+\.png)"[^>]*>\s*([^<]+)<span',limit_text)}
    assert len(limit_rows)>100
    report={}; products=[]
    def page(kind,n):
        query=urlencode(dict(productType=kind,page=n,dateLowerY=1996,dateLowerM=1,dateLowerD=1,dateUpperY=dt.date.today().year,dateUpperM=12,dateUpperD=31))
        result=json.loads(fetch(PUBLISHER+'?'+query,cache).read_text()); assert result['result']==1
        return result
    with ThreadPoolExecutor(4) as pool:
        kinds=['expansion','construction','others']; first=list(pool.map(lambda k:page(k,1),kinds))
        rest=[(k,n) for k,r in zip(kinds,first) for n in range(2,r['maxPage']+1)]
        for p in first+list(pool.map(lambda kn:page(*kn),rest)): products.extend(p['products'])
    # Unique publisher identity; no product thumbnails for ambiguous names/dates.
    selections={s['code']:select_publisher(s,products) for s in sets}
    def recover(s):
        code=s['code']; refs=[]; evidence=[]; problems=[]
        def add(url,kind,source,identity):
            if url in refs:return
            try:
                proof=verify_image(url,cache,minimum=8 if kind=='symbol' else 20)
                refs.append(url); evidence.append(dict(url=url,kind=kind,source=source,identity=identity,**proof))
            except Exception as e: problems.append(f'{kind}: {type(e).__name__}: {e}')
        row=select_cardcorpus(s,corpus,names.get(code.upper()))
        if row and re.fullmatch(r'[0-9a-f]{32}',row.get('logo') or ''):
            add('https://img.cardcorpus.com/s1/240/'+row['logo']+'.avif','logo',CARD_CORPUS,
                {'id':row['id'],'title':row['name'],'code':row.get('code'),'releaseDate':row.get('released',{}).get('date')})
        p=selections[code]
        if p:
            url=urljoin(PUBLISHER,p['tumbsImg'])
            if urlparse(url).hostname=='www.pokemon-card.com' and urlparse(url).path.startswith(('/products/','/assets/images/products/')):
                add(url,'publisherPackaging',PUBLISHER,{'title':p['productTitle'],'releaseDate':p['releaseDate']})
        if code in LIMITLESS_ALIASES:
            alias,label=LIMITLESS_ALIASES[code]
            value=limit_rows.get(alias)
            if value and normalize(value[1])==normalize(label): add(value[0],'symbol',limitless,{'code':alias,'title':label})
            else: problems.append('unverified source alias')
        elif code in limit_rows and not code.startswith('CS'):
            value=limit_rows[code]; add(value[0],'symbol',limitless,{'code':code,'title':value[1]})
        return code,dict(name=s['name'],releaseDate=s['release_date'],candidates=evidence,problems=problems),refs
    with ThreadPoolExecutor(4) as pool:
        rows=list(pool.map(recover,sets))
    report={'schemaVersion':1,'sources':[CARD_CORPUS,PUBLISHER,limitless],'sets':{code:evidence for code,evidence,_ in rows}}
    counts=collections.Counter(next((x['kind'] for x in e['candidates']),'unresolved') for _,e,_ in rows)
    print(dict(counts)); print('sets with network/decode problems:',sum(bool(e['problems']) for _,e,_ in rows))
    args.report.write_text(json.dumps(report,ensure_ascii=False,sort_keys=True,indent=2)+'\n')
    if args.apply:
        old,_,_=catalog_layout.read_artwork(); branding=old['branding']
        for code,_,refs in rows:
            key='ja-JP|'+code.lower()
            if not refs:continue
            prior=branding.get(key,[])
            # Do not keep a known foreign source-code symbol as a fallback.
            if code in LIMITLESS_ALIASES:
                prior=[u for u in prior if urlparse(u).hostname!='s3.limitlesstcg.com']
            # Preserve previously recovered non-symbol artwork ahead of the official pack.
            existing_art=[u for u in prior if urlparse(u).hostname=='img.cardcorpus.com']
            logos=[r['url'] for r in report['sets'][code]['candidates'] if r['kind']=='logo']
            branding[key]=list(dict.fromkeys(logos+existing_art+refs+prior))
        catalog_layout.replace_repair(old)

if __name__=='__main__':main()
