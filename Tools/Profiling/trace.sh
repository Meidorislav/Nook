#!/bin/bash
# Keep the raw trace local. Instruments also captures activity from other apps.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
cd "${1:-.build/profile}"
test -x Profile.app/Contents/MacOS/NookProfile
test ! -e workload.trace
xcrun xctrace record --template "Metal System Trace" --output workload.trace \
    --target-stdout "$PWD/trace.txt" --time-limit 30s --no-prompt \
    --launch -- "$PWD/Profile.app/Contents/MacOS/NookProfile" --trace
xcrun xctrace export --input workload.trace --toc --output toc.xml
export_table() {
    xcrun xctrace export --input workload.trace \
        --xpath "//trace-toc/run/data/table[@schema=\"$1\"]" --output "$2"
}
export_table metal-application-command-buffer-submissions commands.xml
export_table metal-gpu-intervals gpu.xml
python3 "$here/metal.py" .
