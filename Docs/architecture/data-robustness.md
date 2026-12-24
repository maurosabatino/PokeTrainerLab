# Data Robustness

State as of PR #14 (data-robustness block). Written without a toolchain
or device: the recovery paths are covered by unit tests that must run
on Mauro's Mac before this is called verified.

## User-data JSON archives (decks.json, competition.json)

Both archives go through `ResilientJSONArchive`
(`PokeTrainerLabData/Infrastructure/`). Layout beside each primary file:

- `<name>.json.bak` — copy of the last successfully written envelope,
  refreshed on every save.
- `<name>.json.corrupt-<yyyyMMdd-HHmmss>` — quarantined undecodable
  bytes. Never deleted by the app; successive corruptions get distinct
  names.

Load order: primary → backup (restored as the new primary) → empty
**only** when neither file exists. Consequences, deliberately:

- A corrupt primary with a good backup recovers transparently; the
  corrupt bytes stay quarantined for inspection.
- Corrupt primary **and** backup throws
  `JSONArchiveError.unrecoverableArchive` once, with both files
  quarantined. The next load starts empty and saving works again:
  loud about the loss, never silently empty, never permanently
  bricked. (Before this block, one corrupt byte made every read and
  write throw forever, because save loads first.)
- A file declaring a future schema version throws
  `unsupportedVersion` and is left byte-for-byte untouched — it may
  belong to a newer build.
- IO errors other than "file missing" throw; a permission problem is
  never mistaken for an empty archive.
- If writing the `.bak` fails after the primary succeeded, the error
  propagates: a stale backup is never silent, and retrying the save
  is idempotent.

The expansion-metadata cache is not user data: a corrupt cache file is
deleted and recomputed, as before.

## Pre-migration database backup

`AppDatabase.onDisk` runs `DatabasePreMigrationBackup` before the
migrator. When the applied migrations are behind
`AppDatabase.migrationIdentifiers`, a consistent copy (SQLite online
backup, WAL-safe) is written to `Backups/` beside the database:
`pre-migration-<from>-to-<to>-<timestamp>.sqlite`, newest 3 kept.
Fresh installs and up-to-date databases take no backup. If the backup
cannot be written, opening the database throws instead of migrating
unprotected (fail closed).

There is no automatic restore: rolling back automatically could
silently discard data written after the backup. Manual restore, with
the app closed: replace `poketrainerlab.sqlite` (and delete any
`-wal`/`-shm` sidecars) with the chosen file from `Backups/`, then
relaunch — the migrator will run again from that schema version.

## Corrupt database quarantine and recovery

`AppDatabase.onDisk` no longer crashes launch on a corrupt file. If the
strict open (pre-migration backup + pool + migrator) fails, readability
is probed with `PRAGMA quick_check`: a **readable** database is never
quarantined — migration, backup-write, permission, or disk-full
failures rethrow with the file exactly as found, and the dependency
container falls back to an in-memory database for that launch. A
provably corrupt database first loses only its `-wal`/`-shm`/`-journal`
sidecars to `Quarantine/` beside the database and retries (the main
file often still holds every checkpointed row); if it is still corrupt,
main file and sidecars are quarantined — moved, never deleted — and a
fresh database is created. The recovery is reported as
`AppDatabase.recovery`; for that launch ownership sync is unavailable,
so the empty recreated database cannot tombstone the cloud ownership
records. Quarantined files are kept for manual inspection and are not
pruned automatically.

## Import/export hardening

- Backup restore (`BackupSerializer.decodeBackup`) now caps input at
  32 MiB and rejects duplicate deck IDs, duplicate notes per deck and
  duplicate assessment IDs, on top of the existing ownership/match/
  variant checks. Nothing is applied when validation fails.
- Collection CSV export quotes fields containing `\r` as well as
  `,`, `"` and `\n`; the importer normalises `\r` to a newline, so an
  unquoted carriage return used to split the record on re-import.
- Deterministic fuzz tests (`ImportFuzzTests`, plus backup mutations
  in `BackupExportTests`) mutate valid CSV / ban-list JSON /
  decklist / backup JSON inputs from fixed seeds and assert the
  parsers either throw a typed error or return bounded, valid data.
  Pathological sizes (huge quantities, `1e30` schema version, deep
  nesting) are covered explicitly.

## Not done / still open

- No UI surface yet for "recovered from backup" or quarantined files;
  recovery is transparent and the unrecoverable case surfaces through
  the existing generic error messages. A Settings row listing
  quarantined files and pre-migration backups is the natural follow-up.
- `.bak` copies live in the same directory as the primary: they
  protect against corruption and truncated writes, not against loss
  of the whole app container. The exported backup JSON remains the
  off-device copy.
- Pre-migration backups are not pruned by age, only by count (3).
