#!/bin/bash
# Package the signed Release product without modifying or re-signing it.
set -euo pipefail

fail() { printf '%s\n' "$*" >&2; exit 1; }
[[ $# == 2 && -n "$1" && -n "$2" ]] || fail "Usage: $0 path/to/Nook.app output-directory"
app=$(cd "$1" && pwd -P)
[[ ${app##*/} == Nook.app ]] || fail "Expected Nook.app"
plist="$app/Contents/Info.plist"
resources="$app/Contents/Resources"
codesign --verify --strict --all-architectures "$app"
[[ $(plutil -extract CFBundleIdentifier raw "$plist") == com.meidorislav.Nook ]] || fail "Wrong bundle identifier"
version=$(plutil -extract CFBundleShortVersionString raw "$plist")
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "Expected a three-part release version"
icon=$(plutil -extract CFBundleIconFile raw "$plist")
[[ ${icon%.icns} == Nook ]] || fail "Expected the Nook icon"
architectures=$(lipo -archs "$app/Contents/MacOS/Nook")
[[ " $architectures " == *" arm64 "* && " $architectures " == *" x86_64 "* ]] || fail "Expected a universal build"
for file in Nook.icns {Books,Headphones,Succulent}.usdz Theme-{classic,coastal,sakura}.png \
            {birds,city,clock,purr,rain,switch,thunder,vinyl,wind}.caf \
            {en,ru}.lproj/{InfoPlist,Localizable}.strings Metadata.appintents/extract.actionsdata; do
    [[ -s "$resources/$file" ]] || fail "Missing resource $file"
done
plutil -lint "$resources"/*.lproj/*.strings

base="Nook-$version-macOS"
parent=$2
while [[ ! -e "$parent" ]]; do parent=$(dirname "$parent"); done
[[ "$(cd "$parent" && pwd -P)/" != "$app/"* ]] || fail "Use an output directory outside Nook.app"
mkdir -p "$2"
out=$(cd "$2" && pwd -P)
files=("$base.dmg" "$base.zip" SHA256SUMS.txt)
for name in "${files[@]}"; do
    [[ ! -e "$out/$name" && ! -L "$out/$name" ]] || fail "Already exists: $out/$name"
done

work=$(mktemp -d "$out/.package.XXXXXXXX")
volume="$work/mount"
cleanup() {
    # Never recursively remove a mounted filesystem after an interrupted build.
    if [[ -d "$volume" ]] && ! rmdir "$volume" 2>/dev/null; then
        hdiutil detach -quiet "$volume" || return 1
    fi
    rm -rf "$work"
}
trap cleanup EXIT
cd "$work"
verify_copy() {
    codesign --verify --strict --all-architectures "$1"
    diff -qr "$app" "$1"
}

ditto -c -k --keepParent --norsrc "$app" "$base.zip"
ditto -x -k "$base.zip" unpacked
verify_copy "$work/unpacked/Nook.app"

# Set the Finder icon on the volume itself. A source folder loses that flag.
size_kb=$(du -skA "$app" | cut -f1)
hdiutil create -quiet -size "$((size_kb / 1024 + 32))m" -fs HFS+ -volname Nook -nospotlight stage.dmg
mkdir "$volume"
hdiutil attach -quiet -nobrowse -noautoopen -mountpoint "$volume" stage.dmg
ditto --norsrc "$app" "$volume/Nook.app"
ln -s /Applications "$volume/Applications"
cp "$resources/Nook.icns" "$volume/.VolumeIcon.icns"
SetFile -a C "$volume"
hdiutil detach -quiet "$volume"

hdiutil convert -quiet stage.dmg -format UDZO -o "$base.dmg"
hdiutil verify -quiet "$base.dmg"
mkdir -p "$volume"
hdiutil attach -quiet -readonly -nobrowse -noautoopen -mountpoint "$volume" "$base.dmg"
verify_copy "$volume/Nook.app"
[[ $(readlink "$volume/Applications") == /Applications ]] || fail "Invalid Applications link"
[[ $(GetFileInfo -a "$volume") == *C* ]] || fail "Volume icon flag missing"
cmp "$resources/Nook.icns" "$volume/.VolumeIcon.icns"
hdiutil detach -quiet "$volume"

shasum -a 256 "$base.dmg" "$base.zip" > SHA256SUMS.txt
for name in "${files[@]}"; do
    mv -n "$name" "$out/"
    [[ ! -e "$name" ]] || fail "Already exists: $out/$name"
done
cd "$out"
shasum -a 256 -c SHA256SUMS.txt
