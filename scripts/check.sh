#!/usr/bin/env bash
set -euo pipefail

project_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
if [[ -d "$project_root/scripts/tests" ]]; then
  python3 -m unittest discover -s "$project_root/scripts/tests" -v
fi
cd "$project_root/app"

flutter pub get --enforce-lockfile
dart format --output=none --set-exit-if-changed lib test
flutter analyze --fatal-infos
flutter test

build_debug_apk() (
  local build_log delay
  build_log="$(mktemp)"
  trap 'rm -f -- "$build_log"' EXIT

  for delay in 20 60; do
    if flutter build apk --debug --no-pub 2>&1 | tee "$build_log"; then
      return 0
    fi
    if grep -Fq 'Hash of downloaded file' "$build_log" ||
        ! grep -Eq 'status code 429|HTTP (Error )?429|429 Too Many Requests' "$build_log"; then
      return 1
    fi
    printf 'Dependency download was rate limited. Retrying in %s seconds.\n' "$delay"
    sleep "$delay"
  done

  flutter build apk --debug --no-pub
)

if [[ -d android/app/src/test ]]; then
  # Flutter가 생성하는 wrapper는 Git에서 제외된다. 새 checkout에서는 먼저 준비한다.
  if [[ ! -f android/gradlew ]]; then
    build_debug_apk
  fi
  (
    cd android
    bash ./gradlew :app:testDebugUnitTest
  )
fi
