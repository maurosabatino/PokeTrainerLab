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
