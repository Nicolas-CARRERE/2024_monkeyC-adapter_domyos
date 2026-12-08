#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"

cd "$ROOT/bridge"
swift test

# Typecheck the iOS UI against the Swift package. This works with the macOS
# SDK (SwiftUI is available); a real iOS build still requires Xcode.
if command -v xcrun >/dev/null 2>&1; then
    MODULES="$(swift build --show-bin-path)/Modules"
    cd "$ROOT"
    xcrun swiftc -typecheck -parse-as-library -I "$MODULES" ios/DomyosBridge/*.swift
fi
