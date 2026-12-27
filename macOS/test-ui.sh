#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build/ui
arch=$(uname -m)
xcrun swiftc -swift-version 5 -parse-as-library -target "$arch-apple-macosx13.0" \
    -sdk "$(xcrun --sdk macosx --show-sdk-path)" -D UI_TESTS \
    Core/*.swift App/*.swift Tools/UITests.swift -o .build/ui-check
.build/ui-check .build/ui "dist/$arch/PeykShare.app/Contents/Resources/AppIcon.icns"
