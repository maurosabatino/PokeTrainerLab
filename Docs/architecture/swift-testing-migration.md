# Swift Testing migration

The existing XCTest coverage is migrated to native Swift Testing macros and suites, without changing production code. XCTest-specific performance measurements and UI automation are retained where appropriate. New unit tests can coexist with XCTest in the same targets.

## Reproducible conversion

`scripts/migrate-swift-testing.swift` uses the SwiftSyntax/SwiftParser modules shipped with the active Xcode toolchain. Compile it inside the ignored build directory and pass explicit, clean XCTest file paths. It refuses known lifecycle/performance/UI forms; manual cases are reviewed separately.

```sh
mkdir -p build/SwiftTestingMigration
HOST="$(xcode-select -p)/Toolchains/XcodeDefault.xctoolchain/usr/lib/swift/host"
xcrun swiftc -I "$HOST" -L "$HOST" -Xlinker -rpath -Xlinker "$HOST" \
  scripts/migrate-swift-testing.swift -o build/SwiftTestingMigration/migrate
# Pass explicit source paths to the converter, then review and compile the diff.
```

Suites initially use `.serialized` to retain the serial lifecycle within each suite. Run package tests with `swift test --package-path <package> --no-parallel` when validating equivalence with the previous serial XCTest run. Native parallel execution requires isolation of shared fixtures. Absolute floating-point tolerance remains explicit; no assertions are dropped to reach green status.

## Domain verification (2026-12-23)

68 existing files migrated. Four native XCTest performance tests passed. 480 Swift Testing cases ran (including the owner's independently authored policy test): 473 passed and seven failed. All seven failures reproduced against the exact prior XCTest versions of the four affected files:

- `DecklistURLPolicyTests.testIPv6MappedExpandedAndEmbeddingFormsAreRejected`
- `ExportDeckUseCaseTests.test_extremeQuantities_saturateSectionAndTotal`
- `JapaneseSetNamesTests.test_japaneseSetWithoutBranding_getsSeriesLogoOnly`
- `OwnershipUseCaseTests.test_buildExpansionOwnershipSummary_countsSlotsAndVariants`
- `OwnershipUseCaseTests.test_brandingCandidates_deriveEnglishLogoFromSymbol`
- `OwnershipUseCaseTests.test_brandingCandidates_trainerGalleryInheritsParentLogo`
- `OwnershipUseCaseTests.test_brandingCandidates_completeSetGetsNoPNGOrParentTail`

These existing failures are retained and should be investigated independently; this migration does not weaken the coverage or silently change their expected values. Owner edits to `DeckLanguagePolicy.swift` and `DeckLanguagePolicyTests.swift` are excluded from migration commits.

## DesignSystem verification

All 48 Swift Testing cases passed in a Release build on the iPhone 17 Pro QA simulator (iOS 27.2). The nested optional unwrapping was split into two `#require` calls to preserve both checks. ASEF: 12/12 passed on macOS.

## Data and CLI verification

All 253 existing test functions preserved and executed: 235 Data and 18 CLI. CLI passed all 18; Data had 13 failing tests and 17 recorded issues. The ten affected suites were rerun with their exact original XCTest source: 102 tests executed, same 17 failures (including both 60-second URLProtocol redirect timeouts). No new failure was introduced by conversion. In particular these failures include repository projections/identity, collection import idempotence/rollback, pre-migration backup filename, catalog sync, mapper foil/artwork, and sync timestamp clamping. The migrated Data suite excluding the already-verified BoundedHTTPDownloadTests was rerun after formatting: same 15 issues.

Lifecycle migration uses `init`/`deinit` for isolated test fixtures and explicit cleanup for temporary database directories; URLProtocol fixtures remain serialized. Domain, Data, CLI, DesignSystem and ASEF all compile with their native test entry points.

## iOS application verification

The standard Debug unit-test scheme successfully built and ran on the dedicated iPhone 17 Pro QA simulator: 245 total cases, 242 passed, two failed, one skipped. All eight issues in the two failed tests were reproduced with the exact original XCTest versions:

- `BackupExportTests.test_restoreMergesOwnershipAndCompetitionWithoutDuplicatingMatches` (timestamp equality)
- `CardBrowsingViewModelTests.test_cardDetail_languageSelectorDefaultsAndLegacyHoloOwnershipMerges` (alias ownership behavior)

The `DeckImportViewModel.State.resolved` test pattern was updated to match its current four associated values, with the original deck assertions intact. The marketplace selection uses an explicit `MarketplaceCatalog.japanese` rather than an ambiguous shorthand; actor-isolated and mutating values are evaluated before Swift Testing's macro captures them. These are test-only changes. The Release build-for-testing attempt with `ENABLE_TESTABILITY=YES` failed in app linking (GRDB symbols referenced by optimized `AppDependencyContainer.makeBundledDatabase`); the standard Debug XCTest/Swift Testing test scheme works. No app or package architecture was changed to conceal that build configuration issue.

## Coverage and intentional XCTest exceptions

A mechanical comparison of all original test method names and counts against repository revision `1f2a0d4` found no differences: 1047 original test functions across all modules. 1036 were converted to Swift Testing; 11 retain XCTest (4 performance uses of `measure`, 6 UI automation tests with XCTest waiters, attachments and failure handling, one Keychain integration test with dynamic entitlement-dependent skip). The owner's new language-policy test is outside this count and was left untouched. UI test sources were not changed or rerun as part of this migration. All 22 failing migrated tests (7 Domain, 13 Data, 2 app) reproduced with their original XCTest versions. Keep them visible until the underlying behavior/fixtures can be reviewed and corrected independently.
