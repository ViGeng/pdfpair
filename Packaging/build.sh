#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."
if [[ $# != 1 || $1 != /* || -e $1 || -L $1 ]]; then
    echo "Supply a fresh absolute output directory." >&2
    exit 64
fi
destination=$1
mkdir -p .build
stage=$(mktemp -d "$PWD/.build/package.XXXXXX")
trap 'rm -r "$stage"' EXIT
disk="$stage/disk"
app="$disk/PDFPair.app"
binary="$app/Contents/MacOS/PDFPair"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$stage/PDFPair.iconset"

xcrun swift build -c release --product PDFPair -Xswiftc -gnone
bin=$(xcrun swift build -c release --show-bin-path)
install -m 755 "$bin/PDFPair" "$binary"
xcrun strip -S "$binary"
plutil -lint Packaging/Info.plist
cp Packaging/Info.plist "$app/Contents/"
plutil -lint Packaging/*.lproj/ServicesMenu.strings
cp -R Packaging/*.lproj "$app/Contents/Resources/"
xcrun swift -swift-version 6 Packaging/Icon.swift "$stage/PDFPair.iconset"
iconutil -c icns "$stage/PDFPair.iconset" -o "$app/Contents/Resources/PDFPair.icns"
if LC_ALL=C grep -aq '/Users/' "$binary"; then
    echo "Release contains a development path." >&2
    exit 1
fi
codesign --force --sign - --timestamp=none "$app"
codesign --verify --deep --strict --verbose=2 "$app"

# The diagnostic exits with an error on any demo rendering warning.
for target in zh en; do
    "$binary" --demo-pdf "$target" > "$stage/$target.pdf"
    [[ $(head -c 5 "$stage/$target.pdf") == '%PDF-' ]]
    "$binary" --demo-pdf "$target" --translation-only > "$stage/$target-only.pdf"
    [[ $(head -c 5 "$stage/$target-only.pdf") == '%PDF-' ]]
done
mkdir "$stage/out"
workflows=("Translate to English.workflow" "Translate to Chinese.workflow")
for workflow in "${workflows[@]}"; do
    contents="Packaging/$workflow/Contents"
    plutil -lint "$contents/Info.plist" "$contents/document.wflow" \
        "$contents/Resources/"*.lproj/ServicesMenu.strings
    ditto --norsrc "Packaging/$workflow" "$disk/$workflow"
done
ditto -c -k --norsrc "$disk" "$stage/out/PDFPair.zip"
ln -s /Applications "$disk/Applications"
hdiutil create -quiet -volname PDFPair -fs HFS+ -format UDZO -srcfolder "$disk" "$stage/out/PDFPair.dmg"
hdiutil verify "$stage/out/PDFPair.dmg"
ditto -x -k "$stage/out/PDFPair.zip" "$stage/check"
codesign --verify --deep --strict --verbose=2 "$stage/check/PDFPair.app"
for workflow in "${workflows[@]}"; do
    diff -r "$disk/$workflow" "$stage/check/$workflow"
done
cp Guide.zh-Hans.md "$stage/out/"
python3 Packaging/check-release.py "$stage/out"
(cd "$stage/out" && shasum -a 256 PDFPair.dmg PDFPair.zip Guide.zh-Hans.md > SHA256SUMS)
mkdir "$destination"
cp "$stage/out/"* "$destination/"
ditto --norsrc "$app" "$destination/PDFPair.app"
for workflow in "${workflows[@]}"; do
    ditto --norsrc "$disk/$workflow" "$destination/$workflow"
done
codesign --verify --deep --strict "$destination/PDFPair.app"
