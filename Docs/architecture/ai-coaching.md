# AI coaching (v0.6) — bring your own free key

Coaching is **opt-in, off by default**, and runs on a key the user creates
themselves in Google AI Studio (Gemini free tier). The app ships no key
and no provider account: there is no cost to the developer, and no charge
to the user while they stay within their key's free tier. If a user
configures a paid model or exceeds the free tier, any charges are on
their own Google account — Settings says so next to the model field.

## Default model (verified 2026-12-17)

`gemini-3.5-flash-lite`. Google's Gemini API pricing page (readings of
2026-12-04/06/11) lists it as free-tier; it is also where deprecated
`gemini-2.5-flash` requests auto-route since 2026-12-01, and its daily
free quota is far larger than the Flash models' (which is why it, not
`gemini-3.6-flash`/`gemini-3.8-flash`, is the default; both are offered
as suggestions). Free-tier availability, limits, and deprecations are
Google's to change without notice — the official rate-limits page says
specified limits are not guaranteed and points to AI Studio for a
project's live limits — so the model ID is a user-editable Settings
field, and quota/model errors tell the user to check AI Studio.

Sources: <https://ai.google.dev/gemini-api/docs/rate-limits> (official,
crawled 2026-12-17), Gemini API reference `POST
/v1beta/models/{model}:generateContent` (official AI Studio docs,
checked 2026-12-17), pricing-page readings cited above.

## Architecture

- Domain (`Models/AI`, `UseCases/AI`): typed `AICoachingProvider`
  protocol (no closure-parameterized logic — a future free provider is a
  new conformance), `AICoachingPreferences` (opt-in + model, **no key**),
  `APIKeyStoring`, anonymized `CoachingSnapshot`, deterministic
  snapshot/prompt builders.
- Data (`Infrastructure/AI/GeminiCoachingProvider`): HTTPS to
  `generativelanguage.googleapis.com/v1beta`, key only in the
  `x-goog-api-key` header (never URL/log/error), no sampling parameters
  (newer Gemini models deprecate them), thought parts filtered, typed
  errors including HTTP 429 with Google's retry hint. Connection test
  reads the model resource instead of generating, so it consumes no
  generation quota.
- App: `KeychainAPIKeyStore` (generic password,
  `AfterFirstUnlockThisDeviceOnly` — no iCloud Keychain, no backup
  migration), preferences in UserDefaults, Settings section (opt-in,
  paste key, AI Studio instructions/link, model, test, remove), and a
  coaching screen per deck (Competizione → Coaching AI).

## Privacy contract

- The key exists only in this device's Keychain and in memory during a
  request. It is never in UserDefaults, backups, the iCloud sync
  payload, logs, or error messages, and removing it in Settings deletes
  the only copy the app holds.
- A request is sent only after the user previews the **exact** payload
  text and taps "Invia a Google Gemini" for that single request. Opt-in
  and key presence are re-checked at send time.
- The payload is aggregated and anonymized: overall/variant records
  (variants labeled "Variant 1…", card changes as `deckLimitID` deltas),
  going-first/second splits, matchup records + the user's assessments,
  consistency aggregates with denominators, and optionally the public
  metagame sample. No deck/variant names, notes, opponent names, dates,
  event names, or raw battle logs.
- On the free tier, Google's terms allow submitted content and
  responses to be used to improve its products (possibly with human
  review). Settings declares this before the user enables anything;
  users who do not accept it should leave coaching off.
- The result is shown once and not persisted.

## Limits and manual checks (Mac/device)

- Nothing here was compiled in the authoring environment (no Swift
  toolchain): build, `make lint`, and package + app tests are the first
  Mac checks. New files are picked up by the existing `project.yml`
  source globs; no project change was needed.
- Real-key check on device: create a free AI Studio key, save it, run
  "Prova connessione", generate one coaching answer, then remove the
  key and confirm coaching stops. Also verify a wrong key and an
  unknown model ID produce their distinct messages.
- App Store privacy labels / `PrivacyInfo.xcprivacy`: coaching sends
  user-directed aggregated gameplay data to Google only after consent;
  the manifest now declares that collected-data type — confirm the
  declaration and the store labels at archive time.
