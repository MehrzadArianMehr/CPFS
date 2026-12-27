#!/bin/bash
# Verify what a user actually receives, including the executable on the mounted read-only image.
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build
work=$(mktemp -d "$PWD/.build/verify.XXXXXX")
point="$work/mount"
mkdir "$point"
mounted=false
cleanup() {
    if $mounted; then hdiutil detach -quiet "$point"; fi
    rm -rf "$work"
}
trap cleanup EXIT
if [[ $# == 0 ]]; then set -- dist/*.dmg; fi
for image in "$@"; do
    file=$(basename "$image")
    case "$file" in
        *-x86_64.dmg) arch=x86_64 ;;
        *-arm64.dmg) arch=arm64 ;;
        *) echo "Unknown architecture: $file" >&2; exit 1 ;;
    esac
    (cd "$(dirname "$image")" && shasum -a 256 -c "${file%.dmg}.sha256")
    package="${image%.dmg}.pkg"
    expanded="$work/expanded-$arch"
    pkgutil --expand-full "$package" "$expanded"
    test "$(xmllint --xpath 'string(//options/@hostArchitectures)' "$expanded/Distribution")" = "$arch"
    test "$(xmllint --xpath 'string(//os-version/@min)' "$expanded/Distribution")" = "13.0"
    component="$expanded/PeykShare.pkg"
    test "$(xmllint --xpath 'string(/pkg-info/@install-location)' "$component/PackageInfo")" = /Applications
    test ! -e "$component/Scripts"
    test "$(ls -A "$component/Payload")" = PeykShare.app
    installed="$component/Payload/PeykShare.app"
    codesign --verify --strict --deep "$installed"
    if [[ "$arch" == "$(uname -m)" ]]; then "$installed/Contents/MacOS/PeykShare" --self-test; fi
    hdiutil verify -quiet "$image"
    hdiutil attach -quiet -readonly -nobrowse -mountpoint "$point" "$image"
    mounted=true
    bundle="$point/PeykShare.app"
    executable="$bundle/Contents/MacOS/PeykShare"
    test "$(readlink "$point/Applications")" = /Applications
    test -x "$executable"
    diff -qr "$bundle" "$installed"
    test "$(lipo -archs "$executable")" = "$arch"
    test "$(/usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' "$bundle/Contents/Info.plist")" = "13.0"
    test "$(plutil -extract CFBundleLocalizations json -o - "$bundle/Contents/Info.plist")" = '["en","fa"]'
    xcrun vtool -show-build "$executable" | grep -E 'platform|sdk|minos'
    codesign --verify --strict --deep --verbose=2 "$bundle"
    if [[ "$arch" == "$(uname -m)" ]]; then "$executable" --self-test; fi
    hdiutil detach -quiet "$point"
    mounted=false
    echo "Verified $file and matching, script-free installer"
done
