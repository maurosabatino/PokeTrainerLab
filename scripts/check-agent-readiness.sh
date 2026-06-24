#!/usr/bin/env bash
set -euo pipefail

failures=0

print_header() {
  printf 'Agent readiness check\n'
  printf '=====================\n'
}

pass() {
  printf '  [OK]   %s\n' "$1"
}

fail() {
  printf '  [MISS] %s\n' "$1" >&2
  failures=$((failures + 1))
}

check_file() {
  local path="$1"
  if [[ -f "$path" ]]; then
    pass "$path"
  else
    fail "$path"
  fi
}

check_optional_file_if_configured() {
  local path="$1"
  if [[ -e "$path" ]]; then
    pass "$path"
  else
    printf '  [SKIP] %s (not present in this checkout)\n' "$path"
  fi
}

print_header

printf '\nRequired files\n'
check_file "AGENTS.md"
check_file "CLAUDE.md"
check_file "Docs/README.md"
check_file "Docs/product/vision.md"
check_file "Docs/architecture/overview.md"
check_file "Docs/architecture/feature-slice.md"
check_file "Docs/tasks/frontend-roadmap.md"
check_file "Docs/decisions/ADR-0001-agent-ready-repository.md"
check_file "Makefile"
check_file "project.yml"

printf '\nTool configuration\n'
check_optional_file_if_configured ".swiftlint.yml"
check_optional_file_if_configured ".swiftformat"

if [[ "$failures" -gt 0 ]]; then
  printf '\nAgent readiness check failed with %d missing required file(s).\n' "$failures" >&2
  exit 1
fi

printf '\nAgent readiness check passed.\n'
