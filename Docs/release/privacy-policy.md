# Privacy Policy — Poké TrainerLab

> **Uso personale (decisione Mauro, 2026-12-18):** Poké TrainerLab è un'app personale, per il solo uso di Mauro; **non andrà mai su App Store** e non ci sarà gestione di pubblicazione. Questo materiale resta come riferimento opzionale: URL pubblico privacy, email di supporto e metadati store **non sono necessari né bloccanti**. Distribuzione prevista: build personale sul proprio device (Xcode/TestFlight personale/sideload). Le chiavi BYOK (Gemini, CardTrader) sono personali, in Keychain sul device, mai nel repo o in binari condivisi.


> Stato: bozza pronta per la pubblicazione (PR #14, da verificare). App Store
> Connect richiede un **URL pubblico** per questa pagina: va ospitata (per
> esempio GitHub Pages o una pagina statica) e l'URL inserito in App Store
> Connect e, se si vuole, linkato dall'app. Nessun URL è ancora stato scelto:
> non inventarne uno nei metadati. Ultimo aggiornamento del testo: 2026-12-18.
> Contatto sviluppatore: da inserire prima della pubblicazione
> (TODO Mauro: indirizzo email di supporto).

## Italiano

Poké TrainerLab è un'app personale per gestire collezione, mazzi e partite
del Gioco di Carte Collezionabili Pokémon. È progettata per funzionare
**sul dispositivo**: non richiede un account, non contiene pubblicità, non
usa strumenti di analisi o tracciamento e lo sviluppatore non raccoglie
dati personali degli utenti.

### Dati salvati sul dispositivo

Collezione, mazzi, note, partite, profilo e preferenze sono salvati in un
database locale sul dispositivo. Restano lì finché non li elimini tu
(cancellazione dell'app, reset del database in Impostazioni) o li esporti
volontariamente con le funzioni di backup/condivisione, che creano file
sotto il tuo controllo.

### Servizi di rete usati dall'app

- **TCGDex** (`api.tcgdex.net`, `assets.tcgdex.net`): catalogo pubblico di
  carte ed espansioni e relative immagini. Le richieste non contengono
  identificatori personali né dati della tua collezione.
- **Limitless** (`play.limitlesstcg.com`): dati pubblici di tornei e meta
  competitivo. Nessun dato personale viene inviato.
- **PokéAPI** (`pokeapi.co`): dati descrittivi pubblici delle specie
  (nome, genere, descrizione Pokédex, tipi, catena evolutiva, forme),
  richiesti solo quando apri la scheda di una specie nel Pokédex e poi
  conservati in una cache sul dispositivo. Le richieste contengono solo
  il numero Pokédex della specie che stai guardando: nessun dato
  personale, nessuna chiave, nessun dato della tua collezione.
- I link esterni (per esempio RK9) si aprono nel browser e sono soggetti
  alle policy dei rispettivi siti.

Come per qualsiasi richiesta di rete, questi servizi ricevono l'indirizzo IP
del dispositivo; l'app non aggiunge identificatori propri.

### iCloud (opzionale, spento di default)

Se attivi la sincronizzazione iCloud in Impostazioni, i tuoi dati di gioco
(collezione, mazzi, note, partite) vengono salvati nel **tuo** database
privato iCloud tramite CloudKit, accessibile solo con il tuo account Apple.
Lo sviluppatore non ha accesso a quei dati. Con il toggle spento l'app non
effettua nessuna richiesta CloudKit. Puoi disattivare la sincronizzazione
in qualsiasi momento; la gestione dei dati iCloud avviene dalle impostazioni
del tuo account Apple.

### Coaching AI (opzionale, spento di default, chiave tua)

Il coaching AI è disattivato di default. Se lo attivi, usi una **tua chiave
API gratuita** di Google AI Studio: la chiave è salvata solo nel Portachiavi
del dispositivo e non viene mai inviata allo sviluppatore. Prima di ogni
richiesta l'app mostra l'anteprima esatta dei dati e invia solo dopo la tua
conferma: aggregati anonimizzati delle tue partite e del mazzo (nessun nome,
nessun identificatore) verso Google Gemini
(`generativelanguage.googleapis.com`). Sul livello gratuito Google può usare
contenuti e risposte per migliorare i propri prodotti, secondo i termini di
Google. Puoi rimuovere la chiave in qualsiasi momento da Impostazioni.

### CardTrader (opzionale, spento di default, token tuo)

I prezzi CardTrader Zero sono disattivati di default. Se li attivi, incolli
il **tuo JWT CardTrader**: è salvato solo nel Portachiavi del dispositivo
(this-device-only, nessuna sincronizzazione iCloud del Portachiavi) e viene
inviato solo nell'intestazione `Authorization: Bearer` verso
`api.cardtrader.com` per leggere le offerte Zero delle carte che stai
guardando. Non viene mai inviato allo sviluppatore e non finisce in backup,
export, sincronizzazione iCloud dell'app o log. Le corrispondenze
carta–blueprint confermate e la cache delle offerte (dati pubblici di
mercato, con orario di recupero) restano sul dispositivo. Puoi rimuovere
token, corrispondenze e cache in qualsiasi momento da Impostazioni. Come
per qualsiasi richiesta di rete, CardTrader riceve l'indirizzo IP del
dispositivo e, tramite il tuo token, sa che la richiesta proviene dal tuo
account, secondo i termini e la policy di CardTrader.

### Fotocamera e notifiche

Lo scanner usa la fotocamera solo per leggere nome/codice stampati sulle
carte: nessuna foto viene salvata o inviata. Le notifiche di rotazione sono
locali, opzionali e attivate solo da te; nessun server push è coinvolto.

### Minori, diritti, modifiche

L'app non raccoglie consapevolmente dati di minori perché non raccoglie dati
personali. Per i dati sul dispositivo e su iCloud hai il controllo diretto
(eliminazione, export, disattivazione). Questa policy può essere aggiornata
con le nuove versioni dell'app; la data in testa indica l'ultima revisione.

### Disclaimer sulla proprietà intellettuale

Poké TrainerLab è un progetto indipendente e **non è affiliato, approvato o
sponsorizzato da Nintendo, Creatures Inc., GAME FREAK inc. o The Pokémon
Company**. Pokémon, i nomi delle carte e delle espansioni e le immagini delle
carte sono marchi e opere dei rispettivi proprietari, mostrati solo a scopo
informativo e di gestione della propria collezione. Dati e immagini delle
carte provengono da TCGDex; i dati di meta/tornei da Limitless.

---

## English

Poké TrainerLab is a personal app for managing your Pokémon Trading Card
Game collection, decks and matches. It is designed to work **on your
device**: it needs no account, contains no ads, uses no analytics or
tracking, and the developer collects no personal data from users.

### Data stored on your device

Your collection, decks, notes, matches, profile and preferences are stored
in a local database on your device. They stay there until you delete them
(deleting the app, resetting the database in Settings) or voluntarily export
them with the backup/sharing features, which create files under your control.

### Network services the app uses

- **TCGDex** (`api.tcgdex.net`, `assets.tcgdex.net`): public card and set
  catalog and card images. Requests contain no personal identifiers and none
  of your collection data.
- **Limitless** (`play.limitlesstcg.com`): public tournament and competitive
  meta data. No personal data is sent.
- **PokéAPI** (`pokeapi.co`): public descriptive species data (name,
  genus, Pokédex description, types, evolution chain, forms), requested
  only when you open a species page in the Pokédex and then kept in an
  on-device cache. Requests contain only the Pokédex number of the
  species you are viewing: no personal data, no key, none of your
  collection data.
- External links (for example RK9) open in your browser and are subject to
  those sites' own policies.

As with any network request, these services receive your device's IP address;
the app adds no identifiers of its own.

### iCloud (optional, off by default)

If you enable iCloud sync in Settings, your game data (collection, decks,
notes, matches) is stored in **your own** private iCloud database via
CloudKit, accessible only with your Apple account. The developer has no
access to that data. While the toggle is off the app makes no CloudKit
requests at all. You can turn sync off at any time; iCloud data is managed
from your Apple account settings.

### AI coaching (optional, off by default, your own key)

AI coaching is off by default. If you enable it, you use **your own free API
key** from Google AI Studio: the key is stored only in your device Keychain
and is never sent to the developer. Before every request the app shows an
exact preview of the data and sends only after your confirmation:
anonymized aggregates of your matches and deck (no names, no identifiers) to
Google Gemini (`generativelanguage.googleapis.com`). On the free tier Google
may use content and responses to improve its products, under Google's terms.
You can remove the key at any time in Settings.

### CardTrader (optional, off by default, your own token)

CardTrader Zero prices are off by default. If you enable them, you paste
**your own CardTrader JWT**: it is stored only in the device Keychain
(this-device-only, no iCloud Keychain sync) and sent only in the
`Authorization: Bearer` header to `api.cardtrader.com` to read Zero offers
for the cards you are looking at. It is never sent to the developer and
never lands in backups, exports, the app's iCloud sync, or logs. Confirmed
card–blueprint mappings and the offer cache (public market data, with fetch
times) stay on the device. You can remove the token, mappings, and cache at
any time in Settings. As with any network request, CardTrader receives the
device's IP address and, through your token, knows the request comes from
your account, under CardTrader's terms and policy.

### Camera and notifications

The scanner uses the camera only to read the name/code printed on cards: no
photo is saved or sent. Rotation notifications are local, optional and
enabled only by you; no push server is involved.

### Children, your rights, changes

The app does not knowingly collect data from children because it collects no
personal data. You directly control on-device and iCloud data (deletion,
export, turning sync off). This policy may be updated with new app versions;
the date at the top marks the latest revision.

### Intellectual property disclaimer

Poké TrainerLab is an independent project and is **not affiliated with,
endorsed or sponsored by Nintendo, Creatures Inc., GAME FREAK inc. or The
Pokémon Company**. Pokémon, card and set names and card images are trademarks
and works of their respective owners, shown only for information and to
manage your own collection. Card data and images come from TCGDex;
meta/tournament data from Limitless.
