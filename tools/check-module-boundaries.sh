#!/bin/sh
# Module boundary check (manual, not CI). See Docs/architecture/modularization.md.
set -eu
cd "$(dirname "$0")/.."
fail=0
check() {
  desc="$1"; shift
  if grep -R -n "$@" >/tmp/ptl-boundary-hits.txt 2>/dev/null; then
    echo "BOUNDARY VIOLATION: $desc"
    cat /tmp/ptl-boundary-hits.txt
    fail=1
  fi
}
check "Features/DesignSystem must not import PokeTrainerLabData" \
  -E '^import PokeTrainerLabData' Features PokeTrainerLabDesignSystem/Sources
check "Domain must stay Foundation/os only" \
  -E '^import (SwiftUI|UIKit|GRDB|CloudKit|WidgetKit|AppIntents|ActivityKit)' \
  PokeTrainerLabDomain/Sources
check "Shared must stay Foundation/ActivityKit only" \
  -E '^import (SwiftUI|UIKit|PokeTrainerLabDomain|PokeTrainerLabData|GRDB)' Shared
check "DesignSystem must stay dependency-free (SwiftUI/UIKit/Foundation only)" \
  -E '^import (PokeTrainerLabDomain|PokeTrainerLabData|GRDB|CloudKit)' \
  PokeTrainerLabDesignSystem/Sources
check "Features must not reference AppDependencyContainer" \
  'AppDependencyContainer' Features
if [ "$fail" -eq 0 ]; then echo "Module boundaries OK"; fi
exit "$fail"
