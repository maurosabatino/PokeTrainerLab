# Ristampe Trainer storiche — completamento 1.0

Il crosswalk Malie già pubblicato copre soprattutto le serie recenti.
Le ristampe storiche di una stessa carta Allenatore possono avere un testo
localizzato differente o un personaggio nel nome inglese di catalogo,
mentre l'identità di gameplay assegnata dal gioco è la stessa. Il singolo
testo non basta per individuare una famiglia.

L'overlay dedicato `malie-historical-reprints-v1.json` contiene soltanto
coppie identificative base ID TCGdex → (deck-limit ID esatto, archetype ID).
Non sostituisce il crosswalk Malie: lo estende per le stampe Trainer in
cui il catalogo locale TCG Live auditato offre concordanza fra record IT
ed EN, codice set e numero, nome canonico inglese e nome localizzato,
tipo Trainer/sottotipo, e una famiglia già presente nel crosswalk Malie.
Sono scartate intere stampe con candidati in quarantena, discrepanze
fra finiture, testo di fonte non uniforme o identificativo noto
conflittuale. Gli alias di subset/promo sono per formato del set e
numero stampato (Trainer Gallery TG, promo SWSH), non per singola carta.
Nessuna modifica ai dati Pokémon o alle regole di equivalenza esistenti.

Fonte: export locale **già auditato** da `scripts/audit-tcgl-local-cache.py`,
46.384 righe allowlisted e 4.633 quarantene, SHA-256
`16ede331d75ab45ecabbc42c6f3f9667bef55f6849b0dea18644982c67c53a65`.
Il raw export resta esclusivamente locale, non versionato. Nessuna
immagine o testo di gameplay è pubblicato nell'overlay.

```sh
PYTHONDONTWRITEBYTECODE=1 python3 scripts/test-generate-historical-reprint-index.py
PYTHONDONTWRITEBYTECODE=1 python3 scripts/generate-historical-reprint-index.py \
    --local build/TCGLLocalAudit/catalog-only/catalog.json --apply
python3 scripts/generate-catalog-manifests.py
swift test --package-path PokeTrainerLabData --filter MalieReprintIndexTests
```

Risultato: **144 stampe** storiche / 218 varianti del QA con archetype
precedentemente nullo. Per Ultra Ball: 18 stampe distinte già presenti
(12 storiche aggiunte al gruppo; famiglia 0x506ed292); per Ordini del Capo:
13 distinte (7 storiche, famiglia 0xf8c39acd). Il confronto indipendente
Limitless ne elenca rispettivamente 19 e 13; l'eventuale differenza
rimane separata dall'associazione e non è una stampa inventata.
Ulteriori stampe Trainer non qualificate dalla procedura restano fuori.

## Warm database e prestazioni

RecordMappers arricchisce a lettura soltanto il valore nullo di una
stampa esatta qualificata: scope internazionale per Malie già autorizzato,
IT/EN per estensione storica, con controllo provider, categoria,
ID/variant ID, set, numero e deck-limit ID. Le query inverse per
archetipo usano l'indice esistente di deck-limit, soltanto sui nomi
delle famiglie richieste (batch max 400 per query); un filtro finale
per archetype impedisce di aggiungere omonimi non qualificati.
Nessuna scansione all'avvio o migration. L'identità fisica e il valore
persistito rimangono invariati; il nuovo mapper TCGdex usa anche
l'overlay quando una stampa viene sincronizzata dal provider.

Il test include Ultra Ball 30th-128 senza archetipo persistito, così anche
i 263 null già corretti nel bundle dalla precedente bonifica Malie sono
risolti nel database caldo senza modificarlo. Il test in-memory su 22 vere stampe di bundle verifica navigazione
moderna→storica e storica→moderna, query inversa esatta con omonimo
non qualificato e un valore noto conflittuale, copie possedute
immutate e deck-limit Giovanni invariato. Il confronto non modifica
le regole del limite copie di mazzo fra eventuali suffissi
personaggio storici: quella normalizzazione è una questione di
dominio separata, non effettuata da questa correzione.
