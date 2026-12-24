#!/usr/bin/env python3
"""Read-only, offline comparison of a user-supplied Dex catalog cache and PTL.

Only content/cards/*.json is read. No backups, private history, credentials,
network requests, catalogue writes, or importing of third-party data. The
output is a local audit with evidence tiers, not a merge plan. Domain legality
and gameplay equivalence remain the responsibility of our own application.
"""
import argparse
import collections
from dataclasses import dataclass
import hashlib
import json
from pathlib import Path
import re
import unicodedata

import catalog_layout as layout

ROOT=Path(__file__).resolve().parents[1]
DEFAULT_CROSSWALK=ROOT/'PokeTrainerLabDomain/Sources/PokeTrainerLabDomain/Resources/dex-import-crosswalk-v1.json'
TYPE_MAP={'Pokémon':'pokemon','Trainer':'trainer','Energy':'energy'}


def normalized(text):
    return ''.join(c for c in unicodedata.normalize('NFKC',text or '').casefold() if c.isalnum())


def number(value):
    value=str(value).strip().casefold()
    return str(int(value)) if value.isascii() and value.isdigit() else value


def region(code):
    return 'japanese' if code.startswith('jpn_') else 'chinese' if code.startswith('scn_') else 'international'


def canonical_id(row):
    # The stored source prefix is independent of finish/stamp-specific suffixes.
    source,separator,_=row['id'].partition('_'+row['language'])
    if not separator: raise ValueError(f"Unknown source identity: {row['id']}")
    return source


def artist(row): return normalized(row.get('illustrator'))
def species(row): return set((row.get('pokemon_details_json') or {}).get('dexIDs',[]))


@dataclass(frozen=True)
class Printing:
    language: str
    code: str
    source_id: str
    number: str
    rows: tuple

    @property
    def archetypes(self):
        return {r['archetype_id'] for r in self.rows if r.get('archetype_id')}

    @property
    def target(self): return f'{self.language}|{self.source_id}'


class PaperIndex:
    def __init__(self,archive):
        self.sets={};self.printings={};self.numbers=collections.defaultdict(list)
        idx=layout.read(archive/'index.json');self.revision=idx['revision']
        effective={}
        for entry in idx.get('printingCorrections',[]):
            correction=layout.verified(archive,entry['file']);effective.update(correction['entries'])
        for entry in idx['paper']['sets']:
            shard=layout.verified(archive,entry['file']);lang,code=entry['language'],entry['code']
            if shard['language']!=lang or shard['setCode']!=code:raise ValueError('paper identity mismatch')
            groups=collections.defaultdict(list)
            for row in shard['cards']:
                correction=effective.get(row['id'])
                if correction and row['foil_type']==correction['fromType'] and row['foil_mask']==correction['mask']:
                    row={**row,'foil_type':correction['toType']}
                groups[canonical_id(row)].append(row)
            self.sets[lang,code]={'name':entry['name'],'count':len(shard['cards']),'coverage':entry['coverage'],'numbers':set()}
            if shard['set'] is None:continue # quarantined, never treated as installed catalogue
            for sid,rows in sorted(groups.items()):
                nums={number(r['collector_number_numerator']) for r in rows}
                if len(nums)!=1:raise ValueError(f'provider printing has multiple collector numbers: {sid}')
                n=next(iter(nums));obj=Printing(lang,code,sid,n,tuple(rows))
                if (lang,sid) in self.printings:raise ValueError(f'duplicate source printing {sid}')
                self.printings[lang,sid]=obj;self.numbers[lang,code,n].append(obj);self.sets[lang,code]['numbers'].add(n)
        self.codes=sorted((code for lang,code in self.sets if lang=='it-IT'),key=lambda x:(-len(x),x))

    def resolve_crosswalk(self,target):
        if hit:=self.printings.get(('it-IT',target)):return hit,'exact_source_id'
        # Only lossless numeric padding alias in the same known provider set.
        for code in self.codes:
            if target.startswith(code+'-'):
                if self.sets['it-IT',code]['coverage']=='orphanSetMetadata':return None,'target_set_quarantined'
                value=target[len(code)+1:]
                if not value.isascii() or not value.isdigit():return None,'target_absent'
                found=self.numbers.get(('it-IT',code,number(value)),[])
                if len(found)==1:return found[0],'unique_numeric_padding'
                return None,'ambiguous_number' if found else 'target_absent'
        return None,'target_set_absent'


def identity_evidence(dex,printing):
    """Independent metadata anchors, without equating name or number alone."""
    expected_type=TYPE_MAP.get(dex.get('supertype')); da=normalized(dex.get('artist')); ds=set(dex.get('nationalPokedexNumbers',[]))
    compared=[]
    for row in printing.rows:
        agrees=[];conflicts=[]
        if expected_type and row.get('card_type') and row['card_type']!=expected_type:conflicts.append('card_type')
        for label,left,right in [('artist',da,artist(row)),('species',ds,species(row))]:
            if left and right:(agrees if left==right else conflicts).append(label)
        compared.append((agrees,conflicts))
    # If two distinct metadata variants share a provider ID, don't cherry-pick
    # the agreeable one. Conflicting present evidence remains review-only.
    conflicts=sorted({x for _,bad in compared for x in bad})
    agrees=sorted({x for good,_ in compared for x in good})
    return {'anchors':agrees,'conflicts':conflicts,'status':'conflict' if conflicts else 'corroborated' if agrees else 'no_anchor'}


def finish_set(printing):
    return {r.get('foil_type') or 'normal' for r in printing.rows}

# Explicit semantic projection only for clearly matching finish tags. A normal
# flag in Dex is a plain/standard variant; nil foil in PTL is unspecified/plain.
# Broad edition flags are not added as fictitious combinations.
FINISH_MAP={'normal':'normal','holo':'holo','reverseHolo':'reverse',
            'pokeBallHolo':'reverse+foil-pokeball','masterBallHolo':'reverse+foil-masterball',
            'friendBallHolo':'reverse+foil-friendball','duskBallHolo':'reverse+foil-duskball',
            'quickBallHolo':'reverse+foil-quickball','loveBallHolo':'reverse+foil-loveball',
            'cosmosHolo':'holo+foil-cosmos','crackedIceHolo':'holo+foil-cracked-ice'}


def finish_differences(dex,printing):
    expected=set(dex.get('variants',[]));actual=finish_set(printing)
    observed={k for k,v in FINISH_MAP.items() if v in actual}
    mapped=expected & FINISH_MAP.keys()
    return {'missing_candidates':sorted(mapped-observed),'extra_candidates':sorted(observed-mapped),
            'unmapped_or_edition_specific':sorted(expected-FINISH_MAP.keys()),'ptl_finish_codes':sorted(actual)}


def mechanics_signature(row):
    """Strict raw same-language mechanics witness, never a new domain matcher.
    Unknown/missing fields or uncertain rules cannot prove equivalence. Flavor
    is excluded only when explicitly marked as such; any other text is retained.
    """
    kind=row['card_type']; identity=row.get('deck_limit_id');rules=row.get('rules_json') or []
    if not identity:return None
    gameplay=[r for r in rules if (r.get('textBox') or {}).get('_0',{}).get('kind')!='flavor']
    if kind=='pokemon':
        details=row.get('pokemon_details_json') or {}
        if not all(k in details and details[k] is not None for k in ('hp','stage','types','retreatCost')) or not details['types']:return None
        if not any('attack' in r or 'ability' in r for r in gameplay):return None
    elif kind=='trainer':
        details=row.get('trainer_details_json') or {}
        if details.get('subtype') in (None,'unknown'):return None
        if not gameplay or not all((r.get('textBox') or {}).get('_0',{}).get('kind')=='effect' and (r['textBox']['_0'].get('text') or '').strip() for r in gameplay):return None
    elif kind=='energy':
        details=row.get('energy_details_json') or {}
        if 'special' not in (details.get('kind') or {}) or not gameplay:return None
        if not all((r.get('textBox') or {}).get('_0',{}).get('kind')=='effect' and (r['textBox']['_0'].get('text') or '').strip() for r in gameplay):return None
    else:return None
    payload={'identity':identity,'kind':kind,'details':details,'rules':gameplay,'marks':sorted(row.get('rule_marks_json') or [],key=layout.encode)}
    return layout.encode(payload)


def mechanics_of(printing):
    sigs={mechanics_signature(r) for r in printing.rows}
    return next(iter(sigs)) if len(sigs)==1 and None not in sigs else None


def reprint_status(left,right):
    if left.language!=right.language:return 'different_language'
    a,b=left.archetypes,right.archetypes
    if len(a)>1 or len(b)>1:return 'conflicting_provider_ids_within_printing'
    if a and b:return 'malie_agrees' if a==b else 'malie_conflicts'
    sa,sb=mechanics_of(left),mechanics_of(right)
    if sa is not None and sb is not None:return 'exact_raw_mechanics_agree' if sa==sb else 'raw_mechanics_differ_review'
    return 'insufficient_mechanics_review'


def load_dex(cards_dir):
    if not cards_dir.is_dir() or cards_dir.name!='cards' or cards_dir.parent.name!='content':raise ValueError('Supply the local Dex content/cards directory, not the backup folder')
    files=sorted(cards_dir.glob('*.json'))
    if not files:raise ValueError('No Dex catalogue files found')
    sets={};byid={};digest=hashlib.sha256();counts=collections.defaultdict(collections.Counter)
    for file in files:
        if file.is_symlink():raise ValueError('Unexpected symbolic link in Dex input')
        raw=file.read_bytes();digest.update(file.name.encode()+b'\0'+hashlib.sha256(raw).digest())
        rows=json.loads(raw);code=file.stem;scope=region(code)
        if not isinstance(rows,list):raise ValueError(f'Expected card list: {file.name}')
        counts[scope]['sets']+=1;counts[scope]['cards']+=len(rows)
        for row in rows:
            did=row['id']
            if not did.startswith(code+'-') or did in byid or not isinstance(row.get('variants'),list):raise ValueError(f'Invalid/duplicate Dex record {did}')
            byid[did]=row;counts[scope]['variant_associations']+=len(row['variants'])
            counts[scope]['reprint_references']+=len(row.get('reprints',[]));counts[scope]['release_detail_cards']+=bool(row.get('releaseDetails'))
        sets[code]=rows
    return sets,byid,dict(counts),digest.hexdigest()


def run(cards_dir,archive,crosswalk_file):
    paper=PaperIndex(archive);sets,byid,counts,source_sha=load_dex(cards_dir)
    crosswalk=layout.read(crosswalk_file);cross=crosswalk['entries'];regional=collections.Counter();mapping={};set_reports=[];identity_rows=[];variant_rows=[];reprint_rows=[];variant_totals=collections.defaultdict(collections.Counter);variant_breakdown=collections.defaultdict(lambda: collections.defaultdict(collections.Counter))
    def use(dex,printing,tier):
        evidence=identity_evidence(dex,printing);record=dict(dex_id=dex['id'],ptl=printing.target,tier=tier,**evidence)
        regional[f'{tier}:{evidence["status"]}']+=1
        if evidence['status']!='corroborated':identity_rows.append(record);return
        mapping[dex['id']]=printing
        result=finish_differences(dex,printing);scope=region(dex['id'])
        for category in ('missing_candidates','extra_candidates','unmapped_or_edition_specific'):
            variant_totals[scope][category]+=len(result[category]);variant_breakdown[scope][category].update(result[category])
        if any(result[key] for key in ('missing_candidates','extra_candidates','unmapped_or_edition_specific')):
            variant_rows.append(dict(dex_id=dex['id'],ptl=printing.target,ptl_set=printing.code,tier=tier,region=scope,**result))
    for code,rows in sets.items():
        if region(code)!='international':continue
        for row in rows:
            target=cross.get(row['id'])
            if not target:
                regional['international:no_crosswalk']+=1;identity_rows.append(dict(dex_id=row['id'],tier='no_crosswalk'));continue
            hit,how=paper.resolve_crosswalk(target)
            if hit is None:
                regional[f'international:{how}']+=1;identity_rows.append(dict(dex_id=row['id'],target=target,tier=how));continue
            use(row,hit,'international_crosswalk_'+how)
    # Exact Japanese code is only a locator. Require set-wide independent
    # alignment (>=5 comparable, >=95% agree) and per-card corroboration.
    jp_by_code=collections.defaultdict(list)
    for code in sets:
        if region(code)=='japanese':jp_by_code[code[4:].casefold()].append(code)
    for (lang,code),ours in sorted(paper.sets.items()):
        if lang!='ja-JP':continue
        codes=jp_by_code.get(code.casefold(),[])
        if len(codes)!=1:
            set_reports.append(dict(code=code,kind='unmatched_or_ambiguous_code',ptl_numbers=len(ours['numbers'])));continue
        dcode=codes[0];rows=sets[dcode];alignment=[];missing=[];uncertain=[]
        for row in rows:
            n=number(row['number']);hits=paper.numbers.get((lang,code,n),[])
            if not hits:missing.append(row['id']);continue
            if len(hits)!=1:uncertain.append(row['id']);continue
            e=identity_evidence(row,hits[0]);alignment.append((row,hits[0],e))
        comparable=sum(e['status']!='no_anchor' for _,_,e in alignment);agreed=sum(e['status']=='corroborated' for _,_,e in alignment)
        kind='empty_checklist_candidate' if not ours['numbers'] else 'aligned_candidate' if comparable>=5 and agreed*100>=comparable*95 else 'weak_alignment'
        report=dict(code=code,dex_code=dcode,kind=kind,dex_cards=len(rows),ptl_numbers=len(ours['numbers']),anchors=comparable,agreements=agreed,missing_number_candidates=missing,ambiguous_numbers=uncertain)
        set_reports.append(report)
        if kind=='aligned_candidate':
            for row,hit,_ in alignment:use(row,hit,'japanese_aligned_candidate')
    # Compare symmetric or one-way edges once, including missing targets in summary.
    edges=set();directed=set();unknown=0;self_edges=0
    for did,row in byid.items():
        for ref in row.get('reprints',[]):
            if did==ref:self_edges+=1;continue
            if ref not in byid:unknown+=1;continue
            directed.add((did,ref));edges.add(tuple(sorted((did,ref))))
    edge_counts=collections.Counter()
    for first,second in sorted(edges):
        a,b=mapping.get(first),mapping.get(second)
        if a is None or b is None:edge_counts['unmapped_endpoint']+=1;continue
        if a.target==b.target:edge_counts['same_provider_printing']+=1;continue
        # All comparisons are same-language; Dex Japanese/Chinese reprints
        # cannot establish gameplay equivalence in an International deck.
        if a.language!=b.language:edge_counts['different_language']+=1;continue
        outcome=reprint_status(a,b);edge_counts[outcome]+=1
        if outcome!='malie_agrees':reprint_rows.append(dict(dex_ids=[first,second],ptl=[a.target,b.target],status=outcome))
    report={'schema_version':1,'catalog_revision':paper.revision,'dex_input_sha256':source_sha,'crosswalk_sha256':hashlib.sha256(crosswalk_file.read_bytes()).hexdigest(),'input':counts,
            'identity_summary':dict(regional),'japanese_sets':set_reports,'variant_summary':{k:dict(v) for k,v in variant_totals.items()},
            'variant_breakdown':{scope:{category:dict(tally) for category,tally in categories.items()} for scope,categories in variant_breakdown.items()},'reprint_summary':dict(edge_counts), 'reprints_graph':{'directed_edges':len(directed),'undirected_edges':len(edges),'unknown_targets':unknown,'self_references':self_edges,'asymmetric_edges':sum((a,b) not in directed or (b,a) not in directed for a,b in edges)},
            'identity_review':identity_rows,'variant_review':variant_rows,'reprint_review':reprint_rows}
    return report


def markdown(report):
    j=report['japanese_sets'];counts=collections.Counter(x['kind'] for x in j)
    lines=['# Dex vs Poké TrainerLab — audit locale','',f"Catalog revision: `{report['catalog_revision']}`",'', '## Input (solo catalogo, nessun backup)','', '| Region | Sets | Cards | Variant associations |','|---|---:|---:|---:|']
    for k,v in sorted(report['input'].items()):lines.append(f"| {k} | {v['sets']} | {v['cards']} | {v['variant_associations']} |")
    lines+=['','## Identità', '', 'I join internazionali richiedono il crosswalk indipendente esistente. Per un risultato corroborato occorre almeno un riscontro artista/specie e nessuna contraddizione. I join JP sono solo candidati, anche dopo allineamento.', '', '| Outcome | Cards |','|---|---:|']
    for key,n in sorted(report['identity_summary'].items()):lines.append(f'| {key} | {n} |')
    lines+=['','## Checklist giapponesi','', '| Category | Sets |','|---|---:|']
    for k,v in sorted(counts.items()):lines.append(f'| {k} | {v} |')
    for kind in ['empty_checklist_candidate','aligned_candidate']:
        eligible=[x for x in j if x['kind']==kind];lines.append(f"- {kind}: {sum(len(x['missing_number_candidates']) for x in eligible)} collector-number candidates, **not confirmed missing cards**.")
    lines+=['','### Largest empty-checklist candidates','','| PTL set | Dex set | Rows |','|---|---|---:|']
    for x in sorted((x for x in j if x['kind']=='empty_checklist_candidate'),key=lambda x:(-x['dex_cards'],x['code']))[:15]:lines.append(f"| {x['code']} | {x['dex_code']} | {x['dex_cards']} |")
    lines+=['','## Ristampe','','Le differenze testuali non implicano carte diverse: lingua, normalizzazione e dati incompleti possono produrre falsi negativi. I candidati non modificano l’archetypeID.', '', '| Status | Undirected relationships |','|---|---:|']
    for k,v in sorted(report['reprint_summary'].items()):lines.append(f'| {k} | {v} |')
    lines+=['','## Varianti','','Solo le finiture non ambigue sono confrontate. Edizioni, stamp, dimensioni e varianti legate a prodotti/regioni restano da verificare; i conteggi sono associazioni, non carte o errori certi.','', '| Region | Missing finish candidates | Extra finish candidates | Unmapped/edition-specific |','|---|---:|---:|---:|']
    for k,v in sorted(report['variant_summary'].items()):lines.append(f"| {k} | {v.get('missing_candidates',0)} | {v.get('extra_candidates',0)} | {v.get('unmapped_or_edition_specific',0)} |")
    lines+=['','### Finish candidates, by region']
    for scope,categories in sorted(report['variant_breakdown'].items()):
        lines.append('')
        lines.append(f'**{scope}**: '+', '.join(f'{name} ({count})' for name,count in sorted(categories['missing_candidates'].items(),key=lambda x:(-x[1],x[0]))))
    lines+=['','### Priorità per set (motivi distintivi, non holo/reverse generico)','', '| Region | PTL set | Specific foil candidates |','|---|---|---:|']
    specific=collections.Counter((row['region'],row['ptl_set']) for row in report['variant_review'] for finish in row['missing_candidates'] if finish not in {'normal','holo','reverseHolo'})
    for (scope,code),n in sorted(specific.items(),key=lambda x:(-x[1],x[0]))[:15]:lines.append(f'| {scope} | {code} | {n} |')
    lines+=['','## Prossimi passi','', '1. Verificare le checklist dei set vuoti sulle fonti originali, senza creare record di gameplay incompleti.', '2. Confrontare i candidati alle ristampe con il testo delle carte e gli ID Malie.', '3. Verificare le finiture per stampa fisica e lingua tramite il publisher o fonti indipendenti autorizzate.', '', 'Il JSON contiene candidati e motivazione del riscontro. Resta locale: non è una fonte di ingestion, una garanzia di completezza o una proposta di aggiornamento automatico.']
    return '\n'.join(lines)+'\n'


def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--dex-cards',type=Path,required=True,help='Dex content/cards directory only');p.add_argument('--catalog',type=Path,default=layout.CATALOG);p.add_argument('--crosswalk',type=Path,default=DEFAULT_CROSSWALK);p.add_argument('--output-dir',type=Path,default=ROOT/'build/DexAudit');args=p.parse_args()
    # Never emit source-derived reports to a tracked source path by default or accident.
    out=args.output_dir.resolve()
    if not out.is_relative_to((ROOT/'build').resolve()):raise ValueError('Audit output must remain in ignored build/')
    report=run(args.dex_cards.resolve(),args.catalog,args.crosswalk);out.mkdir(parents=True,exist_ok=True)
    layout.write(out/'audit.json',layout.encode_index(report));layout.write(out/'report.md',markdown(report).encode())
    print(markdown(report))

if __name__=='__main__':main()
