# Poké TrainerLab — audit integrato del catalogo, 24 dicembre 2026

**Esito:** scansione notturna conclusa alle 04:39 CET, tutti i 70.566 lavori di verifica delle risorse elaborati. L'app è molto vicina a una buona copertura visiva del catalogo **già presente**, ma rimangono lacune di ingestione e qualità dei dati da chiudere. Non è ancora dimostrata una copertura globale al 100%.

- Build applicativa di riferimento: `7573130` (`roadmap/vnext`).
- Revisione del catalogo in bundle e QA: `783c5664a2d18d492748e24ebe22b89c61692962768935de3b1624c2d8d06d79`.
- Analisi in sola lettura del database QA del simulatore, bundle con hash verificati, fonti pubbliche e checkpoint riprendibili. Nessuna modifica ad app, dati, collezione o iPhone.
- Perimetro materiale: stampati IT/JP più Pocket IT/EN isolato; le altre lingue non sono state materializzate nel DB QA e non si dichiarano complete.

## 1. Executive summary

| Indicatore | Esito |
|---|---:|
| Righe fisiche (stampa/finitura), complessive | 51.404 |
| Righe fisiche pubbliche / derivate locali | 51.257 / 147 |
| Righe fisiche visibili (378 alias nascosti) | 51.026 |
| Identità fisiche di navigazione (stampe distinte) | 33.675 |
| Carte Pocket | 4.723 |
| Espansioni con metadata fisici / Pocket | 387 / 28 |
| Righe carte visibili con immagine decodificata online | 55.728 / 55.749 (99,96%) |
| Immagini senza riferimento o senza candidato disponibile | 19 righe, 15 identità di stampa |
| Immagini inconclusive (rete/HTTP) | 2 righe |
| Branding disponibile, incluse alternative | 399 / 415 (96,14%) |
| Errori strutturali di metadata | 1.786 distinti ID pubblici |
| Carte esplicitamente mancanti in roster TCGdex JP interrogabili | 4 |
| Nuova espansione fisica JP interamente assente | M7 Aura Seeker: 78 slot base confermati |

Le 70.566 verifiche deduplicate generano 77.531 esiti di candidati (75.862 disponibili, 1.655 assenti, 10 HTTP e 4 rete inconclusivi); **non** sono 77.531 carte. Un URL primario non disponibile può essere coperto da un fallback verificato. L'integrità SQLite è OK (zero violazioni FK) e la parità fra DB QA e bundle su tutti i 51.257 ID pubblici e 22 campi controllati è esatta: le anomalie di contenuto sono quindi anche nella snapshot di catalogo o nei dati cache/contratti, non semplicemente in un caricamento incompleto del simulatore.

## 2. Immagini, finiture e branding

| Scope | Righe visibili | Griglia e dettaglio online | Assenti | Inconclusive |
|---|---:|---:|---:|---:|
| Fisico IT | 34.585 | 34.583 | 2 | 0 |
| Fisico JP | 16.441 | 16.422 | 17 | 2 |
| Pocket IT/EN | 4.723 | 4.723 | 0 | 0 |

Anche 378/378 alias fisici nascosti sono disponibili. Non ci sono immagini esclusivamente in cache per le righe controllate. La decodifica completa verifica byte e pixel, non è un'OCR né prova che compositing/shader e crop in UI siano perfetti.

### Tutte le immagini senza candidato funzionante

| Scope / set | Numeri | Righe | Remediation |
|---|---|---:|---|
| IT MEP | Museum (Pikachu at the Museum), regular e jumbo | 2 | Fonte promozionale ufficiale / immagine esatta dell'edizione; non riusare arbitrariamente la stampa normale per jumbo. |
| JP PMCG1 | 097–102, energie no-rarity | 6 | Archivio storico giapponese; verificare assenza del simbolo rarità e ciascun tipo, non sostituire con scansione moderna. |
| JP S8 | 126–129 | 4 | Ricercare le quattro stampe esatte via archivio ufficiale, gallery e fonte alternativa verificata. |
| JP VS1 | 143, 144, 151 (base + first edition) | 6 | Distinguere stamp 1st edition e artwork, recuperare entrambe le versioni solo se confermate. |
| JP web1 | 032 | 1 | Ricerca esatta stampa e testo nel catalogo storico. |
| JP SV5K | 033 e 090 | 2 inconclusive | Nuova verifica mirata dopo gli errori transitori, senza classificarle come mancanti. |

I 17 record JP assenti sono senza riferimento; le due righe IT hanno candidati non disponibili. Per ogni nuova risorsa salvare chiave set/numero/lingua/finitura, fonte e checksum, non l'immagine in Git. Ripetere audit per entrambe le superfici.

### Qualità e provenienza

- IT visibili: 21.768 griglie con lingua esatta dichiarata, 12.785 fallback inglesi, 30 riferimenti non verificati a livello lingua (30 divergenze griglia/dettaglio). Fallback EN valido se identità esatta: non è un'immagine assente, ma va mostrato come tale.
- JP: 15.966 lingua esatta dichiarata, 456 riferimenti disponibili con lingua non verificata. Pocket: 1.097 esatta dichiarata IT, 3.626 fallback EN.
- 6 URL condivisi fra due identità di stampa (XYA con g1/28a, xy10/54a, xy3/55a, xy4/24a, xy6/92a, xy9/107a): verificare se sono alias di promo, non deduplicare automaticamente.
- Layer foil Live verificati per 5.762 righe IT visibili (più 25 alias), etch per 1.175 (più 2 alias). Malie foil: 5.442 disponibili, 6 inconclusivi; etch: 1.166 disponibili, 2 inconclusivi (oltre agli alias). Sono conteggi di riferimenti disponibili, non la percentuale di tutte le finiture fisiche effettivamente pubblicate. Occorre un denominatore per finitura attesa e regressioni visive Metal su iPhone/simulatore: regular, holo, reverse, Poké Ball, Master Ball, stamp, etched/SAR separati da rarità.

### Branding dei set

| Catalogo | Branding (anche fallback) | Logo candidato | Simbolo candidato |
|---|---:|---:|---:|
| IT | 182/183 | 167/183 | 141/183 |
| JP | 189/204 | 5/204 | 4/204 |
| Pocket | 28/28 | 28/28 | N/A |

16 set senza branding: IT `tk-sm-l`; JP `CS3b, CS1.5, CS2b, CS4a, CS2a, CS3.5, CS3D, CSA, CS3a, CS4, CS4b, CS1b, CS4Da, CS2.5, CS1a`. I 15 codici CS hanno gli stessi metadata titolo/data dichiarati: verificare l'identità prima di associare asset. I 199 set JP senza candidato logo hanno spesso un'immagine di confezione, simbolo o altro fallback; non sono 199 tile vuote. Distinguere logo originale, simbolo, prodotto e serie nella provenance. Per Pocket il simbolo fisico non è richiesto.

## 3. Metadata e integrità del dominio

Le anomalie sono classificate per severità. Un ID può generare più eventi, quindi i conteggi non sono sommabili come numero di carte difettose. Totale 25.680 eventi: 1.786 errori strutturali (1.786 ID pubblici), 15.726 review (11.928 ID pubblici/digitali, 93 derivati), 8.168 coperture (7.747 ID pubblici/digitali, 147 derivati e 92 eventi set).

| Severità | Regola | Eventi | Stampa/azione |
|---|---|---:|---|
| Errore | MARKET_MAP_LEGACY_NESTED | 1.190 | Decoder incompatibile, 1 IT e 1.189 JP. |
| Errore | SET_ORPHAN_CARD | 333 | ex7: 111 stampe senza parent set. |
| Errore | MALIE_ARC_MISMATCH | 263 | 174 stampe con scostamento dal crosswalk protetto. |
| Review | RULE_ENGLISH_CLAUSE | 10.541 | 8.170 ID, 4.009 stampe; possibile fallback EN, non errori di traduzione certi. |
| Review | POKEMON_GAMEPLAY_ABSENT | 2.006 | 1.133 stampe; distinguere carte speciali non giocabili. |
| Review | TRAINER_SUBTYPE_UNKNOWN | 955 | 475 stampe; mapping categoria/sottotipo. |
| Review | ENERGY_TYPE_UNKNOWN | 815 | 489 ID, 478 stampe; tipo energia. |
| Review | TRAINER_EFFECT_ABSENT | 641 | 387 stampe; recuperare effetto. |
| Review | SAME_PRINT_FINISH_DUPLICATE | 586 | 293 stampe; identità, stamp e finitura prima di unire. |
| Review | MALIE_DERIVED_ARC_UNAVAILABLE | 86 | Derivate locali, approfondimento senza modifica automatica. |
| Review | ENERGY_KIND_UNKNOWN | 67 | 56 stampe; base/speciale. |
| Review | SAME_PRINT_GAMEPLAY_DIVERGENCE | 19 | 9 stampe; confrontare lingua, regole ed edizione. |
| Review | ENERGY_TYPES_SHAPE | 6 | 5 stampe. |
| Review | REGULATION_MARK_SHAPE | 2 | 1 stampa. |
| Review | ABILITY_TEXT_EMPTY / HP_ABSENT | 1 + 1 | 2 verifiche, recuperare solo se applicabile. |
| Copertura | ILLUSTRATOR_ABSENT | 6.194 | 4.128 stampe; credit realmente presente? |
| Copertura | STAGE_ABSENT | 839 | 809 stampe. |
| Copertura | DEX_IDS_ABSENT | 539 | 460 stampe. |
| Copertura | RARITY_ABSENT | 364 | 364 stampe. |
| Copertura | POCKET_CATEGORY_ABSENT | 137 | Due set, verifica classificazione digitale. |
| Copertura | SET_ROSTER_EMPTY | 81 | 80 JP, 1 IT. |
| Copertura | SET_BELOW_DECLARED_COUNT | 7 | Conteggi dichiarati non equivalgono a roster. |
| Copertura | SET_RELEASE_DATE_ABSENT | 4 | Fonte regionale ufficiale. |
| Copertura | POCKET_NONPOSITIVE_SOURCE_ID | 3 | Numeri SP1, possibili alias animati. |

Esempi confermati da 16 probe TCGdex: Tynamo McDonald's 2022 `2022swsh-10` ha in IT e EN un attacco che manca nel QA; Poké Pad `30th-126` non ha effetto nel record IT ma l'EN lo restituisce. Le assenze di weakness/resistenza/ritirata, abilità, costo/danno zero o regolamento su carte storiche non sono automaticamente errori. La rarità non deve essere inferita dalla finitura. L'archetype non può essere dedotto dal solo nome: richiede crosswalk o fingerprint di meccaniche e testi completi.

### Prezzi e identificazione mercato

I dati di cache non provano offerte correnti: per IT 19.870/20.318 stampe hanno un record prezzo (448 no), per JP 13.357/13.357. Non tutte le varianti hanno un prezzo separato; 15.093 IT e 3.084 JP righe variant senza cache. 2.351 JP e 1 IT record prezzo senza timestamp. Non effettuate chiamate alle offerte CardTrader/Cardmarket in questo audit: evitare di scambiare assenza cache per assenza dal mercato. La priorità è risolvere la mappa legacy annidata in modo compatibile, preservando ID precisi e preferenze del marketplace; invalidare selettivamente la cache obsoleta. Validare poi il collegamento esatto e source timestamp, non sintetizzare prezzi per finiture inesistenti.

## 4. Copertura delle espansioni e dei roster

| Fonti | Risultato |
|---|---|
| TCGdex IT roster non vuoti (107) | 14.647/14.647 ID esatti presenti |
| TCGdex JA roster non vuoti (124) | 13.357/13.361 ID esatti presenti; 4 mancanti |
| TCGdex EN alternativo sullo stesso codice IT (80) | 6.293/6.293 ID esatti presenti |
| TCGdex JA/IT roster vuoti anche in locale | 80 JP, 1 IT |
| Pocket feed indipendente v2.15.0 IT/EN | 28/28 set, 4.723/4.723 ID, tutti con artwork |

Quattro slot JP mancanti: `PCG2-067`, `PCG6-043`, `PCG7-015`, `PCG9-028`. Endpoint individuali TCGdex HTTP 200 con ID corretti. Verificare testo, finitura, artwork e generare import tramite adapter, non mano.

**M7 Aura Seeker** (JP, 27 novembre 2026) manca del tutto anche dall'indice TCGdex. L'[archivio ufficiale](https://www.pokemon-card.com/ex/m7/) e [Limitless](https://limitlesstcg.com/cards/jp/M7) confermano 78 numeri base. Il [filtro ufficiale 964](https://www.pokemon-card.com/card-search/resultAPI.php?pg=964&regulation_sidebar_form=all&se_ta=&page=1) restituisce 78 ID su due pagine; [dettaglio campione](https://www.pokemon-card.com/card-search/details.php/card/50856/regu/all) conferma M7 001/078 con gameplay. [CardCorpus M7 a revisione fissata](https://raw.githubusercontent.com/cardcorpus/pokemon-card-dataset/eddbb9e207f9717c7b6872d94d7fe607ad30e273/v1/sets/japanese/aura-seeker.json) elenca 114 slot, di cui 36 segreti ancora da provare individualmente (12 AR, 17 SR, 6 SAR, 1 MUR). L'endpoint testuale alternativo non era disponibile. Non importare 114 record incompleti.

Per 58/80 set JP vuoti esistono roster alternativi con audit testuale: 4.243 candidati strutturalmente completi, 201 incompleti, 270 senza testo (3 ulteriori set con solo roster, 19 ambigui/non mappati). Le prime 13 identità titolo/data con link ufficiale risultano S10b, S1H, S1W, S1a, S2, S2a, S3, S3a, S4, S4a, S5a, S6a, S7R. Verificare ogni numero stampato, testo e finitura prima d'importare. Gli 81 set senza roster non sono vuoti editoriali provati: il dato fonte è incompleto.

`ex7`: TCGdex IT restituisce 404, EN 111 carte e tutte le 111 identità già esistono come orfane sotto scope IT. Verificare il rilascio regionale e correggere la relazione al set senza inventare stampa IT o perdere identità utente. Gli altri 23 codici EN-only nell'indice sono candidati di scope, non set italiani mancanti dimostrati.

**Prize Pack:** confronto su 9 serie, 1.019 associazioni roster, 1.293 finiture, 943 tuple uniche (set originale, numero, stamp, finish): 149 probabili già presenti, 25 altre finiture, 701 candidati stamp assente, 68 identità originali non risolte. Fonti: [gallery italiana Play! Pokémon](https://play.pokemon.com/it-it/rewards/gallery/?filter=series7) e [checklist ufficiale serie 9](https://www.pokemon.com/static-assets/content-assets/cms2/pdf/trading-card-game/checklist/prize_pack_series_9_web_cardlist_en.pdf). Non sono 701 carte nuove confermate: aggiungere solo le varianti provate alla stampa originaria. CardCorpus M26 McDonald's ha 15 slot EN e il [publisher US](https://www.pokemon.com/us/news/pokemon-happy-meals-return-to-mcdonalds-in-the-us) conferma il rilascio; nessuna prova del rilascio italiano. Set vintage/kit POP6, POP8, TK5E, TK5Z e Sole Luna 2018 restano candidati di scope.

**Pocket:** 4.723 ID presenti nel feed indipendente in IT ed EN, nessuna immagine mancante. Limitless presenta tre numeri SP1 28–30 invece di -1/-2/-3 (possibili alias): verificare corrispondenza 1:1, non importare duplicati. TCGdex è parziale (IT 8 roster effettivi non vuoti, 1.227 slot; EN 15/2.480); non usare come unico denominatore. Fisico, mercato e deck builder restano separati.

## 5. Backlog di remediation ordinato

| Priorità | Azione | Criterio di completamento |
|---|---|---|
| P0 | Fix generico decoder mappe prezzi legacy, 1.190 ID | Compatibilità flat/nested testata, nessuna perdita ID esatto o preferenze; zero incompatibilità nel nuovo audit. |
| P0 | Risolvere relazione `ex7` e crosswalk Malie | 111 stampe con parent corretto o quarantena esplicita, 263 scostamenti risolti con source guard, test omonimi diversi e ristampe uguali. |
| P0 | Ingestion JP M7 + 4 slot esatti PCG | Adapter generico roster/dettaglio con paginazione, 78 base + 4 esatte con gameplay e artwork verificati; 36 segrete validate separatamente. |
| P0 | Recuperare 15 identità immagini mancanti; riverificare 2 transient | Stampa, lingua, numero, finitura confermati; decode completo, entrambe superfici; i mancanti reali separati dagli inconclusivi. |
| P1 | Recuperare gameplay / classificazioni mancanti | Provider primario + fallback per campo con provenance; niente regole speciali per carta, test effetti/attacchi e categorie. |
| P1 | Sanare 80 roster JP vuoti e WP IT | Partire dai 13 set con link ufficiale; registrare esiti esatti, impiegare CardCorpus solo con confronto editoriale. |
| P1 | Finiture e layer foil autentici | Denominatore per stampa × finitura reale, alias verificati, test rendering crop/Metal; nessuna finitura falsa. |
| P1 | Branding, set CS e loghi JP | Risolvere 16 assenze; distinguere logo originale e fallback, validare source identity prima di collegarla. |
| P2 | Artista, dexID, rarità, stadio, lingua | Riempire solo campi applicabili; 30 mismatch grid/detail e 456 JP non verificati; fallback EN esplicitato, nessuna perdita dati. |
| P2 | Prize Pack, vintage, McDonald's, Pocket SP1 | Stamp/finish e release comprovati; aggiunte non duplicate e separate dal catalogo digitale. |
| P2 | Prezzi/mercato, aggiornamento dati | Timestamp, mapping exact-product e variante per fonte; misurare cache e offerte reali indipendentemente. |

## 6. Ripetibilità e deliverable

Tre procedure indipendenti sono versionate nella stessa repo:
- [Artwork audit](../03%20Architecture/CatalogArtworkAudit.md) (`84cbf76`): inventario Swift prodotto con gli stessi resolver dell'app, Python/Pillow/UnityPy, checkpoint SHA; 6 test offline.
- [Metadata audit](catalog-metadata-audit.md) (`3cb4305`, `1c21bb2`): SQLite read-only, revisione hash, 22 campi, probe limitati; 6 test offline.
- [Coverage audit](catalog-coverage-audit.md) (`57a1e29`, `08a5a1b`): roster fonte per set, alternate EN, JP publisher, Prize Pack, Pocket e confronto DEX solo diagnostico; 7 test offline.

Istruzioni esatte e prerequisiti nei tre documenti. Le scansioni utilizzano limiti per host e globali, arresto su 401/403/429; nessun bypass. Le immagini non sono conservate in Git. I deliverable completi locali sono in `build/OvernightAudit/20261224/`:

- `images/`: SUMMARY, summary/progress JSON, all-records CSV, anomalies CSV/JSONL, URL collisions, checkpoint SQLite.
- `metadata/`: SUMMARY, cards/sets CSV, issues CSV/JSONL, summary e probe evidence.
- `coverage/`: summary, paper/Pocket-set CSV, remediation matrix, source rosters e prove per JP, EN, Prize Pack.
- Gli ZIP condivisibili escludono dati della collezione, mazzi, righe individuali sintetiche derivate, credenziali e immagini binarie. I totali del report comprendono comunque tutto il QA.

**Gate per la 1.0:** integrità + parità manifest, zero errori di contratto e identità non spiegati, zero immagini effettivamente mancanti nello scope dichiarato; ogni indisponibilità fonte deve essere tracciata e ogni variante generata da evidenza riproducibile, non da correzioni manuali o LLM. Confrontare audit prima/dopo per delta per lingua, categoria, set, finitura e fonte; test UI su griglia, dettaglio, swipe e mercato con dati QA realistici. Il 100% va espresso con denominatori espliciti in ciascuna dimensione, non con una percentuale unica globale.
