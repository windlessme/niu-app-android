#!/usr/bin/env bash
# Every check CI makes.
set -euo pipefail
cd "$(dirname "$0")/.."

quick() {
  set -e
  python3 tool/sync_calendar.py --check
  python3 tool/check_toolchain.py
  python3 tool/check_architecture.py
  node tool/check_academic_dom.js
  node tool/check_schedule_lifecycle.js
  cmp assets/LICENSE ../LICENSE
  cmp assets/credits.json ../app-content/credits.json
  for map in ../app-content/campus-map/*.json; do
    cmp "$map" "assets/campus_map/$(basename "$map")"
  done
  dart format --output=none --set-exit-if-changed lib test integration_test
}

# Quick checks and the analyzer together, then the tests with the whole
# machine: run at once they only slow one another down.
logs=$(mktemp -d)
trap 'rm -rf "$logs"' EXIT
(quick) >"$logs/checks" 2>&1 &
checks=$!
flutter analyze --no-pub >"$logs/analyze" 2>&1 &
analyze=$!
failed=0
wait $checks || failed=1
wait $analyze || failed=1
cat "$logs/checks" "$logs/analyze"
[ $failed = 0 ] || exit 1
flutter test --no-pub --concurrency="$(($(nproc) > 2 ? $(nproc) - 1 : 2))"
