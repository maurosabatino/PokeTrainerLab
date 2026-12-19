# Ban list: fonte valutata e import manuale

## Perché non c'è un fetch automatico

Valutato il 2026-12-17:

- **pokemon.com** (fonte ufficiale, "Pokémon TCG Banned Card List") pubblica la
  lista solo come pagina HTML, senza API né JSON. Uno scraping sarebbe fragile
  (markup non contrattuale) e non è stato implementato.
- **Limitless TCG**: l'API pubblica documentata copre tornei, standings e
  decklist; non espone un endpoint per le carte bandite.
- **TCGDex**: i flag `legal.standard` / `legal.expanded` sono a livello di set
  (era/rotazione) e non codificano i ban delle singole carte; una carta bandita
  in Expanded risulta comunque "legal" dal solo flag di set.

Conclusione: nessuna API stabile e affidabile per la ban list. L'app **non
spedisce nessun ban proprio** (niente liste copiate a memoria o inventate) e
accetta invece un documento JSON fornito dall'utente, validato per intero
prima dell'import. La fonte ufficiale resta da controllare prima di un torneo.

## Schema (versione 1)

Esempio completo: [`ban-list.example.json`](ban-list.example.json) (contiene
solo segnaposto, nessuna carta realmente bandita).

```json
{
  "schemaVersion": 1,
  "source": "Trascrizione manuale della lista ufficiale pokemon.com",
  "updatedAt": "2026-12-17",
  "standard": [],
  "expanded": [
    { "cardName": "Nome Carta", "setAbbreviation": "ROS" },
    { "cardName": "Altra Carta", "deckLimitID": "id-deck-limit" }
  ]
}
```

| Campo | Tipo | Obbligatorio | Regole |
| --- | --- | --- | --- |
| `schemaVersion` | intero | sì | Deve essere `1`. |
| `source` | stringa | no | Provenienza dichiarata dall'utente, max 120 caratteri. Mostrata in Impostazioni, mai considerata verificata. |
| `updatedAt` | stringa | no | Data `AAAA-MM-GG` valida a cui la lista si dichiara aggiornata. |
| `standard` | array di voci | no | Carte bandite in Standard (default: nessuna). |
| `expanded` | array di voci | no | Carte bandite in Expanded (default: nessuna). |

Ogni voce:

| Campo | Tipo | Obbligatorio | Regole |
| --- | --- | --- | --- |
| `cardName` | stringa | sì | Non vuota, max 80 caratteri. Confronto normalizzato (maiuscole/accenti ignorati). |
| `setAbbreviation` | stringa | no | Abbreviazione ufficiale del set (1–10 caratteri alfanumerici o `-`, normalizzata in maiuscolo). Se presente, il ban vale solo per le stampe di quel set; se assente, per ogni stampa con quel nome. |
| `deckLimitID` | stringa | no | Se presente, il matching avviene per identità `deckLimitID` e ha precedenza su nome/abbreviazione. |

## Validazione

`ParseBanListDocumentUseCase` (Domain) è strict di proposito: campi sconosciuti,
tipi sbagliati, duplicati nella stessa lista, lista complessivamente vuota,
più di 500 voci o file oltre 256 KB vengono rifiutati con un errore tipizzato
che indica campo/formato/indice della voce. Niente import parziali: o il
documento valida per intero e sostituisce quello precedente, o non cambia
nulla. Una voce ignorata in silenzio si leggerebbe come "non bandita" nella
validazione dei mazzi, quindi non è un'opzione.

## Persistenza e uso

- Persistenza: `BanListRepository` (protocollo Domain) →
  `UserDefaultsBanListRepository` (un documento JSON + data di import).
  Un valore salvato corrotto si legge come "nessuna lista importata".
- Uso: la legalità tri-state esistente (`ResolveCardFormatLegalityUseCase`)
  riceve la lista del formato richiesto (`FormatBanLists.banList(for:)`);
  Unlimited ignora sempre i ban. I consumatori ricaricano la lista a ogni
  validazione/query, quindi un import in Impostazioni ha effetto immediato
  senza riavvio: validazione mazzo (dettaglio + Home), badge "illegale" nel
  dettaglio mazzo e filtro formato in Search/add-card.
- UI: Impostazioni → "Carte bandite": stato (conteggi per formato, fonte e
  data dichiarate, data di import), importa/sostituisci da file JSON,
  rimuovi con conferma. Errori di validazione mostrati in modo specifico,
  in 6 lingue.

## Limiti dichiarati

- La correttezza del contenuto è responsabilità di chi importa: l'app valida
  la forma, non la verità della lista.
- Il matching per nome+abbreviazione può colpire stampe omonime dello stesso
  set con testo diverso; per precisione usare `deckLimitID` quando noto.
- Nessun aggiornamento automatico: se la lista ufficiale cambia, va
  reimportato un documento aggiornato.
