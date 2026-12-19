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

## Round 2 (2026-12-19, head b2f86b0)

Static audit of BYOK keys, network, images, imports, backup, QR/OCR,
iCloud, logging, crash and concurrency surfaces. Fixed in code (Mac
compile/tests still pending):

- **Credential redirect leak closed**: fixed-host API clients now use
  ephemeral sessions with same-host HTTPS redirect policy, so the Gemini
  `x-goog-api-key` header and CardTrader bearer token are never replayed
  cross-host. Decklist URLs keep cross-host HTTPS with per-hop policy
  revalidation. Resource timeouts bound slow-drip responses.
- **Bounded streaming downloads everywhere**: central
  `BoundedHTTPDownload` caps catalog/pricing (32 MB), CardTrader (16 MB),
  PokeAPI (4 MB), Limitless (8 MB), Gemini (2 MB) and decklists (512 KB)
  during streaming, not after materializing the body. Images cap at
  12 MB per file with source pixel-dimension limits before decode.
- **SSRF policy hardening**: trailing-dot hosts, numeric shorthand and
  expanded/mapped/NAT64 IPv6 forms are parsed and rejected when
  non-public. DNS rebinding remains the declared residual.
- **Import crash class closed**: deck text caps (100k chars, 500 lines,
  quantity 1...60, field lengths), saturating arithmetic in validation/
  gap/edit/export, battle-log 500k cap with single parse, OCR
  downsample/orientation/generation guard, QR newline/control injection
  rejected, backup unresolved quantities and duplicate DeckCard ids
  validated.
- **iCloud poisoning closed**: unavailable/suspect repository kinds no
  longer create tombstones from local absence; envelopes are validated
  before merge (payload id, quantities, lengths, future-timestamp clamp),
  invalid records are isolated instead of blocking or being overwritten,
  orphan notes are non-fatal, opt-out generation aborts in-flight sync,
  and state-save failures propagate.
- **Database recovery**: corrupt SQLite is quarantined (never deleted)
  and recreated; readable databases are never quarantined on migration
  or permission errors. No precondition crash loop on disk failure.
- **Privacy/hygiene**: os_log messages are private by default, CSV
  formula injection is escaped, secret inputs clear on disappear/toggle
  and are length-capped, retry delays are clamped, CardTrader throttle
  reserves slots before sleeping.

Declared residuals: DNS rebinding; image hosts from a compromised
catalog are HTTPS/cap-bound but not allowlisted; backup restore remains
merge-based without pre-restore snapshot/confirmation; personal
tournaments are not in backup/iCloud; sync journal/atomicity across
apply-push-state is improved by validation/generation/save errors but
not fully transactional; quarantine has no UI or pruning yet.
