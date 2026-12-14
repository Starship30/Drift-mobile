#!/bin/bash
set -euo pipefail

if [ "$#" -eq 0 ]; then
  echo "Usage: $0 <Mach-O binary> [...]" >&2
  exit 2
fi

for binary in "$@"; do
  libraries=$(otool -L "$binary")
  imports=$(xcrun nm -u "$binary" | xcrun swift-demangle)
  if grep -Eq 'libswift_Concurrency[.]dylib' <<< "$libraries" ||
     grep -Eq 'Swift[.](MainActor|Actor|Task)|_Concurrency[.]|swift_(task|job|actor|async|continuation)|swiftCompatibilityConcurrency' <<< "$imports"; then
    echo "Swift Concurrency dependency remains in $binary" >&2
    echo "$libraries" >&2
    echo "$imports" >&2
    exit 1
  fi
  echo "No Swift Concurrency dependency: $binary"
done
