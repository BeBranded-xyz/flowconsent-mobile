#!/usr/bin/env bash
# The Flutter and React Native packages embed the Swift SDK sources: CocoaPods
# cannot consume a Swift package. This copies them (single module, so the
# internal `import FlowConsentCore` goes away). `--check` fails when a copy is
# stale: never edit the copies.
set -euo pipefail
cd "$(dirname "$0")/.."
SOURCES=(Sources/FlowConsentCore/ConsentContract.swift Sources/FlowConsent/FlowConsent.swift Sources/FlowConsent/ConsentScreen.swift)
TARGETS=(flutter/ios/flowconsent/Sources/flowconsent/sdk react-native/ios/sdk)
status=0
for target in "${TARGETS[@]}"; do
  mkdir -p "$target"
  for source in "${SOURCES[@]}"; do
    copy="$target/$(basename "$source")"
    content="$(printf '// Copied from %s by scripts/sync-wrappers.sh. Do not edit.\n' "$source"; grep -v '^import FlowConsentCore$' "$source")"
    if [ "${1:-}" = "--check" ]; then
      if [ "$content" != "$(cat "$copy" 2>/dev/null)" ]; then
        echo "::error::$copy is stale: run scripts/sync-wrappers.sh"
        status=1
      fi
    else
      printf '%s\n' "$content" > "$copy"
    fi
  done
done
exit "$status"
