#!/bin/bash
set -eu
cd "$(dirname "$0")"
d=../.build/v8
mkdir -p "$d"
cat May.swift MayExtras.swift MayStudy.swift MayTiming.swift MayGlass.swift MayWords.swift MayMotion.swift > "$d/main.swift"
swiftc -target arm64-apple-macos14.0 -module-cache-path ../.build/cacheV6 -Osize "$d/main.swift" -o "$d/May"
# Sign outside File Provider folders, which may restore FinderInfo during codesign.
stage=$(mktemp -d "${TMPDIR:-/tmp}/may-release.XXXXXX")
mkdir -p "$stage/Mây.app/Contents/MacOS" "$stage/Mây.app/Contents/Resources"
cp Branding/Info.plist "$stage/Mây.app/Contents/Info.plist"
cp Branding/May.icns Branding/*-LICENSE.txt "$stage/Mây.app/Contents/Resources/"
app="$stage/Mây.app/Contents"
cp "$d/May" "$app/MacOS/May"
mkdir -p "$d/voice"
cat MayVoice.swift MayDictation.swift MaySmart.swift > "$d/voice/main.swift"
swiftc -target arm64-apple-macos14.2 -module-cache-path ../.build/cacheV6 -Osize "$d/voice/main.swift" -o "$app/MacOS/MayVoice"
codesign -f -s - "$app/MacOS/MayVoice"
if [ buildAlign.sh -nt ../.build/v72/MayAlign ] || [ ! -f ../.build/v72/MayAlign ] || [ ! -f ../.build/v72/base.bin ] || [ MayAlign.cpp -nt ../.build/v72/MayAlign ]; then bash buildAlign.sh; fi
echo "422f1ae452ade6f30a004d7e5c6a43195e4433bc370bf23fac9cc591f01a8898  ../.build/v72/base.bin" | shasum -a 256 -c -
mkdir -p "$app/Resources"
cp ../.build/v72/base.bin "$app/Resources/"
cp ../.build/v72/whisper.cpp-1.7.6/LICENSE "$app/Resources/Whisper-LICENSE"
cp ../.build/v72/MayAlign "$app/MacOS/"
codesign -f -s - "$app/MacOS/MayAlign"
plutil -replace CFBundleShortVersionString -string 8.0 "$app/Info.plist"
plutil -replace CFBundleVersion -string 29 "$app/Info.plist"
plutil -replace NSCalendarsFullAccessUsageDescription -string "Mây đọc lịch học, nhắc hạn và cập nhật sự kiện của bài tập bạn chọn liên kết." "$app/Info.plist"
codesign -f -s - "$stage/Mây.app"
codesign --verify --deep --strict "$stage/Mây.app"
if [ -e "$d/Mây.app" ]; then mv "$d/Mây.app" "$d/previous-$(date +%s)"; fi
mv "$stage/Mây.app" "$d/Mây.app"
rmdir "$stage"
codesign --verify --deep "$d/Mây.app"
