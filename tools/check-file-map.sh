#!/bin/bash
# check-file-map.sh — detect drift between Docs/agents/file-map.yml and disk.
#
# Two checks:
#   1) STRICT — every file path mentioned in the YAML must resolve to a real
#      file. A YAML token matches a disk file when some real path either
#      equals the token or ends with "/$token" (so basenames and partial
#      paths both resolve unambiguously).
#      Failures => exit 1.
#   2) ADVISORY — every .swift in tracked source dirs whose basename is NOT
#      mentioned in the YAML is listed for review. Does NOT fail the script.
#      Some trivial files are intentionally omitted from the map; the user
#      decides which to add.
#
# Usage: tools/check-file-map.sh [--strict-only]
#   --strict-only   skip the advisory pass

set -uo pipefail

MAP="Docs/agents/file-map.yml"
STRICT_ONLY=0
[ "${1:-}" = "--strict-only" ] && STRICT_ONLY=1

if [ ! -f "$MAP" ]; then
    echo "ERROR: $MAP not found. Run this from the repository root." >&2
    exit 2
fi

# Directories scanned to build the universe of real files.
SRC_DIRS=(
    App
    Features
    PokeTrainerLabDesignSystem
    Data
    Domain
    Resources
    PokeTrainerLabDomain
    PokeTrainerLabData
    Docs
    Shared
    Tests
    Widget
    tools
)

# Extensions we treat as "real file" tokens inside the YAML.
EXT_PATTERN='(swift|yml|yaml|md|json|xcstrings|plist|sh|txt)'

# -------------------------------------------------------------------------
# Universe of real files (one path per line).
# -------------------------------------------------------------------------
existing_src_dirs=()
for d in "${SRC_DIRS[@]}"; do
    [ -d "$d" ] && existing_src_dirs+=("$d")
done

# Prune build artifacts and VCS metadata — they would pollute matches
# (e.g. SPM checkouts include hundreds of unrelated *.swift files).
all_paths=$(find "${existing_src_dirs[@]}" \
    \( -type d \( -name '.build' -o -name 'DerivedData' -o -name '.git' \
                 -o -name '.swiftpm' -o -name 'node_modules' \) -prune \) -o \
    \( -type f \
       \( -name "*.swift" -o -name "*.yml" -o -name "*.yaml" -o -name "*.md" \
          -o -name "*.json" -o -name "*.xcstrings" -o -name "*.plist" \
          -o -name "*.sh" -o -name "*.txt" \) \
       -print \) \
    2>/dev/null | sort)

# -------------------------------------------------------------------------
# Step 1 — extract file-path-looking tokens from the YAML.
# -------------------------------------------------------------------------
# Quoted paths can contain spaces. Match them before bare paths so their
# components are never checked as separate references.
bare_path="[A-Za-z][A-Za-z0-9._/+-]*\.${EXT_PATTERN}"
quoted_path='"[A-Za-z][A-Za-z0-9._/+ -]*\.'"${EXT_PATTERN}"'"'
yaml_tokens=$(grep -oE "${quoted_path}|${bare_path}" "$MAP" | tr -d '"' | sort -u) || exit 2

# -------------------------------------------------------------------------
# Step 2 — STRICT: every YAML token must resolve to a real path.
# -------------------------------------------------------------------------
orphans=()
while IFS= read -r token; do
    [ -z "$token" ] && continue
    # Skip glob/wildcard tokens written as examples in prose
    case "$token" in
        *'*'*|*'?'*) continue ;;
    esac
    # Escape regex metacharacters that legally appear in file names
    # (dots for any extension; `+` in Swift extension files like String+Search.swift).
    escaped=${token//./\\.}
    escaped=${escaped//+/\\+}
    if grep -E "(^|/)${escaped}$" >/dev/null <<< "$all_paths"; then
        continue
    fi
    orphans+=("$token")
done <<< "$yaml_tokens"

# -------------------------------------------------------------------------
# Step 3 — ADVISORY: every .swift in source dirs should be mentioned.
# -------------------------------------------------------------------------
missing=()
if [ "$STRICT_ONLY" -eq 0 ]; then
    disk_basenames=$(printf '%s\n' "$all_paths" | grep '\.swift$' | xargs -n1 basename | sort -u)
    # The YAML often groups files in prose without the `.swift` suffix
    # (e.g. "Home: HomeView + HomeViewModel"). Accept a basename as mentioned
    # if EITHER the full filename OR the stem (without `.swift`) appears.
    while IFS= read -r bn; do
        [ -z "$bn" ] && continue
        stem=${bn%.swift}
        if grep -qF -- "$bn" "$MAP" || grep -qFw -- "$stem" "$MAP"; then
            continue
        fi
        missing+=("$bn")
    done <<< "$disk_basenames"
fi

# -------------------------------------------------------------------------
# Step 4 — report.
# -------------------------------------------------------------------------
exit_code=0

if [ "${#orphans[@]}" -gt 0 ]; then
    echo "STRICT — YAML references files that no longer exist on disk:"
    for t in "${orphans[@]}"; do
        echo "  - $t"
    done
    exit_code=1
fi

if [ "${#missing[@]}" -gt 0 ]; then
    [ "$exit_code" -ne 0 ] && echo ""
    echo "ADVISORY — source files on disk but not mentioned in file-map.yml:"
    for bn in "${missing[@]}"; do
        first_path=$(printf '%s\n' "$all_paths" | grep "/$bn$" | head -1)
        echo "  - ${first_path:-$bn}"
    done
    echo ""
    echo "  (add an entry to Docs/agents/file-map.yml if the file is not intentionally omitted)"
fi

if [ "${#orphans[@]}" -eq 0 ] && [ "${#missing[@]}" -eq 0 ]; then
    echo "OK — file-map.yml is in sync with the working tree."
fi

exit $exit_code
