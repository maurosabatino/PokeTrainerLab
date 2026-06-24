#!/bin/bash
# stop-dod-check.sh — Stop hook running context-aware DoD checks.
#
# Conservative by design: blocks the stop (exit 2) ONLY for genuine bugs
# that would leak through if ignored — soft reminders just print and let
# the agent finish.
#
# Checks (each scoped to whether the relevant files actually changed):
#   1) project.yml newer than PokeTrainerLab.xcodeproj/project.pbxproj
#      → forgot to run `make generate`. BLOCKS.
#   2) Localizable.xcstrings or any L10n+*.swift changed
#      → run verify-l10n strict. BLOCKS on MISSING keys.
#   3) Source files added / deleted / renamed since HEAD
#      → run check-file-map strict. BLOCKS on orphan paths.
#
# Each check runs only if its trigger condition is met, so a typical task
# (edit one Swift file, commit) pays zero cost.

set -uo pipefail

cd "${CLAUDE_PROJECT_DIR:-$(pwd)}" || exit 0

blockers=()

# -------------------------------------------------------------------------
# Helper: any working-tree change touching any of the given patterns?
# -------------------------------------------------------------------------
diff_touches() {
    local pattern=$1
    git status --short 2>/dev/null | awk '{print $NF}' | grep -qE "$pattern"
}

# -------------------------------------------------------------------------
# 1) project.yml regeneration
# -------------------------------------------------------------------------
if [ -f project.yml ] && [ -f PokeTrainerLab.xcodeproj/project.pbxproj ]; then
    proj_yml=$(stat -f %m project.yml 2>/dev/null || echo 0)
    pbxproj=$(stat -f %m PokeTrainerLab.xcodeproj/project.pbxproj 2>/dev/null || echo 0)
    if [ "$proj_yml" -gt "$pbxproj" ]; then
        blockers+=("project.yml is newer than PokeTrainerLab.xcodeproj/project.pbxproj — run 'make generate' before stopping.")
    fi
fi

# -------------------------------------------------------------------------
# 2) L10n drift
# -------------------------------------------------------------------------
if diff_touches '(Localizable\.xcstrings|\.swift)$' && [ -x tools/verify-l10n.sh ]; then
    l10n_output=$(tools/verify-l10n.sh --strict-only 2>&1)
    l10n_exit=$?
    if [ "$l10n_exit" -ne 0 ]; then
        blockers+=("L10n drift — fix before stopping:"$'\n'"$l10n_output")
    fi
fi

# -------------------------------------------------------------------------
# 3) file-map drift (only when source structure actually changed)
# -------------------------------------------------------------------------
structure_changed=0
if git status --short 2>/dev/null | grep -qE '^\s*(A|D|R|\?\?)'; then
    structure_changed=1
fi
if [ "$structure_changed" -eq 1 ] && [ -x tools/check-file-map.sh ]; then
    map_output=$(tools/check-file-map.sh --strict-only 2>&1)
    map_exit=$?
    if [ "$map_exit" -ne 0 ]; then
        blockers+=("file-map.yml out of sync — update Docs/agents/file-map.yml before stopping:"$'\n'"$map_output")
    fi
fi

# -------------------------------------------------------------------------
# Report.
# -------------------------------------------------------------------------
if [ ${#blockers[@]} -eq 0 ]; then
    exit 0
fi

{
    echo "Stop blocked by DoD checks. Address each item, then stop again:"
    for b in "${blockers[@]}"; do
        echo ""
        echo "- $b"
    done
} >&2
exit 2
