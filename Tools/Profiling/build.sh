#!/bin/bash
# Build a separate, optimized probe. Leave the distributed binary untouched.
set -eu
source_dir=${1:-Nook}
work=${2:-.build/profile}
out="$work/Profile.app/Contents"
mkdir -p "$out"/{MacOS,Resources}
cp -R "$source_dir"/Resources/*.lproj "$out/Resources/"
cp "$source_dir"/Resources/{Models/*.usdz,Theme*.png,Sound/*.caf} "$out/Resources/"
if [[ -f "$source_dir/Resources/Nook.icns" ]]; then
    cp "$source_dir/Resources/Nook.icns" "$out/Resources/"
fi
cp "$source_dir/Info.plist" "$out/"
plutil -replace CFBundleIdentifier -string com.meidorislav.NookProfile "$out/Info.plist"
plutil -replace CFBundleExecutable -string NookProfile "$out/Info.plist"
python3 - "$source_dir" "$work" <<'PY'
from pathlib import Path
import sys
src, work = map(Path, sys.argv[1:])
app = (src / 'App.swift').read_text()
a = app.index('    let controls =')
b = app.index('    private var settings:', a)
app = app[:a] + '''    let controls = Controls(store: LayoutStore(directory: URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)))
''' + app[b:]
marker = 'if CommandLine.arguments.contains("--show") { show() }'
assert marker in app
app = app.replace(marker, 'Task { do { try await self.measure() } catch { print(error); exit(1) }; NSApp.terminate(nil) }')
(work / 'App.swift').write_text(app + '\n' + Path('Tools/Profiling/Measure.swift').read_text())
view = (src / 'Scene/RoomView.swift').read_text()
marker = 'let drawable = currentDrawable else { return }'
assert marker in view
view = view.replace(marker, marker + '''
        drawable.addPresentedHandler { frame in
            let time = frame.presentedTime
            if time > 0 { Task { @MainActor in Measurements.presentations.append(time) } }
        }''')
(work / 'RoomView.swift').write_text(view)
PY
sources=()
while IFS= read -r -d '' item; do
    sources+=("$item")
done < <(find "$source_dir" -name '*.swift' ! -name App.swift ! -name RoomView.swift -print0)
xcrun swiftc -O -gline-tables-only -whole-module-optimization -swift-version 5 -parse-as-library \
    -target arm64-apple-macosx15.0 "${sources[@]}" \
    "$work"/{App,RoomView}.swift -o "$out/MacOS/NookProfile"
codesign --force --sign - "$work/Profile.app"
