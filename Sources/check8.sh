#!/bin/bash
set -eu
cd "$(dirname "$0")"
d=../.build/v8
mkdir -p "$d/tests"
sed '/^let application = NSApplication.shared/,$d' May.swift > "$d/tests/main.swift"
cat MayExtras.swift MayStudy.swift MayTiming.swift MayGlass.swift MayWords.swift MayMotion.swift test6.swift test8.swift >> "$d/tests/main.swift"
cat >> "$d/tests/main.swift" <<'END'
let application = NSApplication.shared
application.setActivationPolicy(.accessory)
let app=App()
app.island.testing=true
let root = FlippedRoot()
root.wantsLayer=true
app.panel.isOpaque=false
app.panel.backgroundColor = .clear
app.panel.contentView=root
root.addSubview(app.island)
app.layout()
verify6(app)
try verifyPins()
verifyAgenda(app)
verify601(app.island)
verify61(app)
verify7(app)
verify701()
verify71()
verify72()
application.delegate=app
verify8(app)
END
swiftc -target arm64-apple-macos14.0 -module-cache-path ../.build/cacheV6 "$d/tests/main.swift" -o "$d/Verify"
"$d/Verify" "$@"
