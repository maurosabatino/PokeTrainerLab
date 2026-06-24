#!/usr/bin/env bash
set -euo pipefail

if ! command -v codegraph >/dev/null 2>&1; then
  cat >&2 <<'EOF'
CodeGraph is not installed.

This repository only provides an optional spike wrapper; it does not install
CodeGraph or configure MCP automatically.

To evaluate it manually, install CodeGraph following upstream instructions:
https://github.com/colbymchenry/codegraph

Then re-run:
  make agent-index
EOF
  exit 127
fi

echo "Building local CodeGraph index in .codegraph/ ..."
codegraph init
