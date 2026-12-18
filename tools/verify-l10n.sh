#!/bin/bash
# verify-l10n.sh — check Localizable.xcstrings consistency vs Swift usage.
#
# Checks:
#   1) MISSING  (strict) — every "String(localized: "x.y")" key found in
#      Swift sources must exist in Localizable.xcstrings. Fail if any miss.
#   2) LANGUAGES (strict) — every key carries all 6 supported languages
#      (it en de es fr pt) with state "translated".
#   3) PLACEHOLDERS (strict) — format specifiers (%@, %lld, ...) match the
#      Italian source in every language; bare %d is rejected (Swift Int
#      is 64-bit, use %lld).
#   4) LENGTH (advisory) — short Italian labels whose translation is much
#      longer (truncation risk in tabs, chips and buttons).
#   5) ORPHAN  (advisory) — xcstrings keys not referenced from any
#      `String(localized:)` call. Likely dead strings (false positives
#      possible for dynamically-built keys).
# Glossary and register rules: Docs/architecture/localization-glossary.md
#
# Usage:
#   tools/verify-l10n.sh                  full report
#   tools/verify-l10n.sh --strict-only    skip advisories (strict checks only)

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
    Widget
    Shared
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
# Multiline-aware: String( localized: "x.y") call sites count too.
swift_keys=$(find "${existing[@]}" -name '*.swift' -print0 2>/dev/null \
    | xargs -0 perl -0777 -ne 'while (/String\(\s*localized:\s*"([^"]+)"/g) { print "$1\n" }' \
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
# Step 2 — LANGUAGES (strict): all 6 languages, state "translated".
# -------------------------------------------------------------------------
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

# -------------------------------------------------------------------------
# Step 2b — PLACEHOLDERS (strict): specifiers match Italian; no bare %d.
# -------------------------------------------------------------------------
placeholders=$(jq -r '
  def specs: [scan("%(?:[0-9]+\\$)?(?:lld|ld|d|@|f)")] | sort;
  .strings | to_entries[]
  | select(.value.localizations.it)
  | .key as $k
  | .value.localizations as $loc
  | ($loc.it.stringUnit.value | specs) as $ref
  | ["it","en","de","es","fr","pt"][]
  | . as $lang
  | ($loc[$lang].stringUnit.value // "") as $value
  | select(($value | specs) != $ref or ($value | test("%d\\b")))
  | "\($k) [\($lang)]: \($value | specs | join(" ")) vs it \($ref | join(" "))"
' "$XCSTRINGS")

# -------------------------------------------------------------------------
# Step 2c — LENGTH (advisory): short labels, much longer translations.
# -------------------------------------------------------------------------
length_risk=""
if [ "$STRICT_ONLY" -eq 0 ]; then
    length_risk=$(jq -r '
      .strings | to_entries[]
      | select(.value.localizations.it)
      | .key as $k
      | .value.localizations as $loc
      | ($loc.it.stringUnit.value | length) as $itlen
      | select($itlen >= 8 and $itlen <= 40)
      | ["en","de","es","fr","pt"][]
      | . as $lang
      | ($loc[$lang].stringUnit.value // "") as $value
      | select(($value | length) > ([$itlen * 1.8, $itlen + 25] | max))
      | "\($k) [\($lang)]: it \($itlen) chars, \($lang) \($value | length) chars"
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
    echo "LANGUAGES — keys missing one or more of it/en/de/es/fr/pt (strict):"
    printf '%s\n' "$untranslated" | sed 's/^/  - /'
    exit_code=1
fi

if [ -n "$placeholders" ]; then
    [ "$exit_code" -ne 0 ] && echo ""
    echo "PLACEHOLDERS — specifiers differ from Italian or bare %d (strict):"
    printf '%s\n' "$placeholders" | sed 's/^/  - /'
    exit_code=1
fi

if [ -n "$length_risk" ]; then
    [ "$exit_code" -ne 0 ] && echo ""
    echo "LENGTH — short labels with much longer translations (advisory):"
    printf '%s\n' "$length_risk" | sed 's/^/  - /'
fi

if [ -n "$orphan" ]; then
    [ -n "$missing$untranslated" ] && echo ""
    echo "ORPHAN — xcstrings keys not referenced from any String(localized:):"
    printf '  - %s\n' $orphan
    echo ""
    echo "  (advisory — may be false positive for dynamically-built keys)"
fi

if [ -z "$missing$untranslated$placeholders$length_risk$orphan" ]; then
    echo "OK — Localizable.xcstrings is in sync with the codebase."
fi

exit $exit_code
