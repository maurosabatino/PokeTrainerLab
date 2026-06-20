#!/bin/bash
# verify-l10n.sh — check Localizable.xcstrings consistency vs Swift usage.
#
# Checks:
#   1) MISSING  (strict) — every "String(localized: "x.y")" key found in
#      Swift sources must exist in Localizable.xcstrings. Fail if any miss.
#   2) UNTRANSLATED (advisory) — xcstrings keys where at least one of the
#      6 supported languages has state != "translated".
#   3) ORPHAN  (advisory) — xcstrings keys not referenced from any
#      `String(localized:)` call. Likely dead strings (false positives
#      possible for dynamically-built keys).
#
# Usage:
#   tools/verify-l10n.sh                  full report
#   tools/verify-l10n.sh --strict-only    skip advisories (MISSING only)

set -uo pipefail

XCSTRINGS="Resources/Localizable.xcstrings"
SRC_DIRS=(
    App
    Features
    DesignSystem
    Data
    Domain
    PokeTrainerLabDomain/Sources
    PokeTrainerLabData/Sources
)
LANGS=(it en de es fr pt)

STRICT_ONLY=0
[ "${1:-}" = "--strict-only" ] && STRICT_ONLY=1

if [ ! -f "$XCSTRINGS" ]; then
    echo "ERROR: $XCSTRINGS not found. Run this from the repository root." >&2
    exit 2
fi

if ! command -v jq >/dev/null 2>&1; then
    echo "ERROR: jq is required (install with: brew install jq)." >&2
    exit 2
fi

existing=()
for d in "${SRC_DIRS[@]}"; do
    [ -d "$d" ] && existing+=("$d")
done

# -------------------------------------------------------------------------
# Swift-side keys — all `String(localized: "...")` occurrences in source.
# -------------------------------------------------------------------------
swift_keys=$(grep -rhoE 'String\(localized:[[:space:]]*"[^"]+"' "${existing[@]}" 2>/dev/null \
    | sed -E 's/.*"([^"]+)".*/\1/' \
    | sort -u)

# -------------------------------------------------------------------------
# xcstrings-side keys — only entries that actually carry localizations
# (Xcode often pre-populates string symbols like "—" or "·" with an empty
# value: {} — skip those, they're not real translation candidates).
# -------------------------------------------------------------------------
xcstrings_keys=$(jq -r '.strings | to_entries[] | select(.value.localizations) | .key' \
    "$XCSTRINGS" | sort -u)

# -------------------------------------------------------------------------
# Step 1 — MISSING (strict)
# -------------------------------------------------------------------------
missing=$(comm -23 <(printf '%s\n' "$swift_keys") <(printf '%s\n' "$xcstrings_keys"))

# -------------------------------------------------------------------------
# Step 2 — UNTRANSLATED (advisory)
# Per-key list of langs whose stringUnit.state is missing or != "translated".
# -------------------------------------------------------------------------
untranslated=""
if [ "$STRICT_ONLY" -eq 0 ]; then
    untranslated=$(jq -r '
      ["it","en","de","es","fr","pt"] as $langs
      | .strings | to_entries[]
      | select(.value.localizations)
      | .key as $k
      | .value.localizations as $loc
      | ($langs | map(select((($loc[.]) // {}).stringUnit.state != "translated"))) as $bad
      | select(($bad | length) > 0)
      | "\($k): \($bad | join(", "))"
    ' "$XCSTRINGS")
fi

# -------------------------------------------------------------------------
# Step 3 — ORPHAN (advisory)
# -------------------------------------------------------------------------
orphan=""
if [ "$STRICT_ONLY" -eq 0 ]; then
    orphan=$(comm -13 <(printf '%s\n' "$swift_keys") <(printf '%s\n' "$xcstrings_keys"))
fi

# -------------------------------------------------------------------------
# Report.
# -------------------------------------------------------------------------
exit_code=0

if [ -n "$missing" ]; then
    echo "MISSING — String(localized:) keys not present in $XCSTRINGS:"
    printf '  - %s\n' $missing
    exit_code=1
fi

if [ -n "$untranslated" ]; then
    [ "$exit_code" -ne 0 ] && echo ""
    echo "UNTRANSLATED — keys missing one or more language entries:"
    printf '%s\n' "$untranslated" | sed 's/^/  - /'
fi

if [ -n "$orphan" ]; then
    [ -n "$missing$untranslated" ] && echo ""
    echo "ORPHAN — xcstrings keys not referenced from any String(localized:):"
    printf '  - %s\n' $orphan
    echo ""
    echo "  (advisory — may be false positive for dynamically-built keys)"
fi

if [ -z "$missing$untranslated$orphan" ]; then
    echo "OK — Localizable.xcstrings is in sync with the codebase."
fi

exit $exit_code
