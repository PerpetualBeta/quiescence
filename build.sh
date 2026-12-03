#!/bin/sh
# Builds build/Quiescence.app as a universal (Apple silicon + Intel) binary and
# installs it in /Applications.
set -eu
cd "$(dirname "$0")"

APP=build/Quiescence.app
TARGET_OS=macos14.0
rm -rf "$APP" build/obj
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" build/obj
cp Info.plist "$APP/Contents/Info.plist"

if [ ! -f assets/AppIcon.icns ]; then
	swift assets/make-icon.swift
	iconutil -c icns assets/AppIcon.iconset -o assets/AppIcon.icns
	rm -rf assets/AppIcon.iconset
fi
cp assets/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

for ARCH in arm64 x86_64; do
	xcrun swiftc -O -parse-as-library -swift-version 6 \
		-target "$ARCH-apple-$TARGET_OS" Sources/*.swift -o "build/obj/Quiescence-$ARCH"
done
lipo -create build/obj/Quiescence-arm64 build/obj/Quiescence-x86_64 -output "$APP/Contents/MacOS/Quiescence"

IDENTITY=$(security find-identity -v -p codesigning | awk '/Apple Development/ {print $2; exit}')
if [ -n "$IDENTITY" ] && codesign --force --options runtime --sign "$IDENTITY" --identifier local.quiescence "$APP" 2>/dev/null; then
	echo "Signed with Apple Development identity"
else
	codesign --force --sign - --identifier local.quiescence "$APP"
	echo "Signed ad hoc"
fi

pkill -x Quiescence 2>/dev/null || true
rm -rf /Applications/Quiescence.app
cp -R "$APP" /Applications/
echo "Installed /Applications/Quiescence.app"
