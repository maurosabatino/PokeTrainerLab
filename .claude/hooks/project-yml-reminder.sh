#!/bin/bash
# PostToolUse hook for Edit/Write on project.yml.
# Reminds Claude to run `make generate` after editing project.yml — forgetting
# this is a real bug (Xcode project drifts from spec).

set -u

payload=$(cat)
file=$(printf '%s' "$payload" | jq -r '.tool_input.file_path // empty')

[ -z "$file" ] && exit 0

case "$file" in
    *project.yml) ;;
    *) exit 0 ;;
esac

{
    echo "project.yml was modified."
    echo "Run 'make generate' before building or running tests so the Xcode project picks up the change."
} >&2
exit 2
