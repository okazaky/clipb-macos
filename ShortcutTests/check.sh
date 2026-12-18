#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
scratch=$(mktemp -d)
swiftc -module-cache-path "${TMPDIR:-/tmp}/clipb-swift-cache" Maccy/CopyGesture.swift ShortcutTests/main.swift -o "$scratch/gesture"
"$scratch/gesture"
