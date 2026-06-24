#!/bin/bash
# PostToolUse hook for Edit/Write/MultiEdit on .swift files.
# Runs swiftlint on the single edited file. If swiftlint reports anything,
# exits 2 so the message surfaces to Claude (which will then fix it).
#
# Stays silent on success and on non-swift edits so it never adds noise.

set -u

# Extract file_path from the hook JSON payload on stdin.
payload=$(cat)
file=$(printf '%s' "$payload" | jq -r '.tool_input.file_path // .tool_input.notebook_path // empty')

[ -z "$file" ] && exit 0

case "$file" in
    *.swift) ;;
    *) exit 0 ;;
esac

# File may have been deleted by the edit — skip if it no longer exists.
[ ! -f "$file" ] && exit 0

# swiftlint must be on PATH (installed by `make setup`).
if ! command -v swiftlint >/dev/null 2>&1; then
    exit 0
fi

# Run swiftlint only on this file. --quiet suppresses the summary banner;
# any violations still print one line each. Use the project config if present.
output=$(swiftlint lint --quiet "$file" 2>&1)

if [ -n "$output" ]; then
    {
        echo "SwiftLint reported issues in $file:"
        echo "$output"
        echo ""
        echo "Fix these before continuing."
    } >&2
    exit 2
fi

exit 0
