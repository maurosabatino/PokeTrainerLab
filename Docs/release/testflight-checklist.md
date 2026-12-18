# TestFlight / release checklist

> **Uso personale (decisione Mauro, 2026-12-18):** Poké TrainerLab è un'app personale, per il solo uso di Mauro; **non andrà mai su App Store** e non ci sarà gestione di pubblicazione. Questo materiale resta come riferimento opzionale: URL pubblico privacy, email di supporto e metadati store **non sono necessari né bloccanti**. Distribuzione prevista: build personale sul proprio device (Xcode/TestFlight personale/sideload). Le chiavi BYOK (Gemini, CardTrader) sono personali, in Keychain sul device, mai nel repo o in binari condivisi.


> Checklist operativa per Mauro su Mac/device/portale Apple. Niente qui è
> stato eseguito dall'ambiente di sviluppo (nessuna toolchain Swift, nessuna
> firma): ogni voce va spuntata sul campo. Nessun costo è imposto da questa
> checklist oltre l'eventuale Apple Developer Program già attivo.

## 0. Prima dell'archive

- [ ] PR #14 mergiata da Mauro (o branch di release equivalente) e working
      tree pulito
- [ ] `make generate` dopo le modifiche a `project.yml`
- [ ] `make lint` — zero warning nuovi; `make test` / Cmd+U verdi
- [ ] Versione coerente: `MARKETING_VERSION 1.0.0`, `CURRENT_PROJECT_VERSION`
      incrementato rispetto all'ultimo upload (build 1 per il primo)
- [ ] App Group `group.com.maurosabatino.poketrainerlab` registrato nel
      portale per App ID app **e** widget; container CloudKit registrato e
      schema Production deployato (vedi `Docs/03 Architecture/iCloud Sync.md`)
- [ ] Icona app presente in tutte le dimensioni richieste (Assets.xcassets)
      e senza trasparenza sul 1024×1024

## 1. Archive e validazione (Xcode)

- [ ] Scheme PokeTrainerLab, destinazione "Any iOS Device (arm64)", Product > Archive
- [ ] Validate App: nessun errore; leggere i warning (entitlements, privacy
      manifest, icone)
- [ ] Privacy report dell'archive: categorie required-reason coerenti con
      `Resources/PrivacyInfo.xcprivacy` (UserDefaults CA92.1+1C8F.1, file
      timestamp C617.1) + manifest GRDB presente; nessuna categoria nuova
      non dichiarata
- [ ] Export compliance: `ITSAppUsesNonExemptEncryption=false` già in
      `Info.plist` (solo HTTPS/Keychain/CloudKit di sistema) — confermare la
      risposta in App Store Connect, vedi `app-store-metadata.md`
- [ ] Distribute > App Store Connect > Upload

## 2. App Store Connect

- [ ] App creata (bundle ID `com.maurosabatino.poketrainerlab`), nome e
      categoria da `app-store-metadata.md`
- [ ] Privacy policy URL pubblico inserito (ospitare `privacy-policy.md`;
      TODO Mauro: hosting + email di supporto)
- [ ] Support URL inserito; metadati IT/EN incollati dalla bozza
- [ ] App Privacy compilata come da bozza (nessun tracking; "Altri dati" per
      coaching AI opt-in, non collegati all'identità)
- [ ] Age rating questionario (atteso 4+)
- [ ] Screenshot caricati secondo `screenshot-plan.md`

## 3. TestFlight interno

- [ ] Build processata e assegnata al gruppo interno; note di test scritte
      (cosa provare: sync catalogo, import mazzo, scanner su device, widget,
      iCloud su due dispositivi, coaching con chiave gratuita reale)
- [ ] Installazione su device reale: primo avvio, onboarding, download
      catalogo in italiano, cambio lingua carta
- [ ] Scanner VisionKit su carte reali (luce scarsa, carte foil, permesso
      negato → fallback manuale)
- [ ] Widget small/medium con App Group reale (snapshot non vuoto)
- [ ] iCloud opt-in: toggle on/off, sync tra due dispositivi, conflitto
      last-writer-wins, toggle off = nessuna richiesta
- [ ] Coaching AI: chiave gratuita reale, anteprima payload, consenso,
      rimozione chiave; errori quota/chiave non valida onesti
- [ ] Accessibilità su device: VoiceOver sulle schermate principali, Dynamic
      Type XXL/accessibility, Reduce Motion, contrasto (vedi
      `Docs/architecture/accessibility.md`)
- [ ] Notifiche rotazione opt-in: permesso, promemoria, disattivazione
- [ ] Backup export/restore round-trip; reset database; modalità aereo
      (offline: collezione/mazzi/partite utilizzabili)

## 4. TestFlight esterno / invio App Store (solo se Mauro decide)

- [ ] Beta App Review: note da `app-store-metadata.md` (nessun account,
      feature opt-in spiegate, disclaimer IP)
- [ ] Gruppo esterno e link pubblico solo dopo test interno pulito
- [ ] Invio revisione App Store: ricontrollare rischi IP (nome, icona,
      screenshot), privacy label, export compliance
- [ ] Dopo l'approvazione: rilascio manuale consigliato per la 1.0.0
