# Testing lab (v1.2)

Entry point: Mazzi → deck → Competizione → Testing lab. Everything is
scoped to the exact selected deck variant; when no variant is resolved,
the UI declares that coverage/diff fall back to the whole deck and the
current list.

## Gauntlet

- Curated opponent archetypes with a target number of games
  (`GauntletTarget`), added manually or seeded from the loaded Limitless
  meta sample (top archetypes by observed share; the share is stored as a
  dated observation and never refreshed silently).
- Coverage (`ComputeGauntletCoverageUseCase`) counts only matches
  recorded with the selected variant. Ordering is descriptive:
  meta share × untested fraction × uncertainty (few games played).
- Quick W/L/T recording from a gauntlet row writes a normal
  `MatchRecord` through `RecordMatchUseCase`, so results land in the
  existing match tracker and per-variant statistics.
- Targets persist locally as UserDefaults JSON
  (`UserDefaultsTestingLabRepository`, key `testingLab.gauntlet.v1`):
  no database migration, not in backup/iCloud sync.

## Diff vs meta

- Sample: largest Limitless events of the last 30 days for the deck
  format (up to 12 events, same sampling as the metagame screen),
  published decklists from standings.
- The diff (`ComputeMetaDeckDiffUseCase`) compares the variant entries
  with the published lists of one chosen archetype: inclusion rate with
  denominator, field-only / variant-only / shared rows, field copy range
  and average. Format, event window, event count, sampled players,
  published-list count and excluded lists are always shown; samples
  under 10 lists are labelled small. Descriptive only, no verdict.
- Matching reduces `deckLimitID` (`decklimit_<type>_<canonical name>`)
  and Limitless English names to the same key. Entries whose id does not
  follow that shape surface as variant-only instead of being dropped.

## AI game review

- Per-match review of a stored PTCG Live battle log on the existing
  Gemini BYOK workspace (opt-in + own key in Keychain, same consent
  contract as deck coaching).
- Minimized payload (`BuildGameReviewPromptUseCase`): player names
  replaced with You/Opponent, no deck/variant name, event, date or
  notes, opening hand not repeated, transcript capped at 12k characters
  with truncation declared in-payload. Log facts and transcript are
  separate sections; the answer is forced into FACTS / INFERENCES /
  TEST NEXT and rendered in separate sections, with unmarked model text
  treated as inference, never as fact.
- An unrecognized log (player names not identifiable, hence not
  redactable) builds no payload and sends nothing.
- The exact payload is previewed verbatim; sending re-checks opt-in and
  key. Saving the answer is opt-in per review (UserDefaults JSON, one
  per match, capped), deletable from the review screen.

## Limits / manual checks (Mac/device)

- Nothing was compiled in the authoring environment (no Swift
  toolchain): build, `make lint`, domain + app tests are the first Mac
  checks. New files are picked up by existing `project.yml` source
  globs; no project change was needed.
- Battle-log parser is still validated on synthetic fixtures: review
  quality on real PTCG Live exports is unverified, and the UI disclaimer
  says so.
- Real-key check: enable coaching, open a match with a log, verify the
  preview contains no player names, send, save, reopen, delete.
- Meta diff depends on Limitless publishing decklists for the sampled
  standings; archetypes without published lists declare a zero sample
  instead of showing a diff.
- Gauntlet targets and saved reviews are local-only (not backup/iCloud).
