# Poké TrainerLab 1.0 — gate di rilascio personale

Data: 24 dicembre 2026. Il candidato iniziale (commit `4210a7e`, build 2)
è documentato in questa prima sezione; la build definitiva 1.0.0 (3)
include il completamento delle ristampe storiche (vedere addendum).
Uso personale esclusivamente; nessuna distribuzione pubblica/App Store.
La build precedente (1.0.0 build 1) era quella di sviluppo.

## Scope concordato

Solo modifiche prima della 1.0 con rapporto rischio/valore favorevole.

| Attività | Esito |
|---|---|
| Compatibilità prezzi legacy | Commit `feeeb47`: 1.190 record con struttura annidata leggibili mantenendo le mappe separate, precedenza al formato moderno, nessuna migrazione; test mirati 11/11. |
| Artwork | Due esiti di rete SV5K-033 e 090 ora disponibili e decodificati. Le 19 righe mancanti restano non forzate: alcune fonti hanno identità, stampa/edizione o numerazione non riconciliate. [Riscontro](../architecture/catalog-artwork-remediation-2026-12-24.md). |
| Nuove carte/set | PCG e M7 confermati come lacune di scope, ma nessuna ingestione senza identificazione completa e source adapter: [gate](../architecture/catalog-ingestion-release-1.0-gate.md). |
| Correlazioni Malie | Commit `185e6b2`: 263 null valorizzati da crosswalk esistente in sette shard IT, 217 anche riscontrati nell'indice Live. Nessun altro campo o ID cambiato; rigenerazione deterministica, zero nuovi errori di compatibilità snapshot. I DB già esistenti si aggiornano a refresh effettivo del set, senza reset o scan di avvio. [Procedura](../architecture/catalog-archetype-repair-2026-12-24.md). |

Rimandati a patch successive: scope storico JP, Prize Pack, arte ambigua,
loghi/metadata non essenziali, nuova pipeline di ingestione publisher.
Ulteriore gap emerso nei test utente: ristampe storiche Allenatore con
wording diverso e archetype assente. L'export locale TCGL dimostra le
famiglie Ultra Ball e Boss's Orders anche in set antecedenti SV; non
modificare il limite copie, l'equivalenza di Pokémon o le identità fisiche
senza procedura generica e validazione diff. Riferimento: [Play! Pokémon
TCG Tournament Handbook, §4.1.3](https://www.pokemon.com/static-assets/content-assets/cms2/pdf/play-pokemon/rules/play-pokemon-tcg-tournament-handbook-en.pdf#page=11):
nome uguale e funzionalità identica, non confronto letterale del testo.

## Verifica regressione automatica

| Suite | Test | Esito | Differenza dal baseline 23/12 |
|---|---:|---|---|
| Domain | 503 | 7 issue | Nessuna nuova, stessi test e sorgenti |
| Data | 264 | 17 issue | Nessuna nuova, inclusi due timeout URLProtocol già riprodotti in XCTest |
| CLI | 19 | 0 issue | Verde |
| App unit iOS | 273 | 8 issue | Stesse issue BackupExport e alias 30th |
| UI Release | 5 | 0 failure | Verde |

Totale: 1.059 test unit/CLI, oltre a 5 UI; **32 issue preesistenti**,
non si dichiara suite complessiva verde. Confronto automatizzato delle
coppie (nome test, file Swift) e molteplicità dei fallimenti con i log
della migrazione Swift Testing: zero nuovi o risolti. Riferimento:
[Baseline e migrazione](../architecture/swift-testing-migration.md).
I problemi preesistenti restano nel backlog; non sono stati nascosti
disabilitando test né modificando assert. Per un futuro rilascio
pubblico è necessario risolverli e completare checklist di accessibilità,
backup/restore e CloudKit sul dispositivo reale.

La suite UI ottimizzata sulla copia QA include mercato con finiture reali,
branding set giapponesi, distinzione ristampe/varianti di Lunatone,
cinque cicli PRE espansione → dettaglio → pannelli → ritorno e
ricerca Pocket. 182 secondi di test, 5/5 verdi. L'audit snapshot
verifica tutti i 51.257 record pubblici e 387 set, 30 risorse, zero
incompatibilità runtime. La copertura immagini 99,96% è la baseline
puntuale del catalogo presente, non la completezza globale, e non è stata
ricalcolata dopo solo due probe.

## Riproduzione

```sh
swift test --package-path PokeTrainerLabDomain --jobs 2
swift test --package-path PokeTrainerLabData --jobs 2

make generate
# Impostare QA_SIM con UDID del simulatore QA e invocare lo scheme corretto:
xcodebuild test -scheme PokeTrainerLab -configuration Debug \
  -destination "id=$QA_SIM" -derivedDataPath DerivedData/Recovery \
  CODE_SIGNING_ALLOWED=NO ONLY_ACTIVE_ARCH=YES ARCHS=arm64 \
  ENABLE_TESTABILITY=YES -parallel-testing-enabled NO \
  -only-testing:PokeTrainerLabTests

xcodebuild test -scheme PokeTrainerLabQA -configuration Release \
  -destination "id=$QA_SIM" -derivedDataPath DerivedData/Recovery \
  CODE_SIGNING_ALLOWED=NO ONLY_ACTIVE_ARCH=YES ARCHS=arm64 \
  -parallel-testing-enabled NO \
  -only-testing:PokeTrainerLabUITests/PhysicalExpansionUITests/testCompactMarketUsesRealFinishAndHistoryOnlyInMarket \
  -only-testing:PokeTrainerLabUITests/PhysicalExpansionUITests/testJapaneseSetBrandingCatalog \
  -only-testing:PokeTrainerLabUITests/PhysicalExpansionUITests/testLunatoneSeparatesReprintsFromPhysicalVariants \
  -only-testing:PokeTrainerLabUITests/PhysicalExpansionUITests/testRepeatedLargeExpansionDetailNavigation \
  -only-testing:PokeTrainerLabUITests/PocketCatalogUITests/testLatestPocketSetAndReturnToPhysicalCatalog

make release
```

Log locali in `build/Release1.0/`, non versionati. Nessun reset DB.

## Build per dispositivo

`make release`: BUILD SUCCEEDED. App e widget firmati, entrambi
`CFBundleShortVersionString=1.0.0`, `CFBundleVersion=2`.
Un warning già non bloccante sulla configurazione delle orientazioni viene
segnalato da Xcode durante Validate. Build prodotta sul Mac; nessuna
installazione fisica o modifica alla collezione dell'iPhone in questo gate.

## Addendum: completamento della 1.0.0 (build 3)

Dopo la prova personale della build 2, rilevata omissione di ristampe
Allenatore storiche. Il fix `462d0f8` integra 144 riferimenti di stampa
storici (218 varianti) da dati Live bilingui già auditati, senza
riprodurre/esportare il DB di gioco. Ultra Ball: 18 stampe numerate IT
presenti e collegate; Ordini del Capo: 13. Il generatore è ripetibile e
scarta conflitti. Le famiglie Malie precedentemente valorizzate nel
bundle vengono risolte anche a lettura quando nel DB già installato
l'archetype persistito è nullo; query inverse attraverso l'indice
deck-limit già esistente e filtro esatto. Non si altera il DB, la
collezione o il decking ID né si introdurrà una scansione all'avvio.
[Dettaglio, guardie e limiti](../architecture/historical-trainer-reprints.md).

- 6 test Swift mirati + 3 test Python guardie superati.
- 31 risorse, 387 set, 51.257 record fisici pubblici: validazione completa
  senza incompatibilità; nessuna modifica alle carte fisiche.
- Suite ripetute sulla build 3: 503 Domain, 265 Data, 19 CLI, 273 App,
  **1.060 test**. Stesse 32 issue preesistenti (7 + 17 + 8); nessun nuovo
  fallimento o test disabilitato rispetto alla build 2.
- DB QA pre-prova: `quick_check=ok`, 51.404 record inclusi derivati;
  archetype persistito nullo per BW5-102, SWSH2-154 e 30th-128.
  Il nuovo test UI naviga da MEG verso le prime due ristampe e
  verifica che la terza sia disponibile senza rigenerazione.

### GitHub Flow

La decisione del proprietario è consolidare le PR #14 e #15 e allineare
`main` al lavoro verificato, poi rimuovere soltanto i branch interamente
integrati. Il tag candidato `v1.0.0` puntava a `4210a7e`; Mauro ha
richiesto esplicitamente di sostituirlo una sola volta con il tag
definitivo, **dopo** il consolidamento di `main`. Il commit candidato
rimane nella storia, nessun force-push dei branch. Da questo rilascio
GitHub Flow, tag SemVer immutabili e branch brevi/PR come da
[AGENTS.md](../../AGENTS.md#github-flow-from-consolidated-personal-release-100).

**Esito UI definitivo:** mercato, Lunatone e stress PRE cinque cicli
sono passati in Release. Il nuovo test inizialmente trovava il bottone
Giovanni ma uno swipe rapido lo rendeva non tappabile; senza toccare
il codice applicativo, il gesto controllato ha superato il test al
rerun (50,396 s). Screenshot reali: Ultra Ball BW5/DEX 102 con 18 stampe
e 30C 128 collegata; Ordini del Capo RCL 154 con 13 stampe.
Il DB QA dopo la prova resta integro (51.404 righe, null persistiti
immutati). Output `build/Release1Final/`.

**Build definitiva:** `make release` BUILD SUCCEEDED; app e widget
`1.0.0 (3)`, firma valida. Nessun reset DB. Build sul Mac pronta
per installazione personale. Warning di orientazione rimasto invariato.
