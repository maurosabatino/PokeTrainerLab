#!/usr/bin/env python3
"""Generate an auditable coverage summary and remediation queue from audit JSON.
No external requests, no imports, and no card/collection modifications.
"""
import argparse
import collections
import csv
import json
from pathlib import Path


def load(p):return json.loads(p.read_text(encoding='utf-8'))
def count(items,key):return collections.Counter(key(x) for x in items)
def total(rows,key):return sum(r.get(key,0) or 0 for r in rows)
def nested(rows,layer,key):return sum((r.get(layer) or {}).get(key,0) or 0 for r in rows)
def fmt(n):return f'{n:,}'.replace(',','.')
def table(headers,rows):return ['| '+' | '.join(headers)+' |','|'+'|'.join(['---']*len(headers))+'|']+['| '+' | '.join(str(x).replace('|','\\|') for x in r)+' |' for r in rows]


def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('directory',type=Path);a=p.parse_args();d=a.directory
    data=load(d/'coverage.json');manifest=load(d/'manifest-counts.json');jp=load(d/'japanese-scope.json');dex=load(d/'dex-catalog/audit.json')
    if len({x['catalog_revision'] for x in [data,jp,dex]}|{manifest['revision']})!=1:raise ValueError('catalog revisions differ')
    rows=data['paper_sets'];pocket=data['pocket']['sets'];summary=[];queue=[]
    add=summary.append
    def issue(priority,scope,evidence,denominator,source,action,accept):queue.append([priority,scope,evidence,denominator,source,action,accept])
    add('# Audit di copertura catalogo · Poké TrainerLab');add('');add(f"Rilevazione: {data['checked_at']} UTC · Catalog revision `{manifest['revision']}`.")
    add('**Perimetro:** catalogo fisico italiano/giapponese, Pocket separato. Non rappresenta l’intero TCG mondiale. Una riga di stampa/finitura, un ID base e uno slot di checklist sono misure differenti. Nessun dato personale o collezione interrogati; DEX esclusivamente catalogo di confronto. Nessuna immagine scaricata. Sorgenti e SHA nell’evidence JSON.')
    add('');add('## 1. Bundle e simulatore QA (SQLite in sola lettura)')
    add(f"Integrity `quick_check`: {manifest['qa']['quick_check']}. Manifest fisico: {fmt(manifest['paper_rows'])} righe pubbliche, {manifest['paper_set_metadata']} metadati set su {manifest['paper_shards_including_orphan']} shard. `completeGlobalCatalog={str(manifest['declared_complete_global_catalog']).lower()}`. Descrittori verificati: {manifest['verified_descriptors']}. Manifest risorse Data/Domain: {sum(x['entries'] for x in manifest['resource_manifests'])} voci, {sum(len(x['errors']) for x in manifest['resource_manifests'])} errori.")
    summary.extend(table(['Lingua','Set metadata QA','Righe QA','Sintetiche DEX escluse','Righe pubbliche QA','ID base pubblici','ID base con metadata set'],[(lang,nested(rr,'qa','metadata'),fmt(nested(rr,'qa','raw_rows')),fmt(nested(rr,'qa','synthetic_rows')),fmt(nested(rr,'qa','public_rows')),fmt(nested(rr,'qa','source_ids')),fmt(nested([r for r in rr if r['qa']['metadata']],'qa','source_ids'))) for lang in sorted({r['language'] for r in rows}) for rr in [[r for r in rows if r['language']==lang]]]))
    diverg=sum((r['bundle_vs_qa']['bundle_public_variant_ids_absent_in_qa']+r['bundle_vs_qa']['qa_public_variant_ids_absent_in_bundle']) for r in rows)
    add(f"Differenze ID di variante pubblica fra bundle e QA: {diverg}. Questo verifica parità della source snapshot, non la completezza mondiale.")
    for r in rows:
        if r['coverage_class']=='orphan_cards_without_set_metadata':
            add(f"- **{r['code']}**: {r['qa']['source_ids']} ID base / {r['qa']['public_rows']} righe pubbliche senza metadata set. Non contare come set navigabile.")
            issue('P0',r['language']+'/'+r['code'],'Orphan: dati presenti ma metadata assente',str(r['qa']['source_ids'])+' ID base','TCGdex EN + publisher','Corroborare edizione/lingua; generare metadata con provenance e validare seed; no duplicazione','0 orphan e roster visibile senza rigenerazioni manuali')
    add('');add('## 2. TCGdex — checklist attuali e dichiarati (non equivalenti)')
    summary.extend(table(['Lingua','Set nell’indice','Somma dichiarata','Metadata QA mancanti','Roster non vuoti','Slot effettivi','ID esatti presenti','Slot assenti','Alias numerici','Ambigui'],[(lang,len([r for r in rr if r.get('provider_index')]),fmt(sum((r.get('provider_index') or {}).get('total') or 0 for r in rr)),len([r for r in rr if r.get('provider_index') and not r['qa']['metadata']]),len(actual),fmt(total(actual,'provider_roster_count')),fmt(sum(r['provider_vs_qa']['exact_provider_ids'] for r in actual)),fmt(sum(len(r['provider_vs_qa']['missing_exact_slots']) for r in actual)),fmt(sum(len(r['provider_vs_qa']['alias_candidates']) for r in actual)),fmt(sum(len(r['provider_vs_qa']['ambiguous_number_candidates']) for r in actual))) for lang in sorted({r['language'] for r in rows}) for rr in [[r for r in rows if r['language']==lang]] for actual in [[r for r in rr if (r.get('provider_roster_count') or 0)>0 and r.get('provider_vs_qa')]]]))
    add('Stato degli indici: '+str({key: value.get('status') for key,value in data['source_checks'].items() if key.startswith(('paper_index_','pocket_index_'))})+'. Uno zero di conteggio con indice non verificato non è uno zero di pubblicazione.')
    add('Gli slot assenti sono ID esplicitamente restituiti dal provider e numero normalizzato assente in QA. Alias numerici e collisioni non sono inserimenti autorizzati. Roster non fornito/errore/empty non equivale a zero carte pubblicate. ID coincidenti non validano testo/rarità/finiture.')
    summary.extend(table(['Classe','IT','JP'],[(k, sum(r['language']=='it-IT' and r['coverage_class']==k for r in rows),sum(r['language']=='ja-JP' and r['coverage_class']==k for r in rows)) for k in sorted({r['coverage_class'] for r in rows})]))
    missing_rows=[r for r in rows if r.get('provider_vs_qa',{}).get('missing_exact_slots')]
    if missing_rows:
        add('**Checklist con slot espliciti assenti:**');summary.extend(table(['Lingua/set','Slot provider','Slot assenti'],[(r['language']+'/'+r['code'],r['provider_roster_count'],len(r['provider_vs_qa']['missing_exact_slots'])) for r in missing_rows]))
    probes=load(d/'missing-card-detail-probes.json') if (d/'missing-card-detail-probes.json').exists() else {'details':[],'probed':0}
    add(f"Probe dettagli carta: {probes['probed']}, esiti {dict(count(probes['details'],lambda x:x['status']))}. Un dettaglio disponibile non è ancora una carta importata o validata nel dominio.")
    for r in rows:
        rr=r['qa'];cmp=r.get('provider_vs_qa') or {};missing=len(cmp.get('missing_exact_slots',[]));expected=max(rr['official'] or 0,rr['total'] or 0)
        if missing:issue('P0' if (r.get('release_date') or '')>='2024' else 'P1',r['language']+'/'+r['code'],f'{missing} ID+numero assenti, roster pubblico effettivo',str(r['provider_roster_count'])+' slot','TCGdex card detail','Acquisire esatto provider ID, verificare gameplay/immagine/finish e rigenerare shard','0 slot assenti sulla stessa source revision')
        if rr['metadata'] and rr['source_ids']<expected and not missing:
            alternate=r.get('alternate_cardcorpus_previous',{});alt=alternate.get('status','non verificato')
            issue('P1' if rr['source_ids']==0 else 'P2',r['language']+'/'+r['code'],f"{rr['source_ids']}/{expected} ID base dichiarati; roster source {r.get('provider_detail_status')}; CC {alt}",str(expected)+' dichiarati (non roster verificato)','Publisher JP / CardCorpus / TCGdex EN','Ottenere checklist indipendente e dettaglio tipizzato; non fabbricare numeri da conteggio','Roster effettivo, nessuna collisione, provenienza per dettaglio')
        if cmp.get('alias_candidates') or cmp.get('ambiguous_number_candidates') or cmp.get('exact_ids_different_number'):
            issue('P1',r['language']+'/'+r['code'],'Identità numeriche ambigue/alias',str(r.get('provider_roster_count'))+' slot','TCGdex+publisher','Normalizzare padding reversibile; corroborare gameplay, stampa, set e lingua','Zero merge ambiguo; preservare ID ownership')
    en=data['english_only_set_candidates_not_verified_italian_release'];add(f"\n**EN-only:** {len(en)} codici nell’indice EN ma non IT. Candidati scope, non set italiani mancanti: {', '.join(r['code'] for r in en)}.")
    alt=data.get('english_alternate_checks',[]);add(f"Probe alternativo EN stesso codice: {len(alt)} set, esiti {dict(count(alt,lambda x:x['status']))}. La fonte inglese può corroborare exact printing con edizione e fallback EN dichiarato, non crea una nuova stampa IT.")
    if alt:
        same=[r for r in alt if r['italian_provider_index_present'] and (r.get('actual_roster_count') or 0)>0]
        outside=[r for r in alt if not r['italian_provider_index_present'] and (r.get('actual_roster_count') or 0)>0]
        add(f"EN alternativo su identico codice IT: {len(same)} roster non vuoti, {total(same,'actual_roster_count')} slot, {sum(r['english_roster_vs_it_qa_candidates']['exact_provider_ids'] for r in same)} ID esatti presenti in QA-IT, {sum(len(r['english_roster_vs_it_qa_candidates']['missing_exact_slots']) for r in same)} candidati EN assenti. Scope solo EN: {len(outside)} roster non vuoti, {total(outside,'actual_roster_count')} slot. Non è conferma di stampa italiana.")
        for r in same:
            if r['english_roster_vs_it_qa_candidates']['missing_exact_slots']:
                issue('P2','IT/'+r['code'],'Roster EN contiene ID+numero assenti da IT; release IT non provata',str(r['actual_roster_count'])+' EN slots','TCGdex EN + publisher','Corroborare distribuzione/lingua e dettaglio, eventuale fallback EN esplicito','Zero falsi positivi italiani')
    for r in en:issue('P2','EN/'+r['code'],'Assente indice IT, possibile distribuzione esclusiva o fallback EN',str(r['total'])+' dichiarati','TCGdex EN + publisher/Limitless','Verificare release region/lingua e separare metadata lingua vs artwork fallback','No stampa IT inventata')
    scope=d/'international-scope/international-scope.json'
    if scope.exists():
        international=load(scope)
        if international['catalog_revision']!=manifest['revision']:raise ValueError('international scope revision differs')
        add('**CardCorpus IT/EN scope:** '+str(dict(count(international['sets'],lambda r:r['language']+' '+r['status'])))+'. Match esatti conservativi: i falsi negativi per localizzazione/date parziali/codici equivalenti non sono gap confermati.')
        candidates=[r for r in international['sets'] if r['language']=='italian' and r['status']=='no_exact_local_candidate_not_proof_missing' and not r['name'].startswith('Buste premio Play! Pokémon serie ')]
        add('Altri candidati IT senza identità esatta (NON release mancanti già accertate): '+', '.join(f"{r.get('code') or r['source_id'].split('/')[-1]} ({r['declared_cards']})" for r in candidates)+'.')
        for r in candidates:
            issue('P2','IT/'+(r.get('code') or r['source_id']),r['name']+'; scope CardCorpus senza match conservativo',str(r['declared_cards'])+' dichiarati','CardCorpus IT + publisher/TCGdex EN','Verificare codice data e distribuzione (promo, deck, espansione), poi exact crosswalk/roster; non duplicare sotto alias','Set/prodotto e stampa espliciti, nessuna duplicazione')
        packs=[r for r in international['sets'] if r['language']=='italian' and r['name'].startswith('Buste premio Play! Pokémon serie ') and not r['exact_local_candidates']]
        if packs:
            add(f"Buste premio Play! Pokémon: {len(packs)} serie italiane con {sum(r['declared_cards'] for r in packs)} associazioni dichiarate CardCorpus, non carte nuove. Il [publisher italiano](https://play.pokemon.com/it-it/rewards/gallery/?filter=series7) conferma logo Play! e finiture speciali; [checklist ufficiale serie 9](https://www.pokemon.com/static-assets/content-assets/cms2/pdf/trading-card-game/checklist/prize_pack_series_9_web_cardlist_en.pdf). Assenza set dedicato non dimostra l'assenza dello stamp/finish sotto il printing originale.")
            issue('P1','IT/Play! Prize Packs','Serie e stamp/finish da correlare con printing di origine',str(sum(r['declared_cards'] for r in packs))+' associazioni candidate, non carte uniche','Publisher checklist + CardCorpus IT','Importare overlay per (set origine, numero, stamp, finish, serie); verificare varianti già presenti, zero archetipi duplicati','Roster stamp/foil verificato per ogni serie e provenienza indipendente')
        prize=d/'prize-packs/prize-pack-coverage.json'
        if prize.exists():
            pp=load(prize)
            if pp['catalog_revision']!=manifest['revision']:raise ValueError('Prize Pack revision differs')
            add(f"Verifica puntatori stampa originale e variant: {len(pp['series'])} serie, {sum(x.get('roster_rows',0) for x in pp['series'])} righe roster, {pp['variant_associations']} associazioni di finitura, {pp['unique_base_stamp_finish_candidates']} tuple distinte (original set, numero, stamp, finish). Esiti distinti: {pp['unique_candidate_status']}; artista: {pp['candidate_artist_anchors']}. Alias `stamp-player-rewards-program` vs `play_pokemon_stamp` è candidato semantico, non equivalenza validata; gli stamp mancanti non sono carte nuove. Vedi prize-packs/prize-pack-coverage.csv.")
        m26=[r for r in international['sets'] if r['language']=='english' and r['code']=='M26' and not r['exact_local_candidates']]
        if m26:
            add(f"McDonald’s M26: CardCorpus EN {m26[0]['declared_cards']} slot; [publisher US](https://www.pokemon.com/us/news/pokemon-happy-meals-return-to-mcdonalds-in-the-us) conferma promozione. Nessuna release IT dimostrata; fonte EN può essere supportata con provenance e scope appropriato.")
            issue('P1','EN/M26','Prodotto recente US senza esatta identità locale',str(m26[0]['declared_cards'])+' slot dichiarati','Pokemon US + CardCorpus EN','Verificare roster reale e lingua; supporto EN dichiarato, non inventare traduzioni/stampe IT','Checklist e dettagli esatti, release region esplicita')
    add('');add('## 3. Giappone — scope oltre TCGdex')
    jps=[r for r in rows if r['language']=='ja-JP' and r['qa']['metadata'] and not r['qa']['source_ids']]
    add(f"Set JP locali vuoti: {len(jps)}. Precedente audit CardCorpus (pinned revision) per questi set: {dict(count(jps,lambda r:r.get('alternate_cardcorpus_previous',{}).get('status','non verificato')))}. Il conteggio strutturalmente completo non è equivalenza editoriale e non dimostra tutte le finiture.")
    prior=[r.get('alternate_cardcorpus_previous',{}) for r in jps]
    add(f"Roster precedenti: {sum(x.get('rosterCount',0) or 0 for x in prior)} candidati, {sum(x.get('coverage',{}).get('structurally_complete',0) for x in prior)} strutturalmente completi, {sum(x.get('coverage',{}).get('incomplete_gameplay',0) for x in prior)} gameplay incompleti, {sum(x.get('coverage',{}).get('missing_text',0) for x in prior)} senza testo. Non equivale a importabili.")
    official_links=[r for r in jp['local_japanese_sets'] if r['coverage']=='empty' and len(r.get('publisher_candidates',[]))==1 and r['publisher_candidates'][0].get('cardlist')]
    add(f"{len(official_links)} set vuoti con esatta identità titolo/data e link ufficiale alla ricerca: {', '.join(r['code'] for r in official_links)}; candidati P1 per adapter publisher.")
    cc=jp['cardcorpus_products'];pub=jp['publisher_cached_products'];ccm=[r for r in cc if r['status']=='publisher_corroborated_product_without_exact_local_identity']
    add(f"CardCorpus JP: {len(cc)} prodotti; classi {dict(count(cc,lambda r:r['status']))}. Fonte publisher cached: {str({k:v for k,v in pub.items() if not isinstance(v,(list,dict))})}. **{len(ccm)} prodotti senza esatta identità locale non sono altrettanti set mancanti**: box, deck, promo e alias possono condividere carte.")
    m7_cc=next((r for r in cc if r.get('code')=='M7'),None)
    m7p=d/'jp-live/reproducible/publisher-roster.json'
    if m7p.exists():
        m7=load(m7p);official=m7.get('official',{});limits=m7['limitless'];sample=m7.get('detail_sample',{})
        add(f"M7 Aura Seeker: release 27/11/2026, codice/titolo attestati dal [publisher](https://www.pokemon-card.com/ex/m7/) e [Limitless](https://limitlesstcg.com/cards/jp/M7); nessun codice M7 locale o nell’indice JA verificato oggi.")
        add(f"M7: ricerca ufficiale filtro {m7['matching_filter_ids']}, {official.get('unique_ids')} ID unici in {official.get('verified_pages')} pagine su {official.get('declared_hits')} hits; Limitless {limits['unique_numbered_links']} link numerati. Campione publisher: ID {sample.get('publisher_id')}, {sample.get('printed_set_code')} {sample.get('number')}/{sample.get('printed_denominator')}, gameplay presente {sample.get('has_gameplay_sections')}. CardCorpus dichiara 114: gli slot oltre 78 non risultano dimostrati da queste due checklist, da verificare separatamente. Non considerare 114 un roster di carte pronte.")
        if m7.get('cardcorpus'):
            cardcorpus=m7['cardcorpus'];add(f"CardCorpus M7 roster effettivo: {cardcorpus.get('total_entries')} entry, {cardcorpus.get('unique_numbers')} numeri unici; {len(cardcorpus.get('numbers_outside_limitless',[]))} fuori checklist Limitless. Rarità: {cardcorpus.get('rarities')}; endpoint text: {cardcorpus['text_evidence']['status']}.")
    if m7p.exists() and m7_cc and not any(r['language']=='ja-JP' and r['code']=='M7' and r['qa']['metadata'] for r in rows):
        issue('P0','JP/M7','Nuova espansione confermata esternamente assente dal catalogo; publisher+Limitless 78 base, CC 114 totali candidati','78 pubbliche + 36 potenziali extra','pokemon-card.com/card-search/ pg=964; Limitless JP; CardCorpus','Generico adapter ufficiale: opzione titolo, pagine hitCnt con ID unici, dettagli con codice+numero e gameplay; secret via seconda fonte','78 exact identity verificate; candidate extra confermate singolarmente; nessuna carta fittizia')
    add('');add('## 4. Pocket isolato')
    local=[r for r in pocket if r.get('bundle')];add(f"Bundle Pocket: {len(local)} set, {manifest['pocket_numbers']} numeri distinti. Revisione indipendente: {data['pocket'].get('independent_latest_ref') or 'non verificata'}; fonte bundle 2.15.0. Non si aggiunge al totale fisico.")
    summary.extend(table(['Fonte','Set con roster effettivo completo/provato','Slot esaminati','Numeri provider assenti (anche alias)'],[['Limitless (link tutti)',sum(r.get('limitless_roster_status')=='complete_link_roster' for r in pocket),sum(r['limitless_actual_link_numbers'] for r in pocket if r.get('limitless_roster_status')=='complete_link_roster'),sum(len(r.get('limitless_missing_numbers',[])) for r in pocket)]]+[[f'TCGdex {lang}',sum(bool((r['tcgdex'][lang].get('actual_roster_count') or 0)>0) for r in pocket),sum(r['tcgdex'][lang].get('actual_roster_count',0) or 0 for r in pocket),sum(len(r['tcgdex'][lang].get('missing_numbers',[])) for r in pocket)] for lang in ['it','en','ja']]+[[f'Independent {lang}',sum(bool(r['independent'].get(lang)) for r in pocket),sum((r['independent'].get(lang) or {}).get('roster_count',0) for r in pocket),sum(len((r['independent'].get(lang) or {}).get('missing_numbers',[])) for r in pocket)] for lang in ['it','en']]))
    add('Un endpoint Pocket JA non disponibile non significa che le carte Pocket fisiche/giapponesi siano mancanti. Il dato digitale vive in un namespace autonomo; eventuali nuovi set devono essere importati dal feed Pocket, non dal catalogo fisico.')
    for r in pocket:
        miss=r.get('limitless_missing_numbers',[]);extra=r.get('limitless_extra_numbers',[])
        independent_missing=any((x or {}).get('missing_numbers') for x in r['independent'].values())
        if r.get('bundle') and miss and len(miss)==len(extra) and not independent_missing:
            add(f"- **{r['code']}**: numerazione discordante tra fonti, provider {miss}, bundle {extra}; stessa cardinalità e roster indipendente identico. Non importare doppioni; identità 1:1 da provare.")
            issue('P1','Pocket/'+r['code'],'Cardinalità identica ma numeri discordanti (possibili alias)',str(len(miss))+' numeri per parte','Limitless / independent releases','Riconciliare identità artwork/edizione con metadati esatti; non basarsi sul nome','Zero associazioni errate o duplicati')
        elif not r.get('bundle') or miss or independent_missing:
            issue('P0','Pocket/'+r['code'],'Slot/set feed digitale assenti da bundle','Vedi pocket-set-coverage.csv','Limitless / independent releases','Confrontare chiave (set digitale, numero) e rigenerare archivio Pocket','Roster esatto, nessuna commistione con fisico')
    add('');add('## 5. Confronto DEX locale (solo diagnostica)')
    add('DEX non è una fonte di ingestion/versionamento: utilizzare gli aggregati del suo catalogo autorizzato per prioritizzare candidati, non distribuire raw DB o artwork. Vedi report separato e revisione esatta: '+dex['catalog_revision']+'.')
    add(f"Risultati identità: {dex['identity_summary']}. I numeri non verificati, gli ID senza crosswalk e le varianti non comparabili non sono errori certi.")
    add('');add('## 6. Piano e criteri di chiusura')
    add('- P0: metadata mancanti/orphan, nuove espansioni recenti, roster con slot espliciti mancanti; test seed bundle e QA con identity.\n- P1: set vuoti legacy, riconciliazione alias/collisioni e acquisizione da fonte alternativa quando TCGdex non offre il detail.\n- P2: ampliamento scope oltre IT/JP, prodotto/set crosswalk, verifiche release e fallback lingua. DEX solo diagnostica.\n- Rebuild deterministico: input versionati/manifest con SHA, policy per fonte e per lingua, fail closed se manca il dettaglio di gameplay, evidenza per finitura; test regressione e audit delta. Nessuna regola per singola carta, niente LLM nella pipeline.\n- Non promettere 100% sovrascrivendo denominatori dichiarati o ignorando roster sconosciuti. Pubblicare separatamente copertura ID, scansioni decodificate, metadati, finiture e provider non verificabili.')
    add('');add('File: `paper-set-coverage.csv`, `pocket-set-coverage.csv`, `japanese-product-candidates.csv`, `remediation-matrix.csv`, `coverage.json`, `manifest-counts.json`, `provider-paper-rosters.json`. Roster public evidence cache locale, nessuna risorsa protetta versionata.')
    (d/'summary.md').write_text('\n'.join(summary)+'\n',encoding='utf-8')
    with (d/'remediation-matrix.csv').open('w',encoding='utf-8',newline='') as f:
        w=csv.writer(f);w.writerow(['priority','scope','evidence','denominator','source','remediation','acceptance']);w.writerows(sorted(queue))

if __name__=='__main__':main()
