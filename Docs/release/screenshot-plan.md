# Screenshot plan — App Store / TestFlight

> **Uso personale (decisione Mauro, 2026-12-18):** Poké TrainerLab è un'app personale, per il solo uso di Mauro; **non andrà mai su App Store** e non ci sarà gestione di pubblicazione. Questo materiale resta come riferimento opzionale: URL pubblico privacy, email di supporto e metadati store **non sono necessari né bloccanti**. Distribuzione prevista: build personale sul proprio device (Xcode/TestFlight personale/sideload). Le chiavi BYOK (Gemini, CardTrader) sono personali, in Keychain sul device, mai nel repo o in binari condivisi.


> Piano, nessuno screenshot è stato prodotto (serve Mac/simulatore o device).
> Da eseguire dopo che build, firma e dati demo sono verificati su Mac.

## Requisiti Apple (da ricontrollare in App Store Connect al momento dell'invio)

- Obbligatori: iPhone 6,9" (1320×2868) — copre le classi iPhone minori se non
  si caricano set separati. iPad solo se l'app dichiara supporto iPad
  (verificare `TARGETED_DEVICE_FAMILY` nel progetto generato: oggi l'app è
  pensata iPhone, orientamento solo portrait in `Info.plist`).
- Da 1 a 10 screenshot per lingua/localizzazione; PNG/JPG, niente trasparenza.
- Localizzazioni previste: it (primaria) ed en-US; le altre 4 lingue dell'app
  (de/es/fr/pt) possono riusare il set inglese finché non si localizzano i
  metadati.

## Set proposto (6 schermate, ordine = priorità in pagina)

| # | Schermata | Contenuto demo | Messaggio (caption opzionale) |
|---|---|---|---|
| 1 | Home | Mazzo attivo, record reale, prossima lega se presente | "La tua lega, a colpo d'occhio" / "Your league night at a glance" |
| 2 | Collezione / espansione | Griglia carte con possesso e badge "nei mazzi" | "Sai cosa possiedi, carta per carta" |
| 3 | Dettaglio mazzo | Gap analysis: copie mancanti evidenziate | "Scopri cosa manca al tuo mazzo" |
| 4 | Partite / statistiche variante | Record per variante + matchup | "Statistiche per ogni versione del mazzo" |
| 5 | Meta Limitless | Archetype e liste torneo | "Il meta competitivo, in tasca" |
| 6 | Pokédex o scanner | Specie con stampe / scanner su carta reale (device) | "Dal Pokédex alla collezione" |

Regole contenuto:
- Dati demo realistici ma **non personali**: mazzi/collezione di esempio
  creati apposta, nessun nome di persone reali, nessuna chiave API visibile,
  nessun dato iCloud reale.
- Tema "Studio pulito" chiaro per coerenza; una schermata dark è opzionale
  (es. #4) solo se il set resta coerente.
- Niente artwork ufficiale aggiunto in post-produzione: solo ciò che l'app
  mostra (immagini carta da TCGDex). Niente loghi Pokémon/Nintendo nelle
  caption; niente claim di ufficialità.
- Caption, se usate: testo grande, contrasto AA sul fondo, stessa lingua dei
  metadati; verificare che non coprano UI rilevante.

## Procedura su Mac (checklist)

- [ ] `make generate`, build su simulatore iPhone 6,9" (es. iPhone 16/17 Pro Max)
- [ ] Profilo demo pulito: sync catalogo completata, collezione/mazzi demo
      importati, coaching AI spento, iCloud spento
- [ ] Status bar pulita (simulatore: ora 9:41, batteria piena) — `xcrun simctl status_bar`
- [ ] Cattura it + en (cambiare lingua app/sistema), tema chiaro
- [ ] Controllo visivo: niente troncamenti, niente dati personali, Dynamic
      Type default
- [ ] (Opzionale) App Preview video 15–30 s: import mazzo → gap → partita registrata
- [ ] Caricamento in App Store Connect e anteprima pagina prodotto
