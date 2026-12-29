#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
xcrun swiftc -swift-version 5 -D TESTING Sources/*.swift Tests/Smoke.swift -o "$stage/test"
"$stage/test" "$stage"
if [[ -n "${EPUBCHECK_JAR:-}" ]]; then
  for book in "$stage"/*.epub; do java -jar "$EPUBCHECK_JAR" "$book"; done
fi
