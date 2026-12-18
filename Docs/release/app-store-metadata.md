# App Store metadata — bozza IT/EN

> **Uso personale (decisione Mauro, 2026-12-18):** Poké TrainerLab è un'app personale, per il solo uso di Mauro; **non andrà mai su App Store** e non ci sarà gestione di pubblicazione. Questo materiale resta come riferimento opzionale: URL pubblico privacy, email di supporto e metadati store **non sono necessari né bloccanti**. Distribuzione prevista: build personale sul proprio device (Xcode/TestFlight personale/sideload). Le chiavi BYOK (Gemini, CardTrader) sono personali, in Keychain sul device, mai nel repo o in binari condivisi.


> Bozza per App Store Connect (PR #14, da verificare su Mac/device prima
> dell'invio). Nessun URL è ancora stato scelto: privacy policy, supporto e
> marketing sono **TODO Mauro** — non inserire URL inventati. Versione di
> riferimento: `MARKETING_VERSION 1.0.0`, build `1` (vedi `project.yml`;
> incrementare `CURRENT_PROJECT_VERSION` a ogni upload TestFlight/App Store).
> Limiti Apple: nome 30 caratteri, sottotitolo 30, testo promozionale 170,
> descrizione 4000, parole chiave 100, novità 4000.

## Campi comuni

| Campo | Valore proposto | Note |
|---|---|---|
| Nome | Poké TrainerLab | 15 caratteri. Rischio IP: contiene "Poké"; vedi disclaimer e note revisione. Alternativa se Apple/The Pokémon Company obiettano: rinominare (decisione Mauro). |
| Categoria primaria | Utility | Alternativa: Giochi > Carte. Utility è più onesta: è uno strumento di gestione, non un gioco. |
| Categoria secondaria | Giochi > Carte | Opzionale. |
| Età | 4+ | Nessun contenuto sensibile, nessun acquisto in-app, nessun gioco d'azzardo simulato. Da confermare nel questionario App Store Connect. |
| Prezzo | Gratuita, nessun IAP | Il coaching AI usa la chiave gratuita dell'utente (BYOK): nessun costo imposto. |
| Privacy policy URL | TODO Mauro | Ospitare `Docs/release/privacy-policy.md` (GitHub Pages o pagina statica). Obbligatorio per l'invio. |
| Support URL | TODO Mauro | Obbligatorio. Può essere la stessa pagina statica o una pagina GitHub. |
| Marketing URL | TODO (opzionale) | — |
| Copyright | © 2026 Mauro Sabatino | Verificare nome/forma desiderata. |

## Privacy label (App Privacy in App Store Connect)

Coerenti con `Resources/PrivacyInfo.xcprivacy` e con il codice al 2026-12-17:

- **Tracking**: No. Nessuna analytics, nessun SDK pubblicitario/di tracking.
- **Dati raccolti dallo sviluppatore**: nessuno per le funzioni base.
  - TCGDex/Limitless: richieste di catalogo/meta pubblico senza
    identificatori; non sono dati dell'utente raccolti dallo sviluppatore.
  - iCloud/CloudKit: database **privato** dell'utente, sviluppatore senza
    accesso → non "raccolto dallo sviluppatore" secondo le definizioni Apple.
  - Coaching AI opt-in BYOK: aggregati anonimizzati inviati a Google Gemini
    solo dopo anteprima e consenso per singola richiesta, con la chiave
    dell'utente. Nel manifest è dichiarato `OtherDataTypes`, scopo App
    Functionality, non collegato all'identità, nessun tracking. In App
    Store Connect dichiarare coerentemente: "Altri dati" → funzionalità
    dell'app, non collegati all'identità, nessun tracking. Da ricontrollare
    con il privacy report di Xcode al primo archive.
- **Required-reason API** (manifest): UserDefaults `CA92.1` + `1C8F.1`
  (App Group condiviso con il widget), file timestamp `C617.1` (cache
  immagini nel container). GRDB porta il proprio manifest: verificare nel
  privacy report che non emergano altre categorie.

## Export compliance

`ITSAppUsesNonExemptEncryption = false` in `Resources/Info.plist`: l'app usa
solo crittografia standard di sistema (HTTPS/TLS verso TCGDex, Limitless e
Gemini; Portachiavi iOS per la chiave API dell'utente; CloudKit). Nessun
algoritmo proprietario e nessuna crittografia oltre quella esente. Se in
futuro si aggiunge crittografia non esente, aggiornare chiave e dichiarazioni
in App Store Connect.

## Italiano (it)

- **Sottotitolo** (30): `Collezione, mazzi e partite` (27)
- **Testo promozionale** (170): `Gestisci collezione e mazzi del GCC Pokémon, scopri cosa ti manca per giocare e segui le tue partite. Tutto sul dispositivo, senza account e senza pubblicità.` (158)
- **Parole chiave** (100): `pokemon,tcg,carte,collezione,mazzi,deck,tornei,meta,partite,pokedex,scanner,competitivo` (90)
- **Descrizione**:

```text
Poké TrainerLab è il compagno di lega per chi gioca al Gioco di Carte
Collezionabili Pokémon: sai sempre cosa possiedi, cosa ti manca per un mazzo
e come stanno andando le tue partite.

COLLEZIONE
- Catalogo completo di espansioni e carte, con ricerca per nome, mossa,
  abilità e set
- Possesso per variante, completezza delle espansioni, badge di rilevanza
  competitiva ("nei mazzi")
- Scanner fotocamera per aggiungere carte leggendo codice e numero stampati
- Pokédex con le specie presenti nel catalogo e le loro stampe

MAZZI
- Importa decklist da testo o URL, con validazione del formato e legalità
- Analisi dei gap: quante copie ti mancano, lista della spesa esportabile
- Varianti di mazzo con statistiche separate per versione

PARTITE E META
- Tracker partite con statistiche per mazzo e variante, matchup e storico
- Import del Battle Log di Pokémon TCG Live con anteprima di conferma
- Meta competitivo da Limitless: archetype, liste e tornei

PRIVACY PRIMA DI TUTTO
- Nessun account, nessuna pubblicità, nessun tracciamento
- Dati sul dispositivo; sincronizzazione iCloud opzionale nel tuo database
  privato
- Coaching AI opzionale con la tua chiave gratuita Google AI Studio: vedi
  sempre l'anteprima dei dati prima dell'invio

Poké TrainerLab è un progetto indipendente, non affiliato, approvato o
sponsorizzato da Nintendo, Creatures Inc., GAME FREAK inc. o The Pokémon
Company. Dati e immagini delle carte da TCGDex; dati di meta da Limitless.
```

- **Novità (1.0.0)**: `Prima versione: collezione con scanner e Pokédex, mazzi con varianti e analisi dei gap, tracker partite con import Battle Log, meta Limitless, widget, iCloud opzionale e coaching AI con la tua chiave gratuita.`

## English (en-US)

- **Subtitle** (30): `Collection, decks & matches` (27)
- **Promotional text** (170): `Manage your Pokémon TCG collection and decks, see what you are missing to play, and track your matches. Everything on device, no account, no ads.` (144)
- **Keywords** (100): `pokemon,tcg,cards,collection,decks,decklist,tournaments,meta,matches,pokedex,scanner,competitive` (97)
- **Description**:

```text
Poké TrainerLab is the league-night companion for Pokémon Trading Card Game
players: always know what you own, what your deck is missing, and how your
matches are going.

COLLECTION
- Full set and card catalog, searchable by name, attack, ability and set
- Ownership per variant, set completion, competitive-relevance badges
  ("in decks")
- Camera scanner to add cards by reading the printed set code and number
- Pokédex with the species in the catalog and all their printings

DECKS
- Import decklists from text or URL, with format and legality validation
- Gap analysis: how many copies you are missing, exportable shopping list
- Deck variants with separate statistics per version

MATCHES AND META
- Match tracker with per-deck and per-variant statistics, matchups, history
- Pokémon TCG Live Battle Log import with a confirmation preview
- Competitive meta from Limitless: archetypes, lists and tournaments

PRIVACY FIRST
- No account, no ads, no tracking
- Data on your device; optional iCloud sync into your own private database
- Optional AI coaching with your own free Google AI Studio key: you always
  see a preview of the data before anything is sent

Poké TrainerLab is an independent project, not affiliated with, endorsed or
sponsored by Nintendo, Creatures Inc., GAME FREAK inc. or The Pokémon
Company. Card data and images from TCGDex; meta data from Limitless.
```

- **What's new (1.0.0)**: `First release: collection with scanner and Pokédex, decks with variants and gap analysis, match tracker with Battle Log import, Limitless meta, widget, optional iCloud and AI coaching with your own free key.`

## Note per la revisione App Store (App Review notes, bozza EN)

```text
Poké TrainerLab is an unofficial, independent collection/deck manager for
Pokémon TCG players. It is not affiliated with Nintendo, Creatures Inc.,
GAME FREAK inc. or The Pokémon Company; a disclaimer is shown in Settings >
Legal and in the description. Card names/images are shown only to manage the
user's own collection; catalog data comes from the public TCGDex API and
tournament meta from Limitless.

No account is required and no demo credentials are needed: on first launch
the app downloads the public card catalog, then all features work on device.
Optional features, off by default:
- iCloud sync (user's private CloudKit database).
- AI coaching: bring-your-own free Google AI Studio key, stored in the
  device Keychain; anonymized match aggregates are sent to Google Gemini
  only after an in-app preview and per-request consent. Without a key the
  feature stays off and the rest of the app is fully usable.
- Camera scanner reads the set code/number printed on a card; no photo is
  saved or sent. On devices without scanner support it falls back to manual
  search.
```

Rischi di revisione da conoscere (decisione Mauro, nessun costo automatico):
nome/icona/screenshot con IP Pokémon possono attirare obiezioni (guideline
4.1/5.2); la descrizione non deve suggerire ufficialità; evitare artwork
ufficiale negli screenshot oltre le immagini carta mostrate dall'app stessa.
