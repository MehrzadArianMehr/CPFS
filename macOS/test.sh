#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build
arch=$(uname -m)
xcrun swiftc -swift-version 5 -parse-as-library -target "$arch-apple-macosx13.0" \
    -sdk "$(xcrun --sdk macosx --show-sdk-path)" -warnings-as-errors \
    Core/*.swift Tests/*.swift -o ".build/tests-$arch"
".build/tests-$arch"
