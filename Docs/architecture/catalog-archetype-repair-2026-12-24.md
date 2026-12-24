# Integrazione mirata delle famiglie Malie — 1.0

L'audit aveva rilevato 263 righe fisiche pubbliche con `archetype_id` nullo
pur disponendo della coppia esatta `deck_limit_id` / archetype nel crosswalk
Malie versionato. Nessun valore non nullo risultava in conflitto. L'export
del catalogo aveva conservato quei null; la migration v7 già eseguita non
viene ripetuta e il seeder non riscrive il catalogo esistente.

## Procedura deterministica

Dalla repo, senza rete o accesso al database personale:

```sh
PYTHONDONTWRITEBYTECODE=1 python3 scripts/test-enrich-catalog-archetypes.py
PYTHONDONTWRITEBYTECODE=1 python3 scripts/enrich-catalog-archetypes.py
PYTHONDONTWRITEBYTECODE=1 python3 scripts/enrich-catalog-archetypes.py --apply
PYTHONDONTWRITEBYTECODE=1 python3 scripts/enrich-catalog-archetypes.py
```

Il dry-run produce gli ID precisi, le eventuali esclusioni, il numero di
fonti Live corroboranti. L'applicazione aggiorna soltanto i null, previa
verifica degli hash degli shard e delle identità esatte di stampa, lingua
internazionale, numero, fonte TCGdex e chiave canonica. I dati gameplay
devono coincidere tra finiture della stessa stampa; un archetipo non nullo
discordante o una discordanza con un manifest Live disponibile fa scartare
il gruppo. Le righe derivate da import individuali non vengono toccate.
La chiave del crosswalk non è il solo nome ma l'identità di stampa esatta,
generata dal join TCGdex/Malie versionato.

## Esito

| Set | Valori null → archetipo |
|---|---:|
| 30th | 244 |
| mee | 8 |
| sv01 | 2 |
| sv02 | 2 |
| sv03 | 1 |
| sv03.5 | 2 |
| sv06.5 | 4 |
| Totale | 263 |

217 righe hanno anche riscontro indipendente nell'indice Live; le altre
46 derivano dalla coppia esatta del crosswalk Malie già in bundle.
Nessun conflitto o gruppo con gameplay divergente è stato riscontrato.
Il confronto campo per campo col commit precedente ha verificato che
identità fisiche, functional ID, deck limit, testo, immagini, finiture e
altri metadati restano identici. Le uniche modifiche oltre al campo
archetype sono dimensioni/checksum dei sette shard, manifest e indice.
Il dry-run dopo l'applicazione trova 0 correzioni pendenti. CLI:
51.257 righe pubbliche, 387 set, 0 incompatibilità runtime, 30 risorse
verificate; non si dichiara completezza globale del catalogo.

## Database già esistente

La modifica riguarda il bundle per seed pulito; non introduce migration
né una scansione all'avvio o reset sul device. Il normale sync per set
TCGdex usa già `MalieReprintIndex` nel mapper e `HashEqualityDeltaStrategy`
confronta il record intero. Quando il set viene realmente risincronizzato
con la stampa esatta proveniente dal provider, la famiglia viene
persistita sullo stesso ID. La correzione non va presentata come
immediatamente applicata ai database già installati: il seed è
cold-empty-only e non esiste ancora un reconciler della revisione bundle.

Verificato con test deterministico su GRDB in memoria: mapper di una
stampa esatta già presente nel crosswalk, precedente identità senza
famiglia e due copie possedute, refresh tramite SyncOrchestrator con
fonte mock; l'ID e le copie rimangono identici e il secondo refresh
non modifica record. Il test non implica che la rete restituisca
sempre ogni variante storica. Suite Malie e test mirato sync: 5/5;
test Python del guard: 4/4.
