# Accessibilità — audit statico e regole

> Audit statico del 2026-12-17 (PR #14): lettura del codice e calcolo dei
> rapporti di contrasto dai token, **nessuna verifica su device/simulatore**
> (ambiente senza toolchain Swift). Le voci "da verificare" richiedono
> VoiceOver e Dynamic Type reali su Mac/device prima di dichiararle chiuse.

## Stato per area

### VoiceOver (label e ordine)

Già presenti prima dell'audit: tab bar flottante (label + trait selected),
pulsanti scanner/diagnostica/filtri in toolbar, thumbnail carta e slot
(label composte, trait selected), contatore copie +/-, chip (trait
selected), righe mazzo ed espansione combinate, hero Home combinato con
artwork decorativo nascosto.

Fix di questo audit:
- Etichetta filtri Ricerca localizzata in 6 lingue (era italiano hardcoded:
  `search.accessibility.filters[_active]`).
- Riga specie Pokédex combinata in un unico elemento (nome, stampe,
  possesso) invece di fermate separate.
- Ingresso lista della spesa in Mazzi combinato come le righe mazzo;
  chevron decorativi nascosti dall'ordine VoiceOver.
- Sezione Legale in Impostazioni con righe native `Label` + `NavigationLink`.

Da verificare su device: ordine di lettura completo di Home (hero, azioni
rapide, sezioni), Dettaglio carta (prezzi, legalità, possesso), editor
partita e Battle Log; annunci per feedback transitori (toast "copiato" non
annunciato a VoiceOver: valutare `AccessibilityNotification.Announcement`).

### Dynamic Type (fino ad accessibility XXL/XXXL)

Già presenti: hero Home nasconde l'artwork a dimensioni accessibility,
azioni rapide Home impilate verticalmente, badge con `fixedSize` verticale,
chip con `minHeight 44`.

Fix di questo audit:
- Tab bar flottante: a dimensioni accessibility label `.caption` su due
  righe e altezza minima 64 invece di `caption2` che si restringe.
- Picker formato competitivo in Impostazioni: da segmented (tronca a XXL) a
  menu a dimensioni accessibility; rimosso `fixedSize()`.
- Badge conteggio filtri Ricerca: `minWidth/minHeight` invece di frame
  fisso 16×16, cresce con il testo.

Rischi residui da verificare a XXL su simulatore: righe con frame icona
fissi (tile 46×56 in Mazzi/Home: solo icona, atteso ok), `SearchResultRowView`
con font fisso 16 semibold (non scala: valutare `.headline`), tabelle
statistiche competizione e grafici, scanner (overlay VisionKit di sistema).

### Contrasto (WCAG AA, calcolato dai token)

`PTLDesignTokenTests` verifica ≥ 4.5:1 per le coppie testo/sfondo di tutti
i temi in chiaro e scuro; questo audit ha aggiunto le coppie trovate nei
call site reali (accent come testo/tint su background e surface,
textSecondary su accentSoft, accentText/successText/warning/danger su
surface e background). Tre valori sotto soglia corretti scurendo i token
chiari (variazione visiva minima, da confermare a occhio su Mac):

| Token | Prima | Dopo | Coppia critica | Prima → dopo |
|---|---|---|---|---|
| Studio `accent` | `#4C6FBF` | `#486AB8` | accent su background | 4.48 → 4.81 |
| Studio `textSecondary` | `#5B6B82` | `#55657D` | textSecondary su accentSoft | 4.32 → 4.71 |
| Album `textSecondary` | `#54677F` | `#4F6179` | textSecondary su accentSoft | 4.48 → 4.89 |

Inoltre il badge "Reg. <marca>" nel dettaglio carta usava `accent` su
`accentSoft` (~3.9:1): ora usa `accentText`, la variante pensata per il
testo su fondo soft. Il token `border` resta volutamente tenue (~1.3:1):
è un divisore decorativo, mai l'unico indicatore di stato o interattività
(selezione e focus hanno anche riempimento/trait); non usarlo come unico
segnale. Colori energia e iridescenza foil sono decorativi/semantici di
gioco, mai testo.

### Reduce Motion

Già presenti: anello di progresso (`PTLProgressRing`), hero Home.
Fix di questo audit:
- Carta a schermo intero: con Reduce Motion niente tilt da CoreMotion,
  niente shimmer foil animato, niente spring di ritorno dal drag; lo zoom
  pinch resta perché guidato dall'utente.
- Feedback "copiato" (dettaglio mazzo, lista della spesa): transizione solo
  opacità e nessuna animazione con Reduce Motion.

Da verificare: transizioni di navigazione di sistema (già rispettate da
iOS), eventuali animazioni in grafici/statistiche.

### Haptics (coerenza)

Schema adottato, solo `sensoryFeedback` dichiarativo (niente generatori
UIKit sparsi): `.selection` per cambi di selezione (tab, chip, tema in
Impostazioni, slot collezione), `.impact(weight: .light)` per il contatore
copie, `.success` per azioni completate con feedback visivo (copia
decklist/lista della spesa, aggiunto in questo audit insieme al tab e ai
chip). Nessun haptic per errori di validazione finché non c'è un pattern
unico di presentazione errori; da valutare su device l'intensità percepita
e che i chip non vibrino a raffica quando i filtri si resettano in blocco.

## Checklist di verifica su Mac/device

- [ ] VoiceOver: giro completo Home → Collezione → espansione → dettaglio
      carta → Mazzi → dettaglio → partite → Pokédex → Ricerca → Impostazioni
- [ ] Dynamic Type XXL e AX5 sulle stesse schermate: niente troncamenti
      critici, tab bar leggibile, picker formato in menu
- [ ] Reduce Motion on: carta fullscreen statica, toast senza scala
- [ ] Contrasto: temi Studio/Album/Arena chiaro/scuro a occhio dopo lo
      scurimento dei tre token; `make test` per i rapporti calcolati
- [ ] Haptics su device: tab, chip, copia, contatore copie
- [ ] Accessibility Inspector (Xcode): audit automatico sulle schermate
      principali e confronto con questo documento
