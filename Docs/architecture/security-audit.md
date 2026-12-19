# Security & privacy audit (PR #14 quality round)

Static audit only: nothing was compiled or run on device in the authoring
environment. Findings are ordered by severity; "fixed" means code changed
on `feature/deck-variants`, still to verify on Mac/device.

## Fixed

- **High — decklist URL import SSRF + unbounded download.** The fetcher
  downloaded the whole body before checking its size and followed
  redirects anywhere HTTPS. Now `DecklistURLPolicy` (Domain, unit-tested)
  requires HTTPS, default port, no embedded credentials, and rejects
  loopback/private/link-local/reserved IP literals, integer/octal IP
  encodings and local hostnames; every redirect hop is re-validated in
  the redirect delegate before the request; the body is streamed and
  aborted past 512 KB. Residual risk: DNS rebinding (a public hostname
  resolving to a private address) cannot be excluded without address
  pinning; bounded by HTTPS, port 443, timeout and size cap.
- **Medium — backup restore read the whole file before the size cap, and
  shape validation was thin.** Restore now size-checks from file metadata
  first; `decodeBackup` also bounds counts and magnitudes (decks, cards
  per deck, quantities, ownership copies, matches, battle-log length,
  variant entries). Orphaned matches/variants for deleted decks remain
  legitimate history and are not rejected.
- **Medium — corrupted personal-calendar store read as empty, then the
  next save destroyed it.** It now throws `corruptedStore` and preserves
  the unreadable payload.
- **Medium — Gemini payload minimization.** At most 12 recent variants and
  20 most-played matchups leave the device (meta already capped at 10,
  opening actives at 5); archetype/card labels are flattened to one
  bounded line and the language code must be BCP-47-shaped, closing a
  prompt-injection surface from imported labels. The response body is
  streamed with a 2 MB cap. The key still travels only in the
  `x-goog-api-key` header, never in URL/body/logs.
- **Low — Keychain replace was delete-then-add** (a failed add lost the
  only key copy). Now update-in-place, add only when absent. Accessibility
  stays `AfterFirstUnlockThisDeviceOnly`: no iCloud Keychain, no backup
  migration.

## Checked, no change needed

- Logs: error interpolations carry ids/counts/error values, no API key,
  no battle-log text, no deck notes. Gemini transport logs only the error
  type because the underlying error can embed the request.
- Ban-list import is validated and size-bounded by its parser; collection
  CSV quantity is bounded (0...1,000,000) and duplicate headers rejected.
- iCloud sync payloads exclude the API key and catalog data; sync state
  stays on device.

## Known residual risks (declared, not fixed here)

- DNS rebinding for decklist URLs (above).
- A corrupted ban-list/preferences/sync-state value still reads as the
  safe default (empty/off). For sync state that can resurrect deletions
  on the next sync; making it throw needs a protocol change across the
  engine and Settings, left as a follow-up rather than a silent change.
- Backup restore is merge-based and not transactional across repositories:
  a failure mid-restore can leave earlier decks saved. Validation now
  runs fully before any write, which removes the malformed-file case.
