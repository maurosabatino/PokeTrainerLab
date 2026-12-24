# Audit riproducibile delle immagini del catalogo

L'audit usa **la copia QA esistente**, senza modificare il database di origine, il simulatore o il telefono. L'inventario registra riferimenti e metadati pubblici: non esporta collezione, mazzi, preferenze, token o prezzi. I file risultanti restano sotto `build/` (ignorato da Git).

## Esecuzione

Dal checkout reale del progetto, con `O` percorso sotto `build/`, `D` percorso della sandbox dati dell'app QA e `A` percorso `PokeTrainerLabData_PokeTrainerLabData.bundle/Catalog` del bundle installato:

```sh
O="$PWD/build/OvernightAudit/$(date +%Y%m%d)/images"
mkdir -p "$O"
swift build --package-path PokeTrainerLabData --jobs 2 --product PokeTrainerDataCLI
CLI="$(swift build --package-path PokeTrainerLabData --show-bin-path)/PokeTrainerDataCLI"
"$CLI" validate-catalog-resources
"$CLI" audit-artwork-inventory \
  --database "$D/Library/Application Support/PokeTrainerLab/poketrainerlab.sqlite" \
  --output "$O/inventory.json"
uv run --no-project --python 3.13 --with Pillow==12.2.0 --with UnityPy==1.25.4 \
  python scripts/audit-catalog-artwork.py --inventory "$O/inventory.json" \
  --catalog "$A" --cache "$D/Library/Caches/ImageCache" --output "$O" \
  --deadline '2026-12-24T08:40:00+01:00' --global-workers 8
```

Sostituire la data di fine con il limite temporale desiderato con fuso esplicito. L'inventario incorpora la revisione delle risorse e deve corrispondere al bundle installato; non rigenerarlo durante una scansione o una ripresa. Per proseguire una scansione interrotta, eseguire lo stesso comando con una nuova scadenza, stessi input e output. Un checkpoint errato viene rifiutato tramite SHA-256. I provider che hanno negato l'accesso sono esclusi anche quando si riprende lo stesso checkpoint; solo un nuovo audit successivo e autorizzato può riverificarli. Su Mac alimentato si può premettere `caffeinate -im` al comando di audit; nessuna modifica persistente alle impostazioni.

## Semantica delle prove

- L'inventario Swift usa repository e risolutori di produzione; include record effettivamente visibili, alias mantenuti nel database, set e Pocket dal catalogo in bundle. Nessuna deduzione di set non presenti: integrare con l'audit dei metadati per verificare la copertura esterna.
- Gli URL effettivi della griglia e del dettaglio sono separati, con ordine dei fallback. Si distinguono l'immagine in lingua dichiarata, il fallback EN, altre lingue e riferimenti con lingua non verificata. Non si presume che un URL funzionante provi via OCR l'esatta identità stampata.
- Le richieste HTTP sono deduplicate, con limite di concorrenza per host e globale. Solo HTTPS pubblico; niente autenticazione o bypass. Un 401/403/429 arresta quel provider; 404/410 sono assenze effettive della risorsa, gli altri HTTP e timeout restano inconclusivi.
- Le immagini sono decodificate integralmente in RAM con Pillow, compresi AVIF, entro limiti di byte e pixel. Non vengono salvate immagini su disco. Live viene verificato tramite manifest con hash dei singoli shard, bundle Unity e texture/materiali esatti, incluso substrato laminate condiviso. Il rendering/compositing Metal, il crop e le prestazioni UI sul dispositivo non sono verificati da questo processo.
- La cache QA è consultata in lettura soltanto sui riferimenti non disponibili online. Fallback funzionante, assenza effettiva, solo cache, riferimento mancante e stato inconclusivo sono distinti; nessun dato non controllato viene promosso a successo.
- Branding, loghi e simboli sono distinti: un fallback al logo della serie non è prova di logo originale del set. Pocket non richiede un simbolo fisico.

## Risultati

`progress.json` (15 s), `checks.sqlite` (checkpoint WAL), `summary.json` e `SUMMARY.md` (5 min), `all-records.csv`, `anomalies.csv`, `anomalies.jsonl`, `url-collisions.json` (alla fine o scadenza). Usare `--report-only` sullo stesso comando dopo l'arresto della scansione per rigenerare i report senza nuove richieste. `complete` indica che tutte le richieste pianificate sono state elaborate, non che tutte le immagini funzionino. Non usare il conteggio URL come conteggio carte.

Test offline: `uv run --no-project --python 3.13 --with Pillow==12.2.0 --with UnityPy==1.25.4 python scripts/test-audit-catalog-artwork.py`.
