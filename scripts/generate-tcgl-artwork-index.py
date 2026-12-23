#!/usr/bin/env python3
"""Build a reference-only index from audited local tables and official CDN manifests.

No card text, images or proprietary bundles are copied into the archive.
Exact print + archetype + language + finish are required; ambiguity is omitted.
"""
import argparse
from collections import defaultdict, Counter
import re
import runpy
from pathlib import Path
import catalog_layout as layout

identity = runpy.run_path(str(Path(__file__).with_name('generate-malie-reprint-index.py')))
aliases = identity['SET_ALIASES']
number = identity['number']
name = identity['canonical_name']

def code_key(code):
    return re.sub(r'(?<=[a-z-])0+(?=[0-9])', '', code.lower().replace('.', '-'))

def compact_name(value):
    """Punctuation differences are not different localized card names."""
    return ''.join(ch for ch in name(value) if ch.isalnum())

def rule_name(value):
    # Old cards use Poké-Power/Body, the game prefixes the same move.
    return compact_name(re.sub(r'^\[[^]]+\]\s*', '', value or ''))

def match_renumbered_roster(cards, source_rows):
    """Fail closed unless every numbered card has exactly one source slot.

    Some publishers number a classic subset in a different order. Match
    localized identity, HP/type and every available attack/ability name;
    older source tables may contain extra abilities. A blank upper LEGEND
    half cannot match its lower half with attacks. Require a complete
    bijection rather than choosing an arbitrary match or applying offsets.
    """
    if not cards or len(cards) != len(source_rows):
        return {}
    result = {}
    used = set()
    for card in cards:
        details = card['pokemon_details_json'] or {}
        hp = details.get('hp') or 0
        expected = {rule_name(value['_0']['name'])
                    for block in (card['rules_json'] or [])
                    for kind,value in block.items() if kind in ('attack','ability')}
        expected.discard('')
        candidates = []
        for source,num,suffix,row in source_rows:
            if suffix != 'std' or row['Foil Effect'] != 'ClassicFoil' or row['Foil Mask'] != 'Etched':
                continue
            if compact_name(row['IT Card Name'] or row['LocalizedCardName']) != compact_name(card['name']):
                continue
            if (row['HP'] or 0) != hp or (card['card_type'] == 'trainer') != (not row['EN Type']):
                continue
            observed = {rule_name(row.get('IT Attack Name'+slot)) for slot in ('',' 2',' 3',' 4')}
            observed.discard('')
            if (expected and not expected.issubset(observed)) or (not expected and observed):
                continue
            if not row.get('archetypeID'): continue
            candidates.append((source,num,suffix,row))
        if len(candidates)!=1: return {}
        source,num,suffix,row = candidates[0]
        if (source,num) in used: return {}
        used.add((source,num))
        result[card['id']] = (source,num,suffix,row)
    return result if len(used)==len(source_rows) else {}

def material_for(card, rows, motif_plan=None):
    finish = card['foil_type']
    def matches(suffix, mask, effect=None, rarity=None):
        return [(s,r) for s,r in rows if s == suffix and r['Foil Mask'] in mask
                and (effect is None or r['Foil Effect'] == effect)
                and (rarity is None or any(re.fullmatch(rarity+r'(?:Common|Uncommon|Rare)',token) for token in r['longFormID'].split('_')))]
    if finish is None:
        candidates = matches('std', {'None'}, 'NonFoil')
    elif finish == 'holo':
        candidates = matches('std', {'Holo','Etched'})
        candidates = [(s,r) for s,r in candidates if r['Foil Effect'] not in {'NonFoil','Stamped','Cosmos'}]
    elif card.get('set_code') == '30th-c' and finish == 'holo+stamp-30th-anniversary':
        candidates = matches('std', {'Etched'}, 'ClassicFoil')
    elif card.get('set_code') == '30th' and finish in ('normal+stamp-30th-anniversary','holo+stamp-30th-anniversary'):
        # The stamp is part of the 30C standard front, not a parallel.
        # The digital game adds foil to regular physical nonfoils: keep the
        # physical catalog finish authoritative and never attach that mask.
        candidates = matches('std', {'None','Holo','Etched'})
        if finish.startswith('holo'):
            candidates = [(s,r) for s,r in candidates if r['Foil Mask'] in ('Holo','Etched')]
    elif card.get('set_code') == 'mep' and finish == 'holo+stamp-set-logo' and '__' not in card['id']:
        # Standard prerelease promo (not staff). Verified set-logo front
        # belongs to the standard source promo, not a separate variant.
        candidates = matches('std', {'Holo'})
        candidates = [(s,r) for s,r in candidates if 'RareHolo' in r['longFormID'].split('_')]
    elif finish == 'holo+foil-cosmos':
        candidates = matches('std', {'Holo'}, 'Cosmos')
    elif finish == 'reverse':
        # The second parallel can also be labelled Reverse by the game.
        # Do not silently use the first when distinct named finishes exist.
        if any(s == 'ph2' for s,_ in rows): return None
        candidates = matches('ph', {'Reverse'})
    elif motif_plan and finish in motif_plan:
        # A mask audit identifies the actual motif, not the ordinal suffix.
        material = motif_plan[finish]
        if material not in ('MaterialManifest_ph', 'MaterialManifest_ph2'): return None
        candidates = matches(material.rsplit('_',1)[1], {'Reverse'}, 'FlatSilver')
    elif finish == 'reverse+foil-pokeball':
        candidates = matches('sph', {'Etched','ReverseLaminatePokeBall'}, rarity='PokeBall')
    elif finish == 'reverse+foil-masterball':
        candidates = matches('mph', {'Etched','ReverseLaminateMasterBall'}, rarity='MasterBall')
    else:
        return None
    if len(candidates) != 1: return None
    suffix, row = candidates[0]
    plan=dict(material='MaterialManifest' + ('' if suffix == 'std' else '_'+suffix),
                effect=row['Foil Effect'], foil=row['Foil Mask'] != 'None' and finish != 'normal+stamp-30th-anniversary',
                etch=row['Foil Mask'] == 'Etched' and finish != 'normal+stamp-30th-anniversary', finish=finish)
    composites={'ReverseLaminatePokeBall':'TEX_SVPokeBall','ReverseLaminateMasterBall':'TEX_SVMasterBall'}
    if row['Foil Mask'] in composites: plan['compositeTexture']=composites[row['Foil Mask']]
    return plan

def generate(local, cdn, root, crosswalk, motifs=None, shared_composite=None):
    motifs = motifs or {}
    rows = defaultdict(list)
    for record in local['rows']:
        if record['language'] not in ('it','en'): continue
        row = record['data']
        match = re.fullmatch(r'([a-z0-9-]+)_([A-Za-z0-9]+)(?:_(std|ph|ph2|sph|mph))?',row['cardID'])
        if not match: continue
        code, num, suffix = match.groups()
        if number(num) != number(row['EN Card #']): continue
        rows[(record['language'],code_key(aliases.get(code, code)),number(num))].append((code,suffix or 'std',row))
    assets = defaultdict(list)
    for asset, refs in cdn['references'].items():
        match = re.fullmatch(r'([a-z0-9-]+)_it_([a-z0-9]+)',asset)
        if match and len(refs)==1:
            code,num = match.groups()
            assets[(code,number(num))].append(refs[0])
    result = {}
    stats = Counter()
    for path in sorted((root/'paper/international/it-IT/sets').glob('*.json')):
        shard = layout.read(path); code=shard['setCode']
        if not code.startswith(('sv','me','30th')): continue
        entries={}
        # Same official classic subset, but the game assigns different slot
        # numbers from TCGdex. The entire roster is matched independently.
        classic = match_renumbered_roster(shard['cards'], [
            (source,num,suffix,row) for (lang,_,num), candidates in rows.items() if lang=='it'
            for source,suffix,row in candidates if source=='me5-5c'
        ]) if code=='30th-c' else {}
        for card in shard['cards']:
            base=card['id'].split('_it-IT')[0]
            key=(code_key(code),number(card['collector_number_numerator']))
            if code=='30th-c':
                match=classic.get(card['id'])
                if not match: stats['renumbered identity not proven']+=1; continue
                source,source_number,suffix,row=match
                archetype=row['archetypeID']
                candidates=[(source,suffix,row)]
                refs=assets[(source,source_number)]
            else:
                proof=crosswalk.get(base)
                archetype=card['archetype_id'] or (proof[1] if proof and proof[0]==card['deck_limit_id'] else None)
                if not archetype: stats['missing archetype']+=1; continue
                italian=rows[('it',*key)]
                candidates=[(source,s,r) for source,s,r in italian if r['archetypeID']==archetype
                            and name(r['IT Card Name'] or r['LocalizedCardName'])==name(card['name'])]
                # Local installation may only contain an English card table.
                # An independently matched Malie crosswalk proves the exact
                # identity; Italian artwork must still be in the Italian CDN manifest.
                if not italian and proof == [card['deck_limit_id'],archetype]:
                    candidates=[(source,s,r) for source,s,r in rows[('en',*key)] if r['archetypeID']==archetype]
                # An incomplete local-language table may omit explicitly named
                # laminate parallels. Only corroborate the missing suffix when
                # the independent crosswalk proves the exact printing/archetype.
                if card['foil_type'] in ('reverse+foil-pokeball','reverse+foil-masterball') and proof == [card['deck_limit_id'],archetype]:
                    suffix = 'sph' if card['foil_type'].endswith('pokeball') else 'mph'
                    source_names = {s for s,_,_ in candidates}
                    if not any(s == suffix for _,s,_ in candidates):
                        candidates += [(source,s,r) for source,s,r in rows[('en',*key)]
                                       if s == suffix and r['archetypeID'] == archetype
                                       and r['Foil Mask'] in ('ReverseLaminatePokeBall','ReverseLaminateMasterBall')
                                       and (not source_names or source in source_names)]
                sources={s for s,_,_ in candidates}
                if len(sources)!=1: stats['identity not unique']+=1; continue
                source=next(iter(sources)); refs=assets[(source,key[1])]
            if len(refs)!=1: stats['asset not unique']+=1; continue
            ref=refs[0]
            evidence=motifs.get(ref['asset'],{})
            motif_plan=evidence.get('finishes') if evidence.get('hash128')==ref['hash128'] else None
            plan=material_for(card,[(s,r) for _,s,r in candidates],motif_plan)
            if plan is None or ('compositeTexture' in plan and not shared_composite):
                stats['finish not proven']+=1; continue
            entry=entries.setdefault(base,dict(asset=ref['asset'],url=ref['url'],hash128=ref['hash128'],
                                               deckLimitID=card['deck_limit_id'],archetypeID=archetype,variants={}))
            entry['variants'][card['id']]=plan
            stats['mapped']+=1
        if entries:
            shard=dict(schemaVersion=1,language='it-IT',setCode=code,gameVersion=cdn['gameVersion'],entries=entries)
            if any('compositeTexture' in v for e in entries.values() for v in e['variants'].values()):
                shard['sharedComposite']=shared_composite
            result[code]=shard
    return result,stats

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--local-catalog',type=Path,required=True)
    parser.add_argument('--cdn-audit',type=Path,required=True)
    parser.add_argument('--parallel-audit',type=Path,required=True,help='Hash-qualified whiteplate motif audit')
    parser.add_argument('--write',action='store_true')
    args=parser.parse_args()
    result,stats=generate(layout.read(args.local_catalog),layout.read(args.cdn_audit),layout.CATALOG,
                         layout.read(layout.DATA/'Resources/malie-reprints-v1.json'),layout.read(args.parallel_audit)['entries'],layout.read(args.parallel_audit).get('sharedComposite'))
    print(dict(stats), 'sets',len(result),'printings',sum(len(r['entries']) for r in result.values()))
    if args.write:
        if not result: raise ValueError('Refusing to overwrite with empty index')
        directory=layout.CATALOG/'live-artwork/international/it-IT/sets'
        for code,shard in result.items():
            layout.write(directory/(layout.token(code)+'.json'),layout.encode(shard))
        for path in directory.glob('*.json'):
            if path.stem not in result: path.unlink()
        layout.refresh_index()

if __name__=='__main__': main()
