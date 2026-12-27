#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

if [[ $# == 0 ]]; then
    set -- x86_64 arm64
fi
for arch in "$@"; do
    case "$arch" in
        x86_64|arm64) ;;
        *) echo "Usage: $0 [x86_64] [arm64]" >&2; exit 2 ;;
    esac
done

mkdir -p .build dist
work=$(mktemp -d "$PWD/.build/package.XXXXXX")
trap 'rm -rf "$work"' EXIT
sdk=$(xcrun --sdk macosx --show-sdk-path)
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Info.plist)
minimum=$(/usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' Info.plist)
xcrun swiftc -sdk "$sdk" Tools/Icon.swift -o "$work/icon"
"$work/icon" "$work/AppIcon.iconset"
iconutil -c icns -o "$work/AppIcon.icns" "$work/AppIcon.iconset"

for arch in "$@"; do
    if [[ "$arch" == arm64 ]]; then label=Apple-Silicon; else label=Intel; fi
    name="PeykShare-$version-macOS-$label-$arch"
    echo "Building $name (macOS $minimum+)"
    image="$work/$arch"
    bundle="$image/PeykShare.app"
    executable="$bundle/Contents/MacOS/PeykShare"
    mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources"
    cp Info.plist "$bundle/Contents/Info.plist"
    cp ../LICENSE "$bundle/Contents/Resources/LICENSE.txt"
    cp "$work/AppIcon.icns" "$bundle/Contents/Resources/"
    xcrun swiftc -swift-version 5 -parse-as-library -module-name PeykShare \
        -sdk "$sdk" -target "$arch-apple-macosx$minimum" -O -whole-module-optimization \
        Core/*.swift App/*.swift -o "$executable"
    test "$(lipo -archs "$executable")" = "$arch"
    plutil -lint "$bundle/Contents/Info.plist"
    codesign --force --sign - --timestamp=none --options runtime "$bundle"
    codesign --verify --strict --deep --verbose=2 "$bundle"
    if [[ "$arch" == "$(uname -m)" ]]; then "$executable" --self-test; fi

    # Build a script-free installer from the app alone, before adding the DMG shortcut.
    package="$work/pkg-$arch"
    mkdir -p "$package"
    pkgbuild --quiet --root "$image" --component-plist Installer/Components.plist \
        --install-location /Applications --ownership recommended \
        --identifier io.github.mehrzadarianmehr.peykshare.pkg --version "$version" "$package/PeykShare.pkg"
    sed -e "s/@ARCH@/$arch/g" -e "s/@LABEL@/$label/g" -e "s/@VERSION@/$version/g" \
        -e "s/@MINIMUM@/$minimum/g" Installer/Distribution.xml > "$package/Distribution.xml"
    productbuild --quiet --distribution "$package/Distribution.xml" --resources Installer/Resources \
        --package-path "$package" "$work/$name.pkg"

    # Keep a launchable local bundle and a compressed, read-only disk image for distribution.
    mkdir -p "dist/$arch"
    ln -s /Applications "$image/Applications"
    hdiutil create -quiet -volname "PeykShare $version" -format UDZO -fs HFS+ \
        -srcfolder "$image" "$work/$name.dmg"
    hdiutil verify -quiet "$work/$name.dmg"
    mv -f "$work/$name.dmg" "$work/$name.pkg" dist/
    if [[ -e "dist/$arch/PeykShare.app" ]]; then
        mv "dist/$arch/PeykShare.app" "$work/previous-$arch.app"
    fi
    mv "$bundle" "dist/$arch/PeykShare.app"
    (cd dist && shasum -a 256 "$name.dmg" "$name.pkg" > "$name.sha256")
    echo "Created dist/$name.pkg and dist/$name.dmg"
done
