# Deck Builder: operazioni su una copia di lavoro

Il dettaglio del mazzo è una consultazione; **Modifica** apre l'editor, con le stesse componenti di griglia/lista, tema e Liquid Glass. La copia di lavoro è rappresentata da `DeckEditingSession` (Domain SPM). Aggiungi carta, quantità, rimozione e sostituzione modificano esclusivamente il draft; **Annulla** lo scarta, **Fine** salva una sola volta tramite `DeckRepository`. Il dettaglio non comunica modifiche non salvate al chiamante. Un conflitto con una modifica già presente nel repository non sovrascrive i dati; un errore di salvataggio mantiene il draft aperto.

## Sostituzione della stampa

`ReplaceDeckPrintingUseCase` è indipendente da SwiftUI e dal repository; sarà riutilizzato dall'editor macOS. Una candidata è una variante reale del catalogo, diversa dall'origine, verificata mediante `DeckPrintingLegality` e lo stesso predicato di equivalenza meccanica delle ristampe. Per le energie base, tipo/nome canonico condiviso. Nessun confronto solo per nome, nessuna correlazione a mano. Il formato e la politica linguistica restano quelli del dominio.

- La lista comprende le ristampe legalmente equivalenti; le copie possedute disponibili sono ordinate per prime. Il filtro **Solo possedute** limita la quantità alle copie libere (possesso della stessa variante meno copie già nel mazzo e prestiti della stessa variante); disattivandolo si può pianificare una stampa non ancora posseduta.
- La sostituzione da N copie è atomica sul valore `Deck` e unisce una riga di destinazione già esistente; il totale del mazzo non aumenta. Gli ID delle righe esistenti sono preservati, così come le righe non risolte dall'importazione. Non modifica possesso, catalogo o dati dei prezzi.
- Se la ristampa ha una chiave diversa per il limite di copie, il limite della destinazione viene verificato sul draft dopo la rimozione delle copie sostituite. Le varianti illegali, non equivalenti, quantità invalide e source non presenti non applicano alcuna modifica.

## Navigazione e architettura

L'editor iOS riusa i componenti PTL, il browser di aggiunta lega/ricerca già presente, e apre la selezione delle stampe con push `navigationDestination`. Il Mac può condividere `DeckEditingSession`, `ReplaceDeckPrintingUseCase` e i repository senza condividere View/coordinator. Non sono necessarie migrazioni DB.

## Verifica riproducibile

```sh
swift test --package-path PokeTrainerLabDomain --filter 'ReplaceDeckPrintingUseCaseTests|DeckEditingSessionTests'
```

I test Domain coprono sostituzione parziale e completa, riga target esistente, copie libere, giapponese/esclusione di carte omonime non equivalenti, quantità invalida e isolamento della copia di lavoro. `DeckBuilderSessionTests` copre le operazioni ViewModel e le scritture al repository; `DeckBuilderFlowUITests` importa un mazzo di prova dal catalogo QA e percorre la modalità di modifica e sostituzione. Non avviare quest'ultimo sul dispositivo personale.

### Risultato QA (24 dicembre 2026)

- 57 test Domain mirati verdi (6 suite); 3 test App Swift Testing verdi in configurazione Debug testable; 54 nuove localizzazioni verificate (9 chiavi × 6 lingue).
- Test UI Release definitivo verde in 72,4 s sul simulatore con catalogo/collezione QA: importate 3 copie di Munkidori SFA 072, filtro possedute/tutte commutato e verificato (ASC visibile), sostituita una copia con la stampa TWM 095 holo posseduta e disponibile. Totale 3 invariato; Annulla ripristina il mazzo, Fine lo salva e la stampa è presente dopo terminazione e riavvio dell'app. Screenshot effettivi verificati: pulsante Glass compatto, tab bar nascosta in modifica e selezione delle stampe, colori del tema PTL.
- Build e test sul simulatore, non installato sul dispositivo personale; branch `feat/deck-builder-session`, PR #18 in review. L'app Mac ha la propria PR #17 e non ha ancora il suo editor desktop.
