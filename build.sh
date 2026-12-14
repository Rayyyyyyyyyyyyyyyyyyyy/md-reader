#!/bin/sh
# Builds MD Reader (universal), packs dist/MD-Reader.dmg, installs it to ~/Applications
# and makes it the default app for .md files.
set -e
cd "$(dirname "$0")"
B="build/MD Reader.app/Contents"
rm -rf build && mkdir -p "$B/MacOS" "$B/Resources"
for arch in arm64 x86_64; do swiftc -O -target $arch-apple-macos14 main.swift -o build/MDReader-$arch; done
lipo -create build/MDReader-arm64 build/MDReader-x86_64 -output "$B/MacOS/MDReader"
cp Info.plist "$B/" && cp -R vendor/ web/ mdr "$B/Resources/"
# VERSION=1.2 (or v1.2) stamps the bundle; CI passes the git tag.
[ -n "$VERSION" ] && plutil -replace CFBundleShortVersionString -string "${VERSION#v}" "$B/Info.plist"
mkdir -p build/AppIcon.iconset && swift icon.swift build/icon.png
for n in 16 32 128 256 512; do
  sips -z $n $n build/icon.png --out build/AppIcon.iconset/icon_${n}x${n}.png >/dev/null
  sips -z $((n*2)) $((n*2)) build/icon.png --out build/AppIcon.iconset/icon_${n}x${n}@2x.png >/dev/null
done
iconutil -c icns build/AppIcon.iconset -o "$B/Resources/AppIcon.icns"

# Quick Look extension: Space in Finder previews .md files with the same render.js.
Q="$B/PlugIns/MDQuickLook.appex/Contents"
mkdir -p "$Q/MacOS" "$Q/Resources"
for arch in arm64 x86_64; do
  swiftc -O -target $arch-apple-macos14 -application-extension -parse-as-library -module-name MDQuickLook \
    quicklook/PreviewProvider.swift -Xlinker -e -Xlinker _NSExtensionMain -o build/MDQuickLook-$arch
done
lipo -create build/MDQuickLook-arm64 build/MDQuickLook-x86_64 -output "$Q/MacOS/MDQuickLook"
cp quicklook/Info.plist "$Q/" && cp -R vendor/ web/ "$Q/Resources/"
[ -n "$VERSION" ] && plutil -replace CFBundleShortVersionString -string "${VERSION#v}" "$Q/Info.plist"
codesign --force --sign - --entitlements quicklook/QuickLook.entitlements "$B/PlugIns/MDQuickLook.appex"
codesign --force --sign - "build/MD Reader.app"

mkdir -p build/dmg dist && cp -R "build/MD Reader.app" build/dmg/ && ln -s /Applications build/dmg/Applications
hdiutil create -volname "MD Reader" -srcfolder build/dmg -ov -format UDZO dist/MD-Reader.dmg >/dev/null

[ -n "$CI" ] && exit 0  # CI only needs the dmg

APP="$HOME/Applications/MD Reader.app"
mkdir -p "$HOME/Applications" && rm -rf "$APP" && cp -R "build/MD Reader.app" "$APP"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$APP"
swift set-default.swift
