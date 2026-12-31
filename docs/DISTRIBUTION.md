# Installing and packaging Nook

## Install

1. Download the disk image from [GitHub Releases](https://github.com/Meidorislav/Nook/releases). Check the signing notes for that version. A build with an ad hoc signature lacks a verified developer identity and Gatekeeper may block it.
2. Open the DMG and drag **Nook** onto **Applications**. If updating, quit the previous version using its menu bar icon before replacing it.
3. Eject the image and open Nook from Applications. Click the house in the menu bar. Right-click it for Settings and Quit.

The ZIP contains the same app. Extract it and move Nook.app to Applications. To verify both downloads, place the DMG, ZIP and SHA256SUMS.txt in a single directory and run `shasum -a 256 -c SHA256SUMS.txt` there. For one file, compare its `shasum -a 256` output to the matching line in SHA256SUMS.txt.

## Build the packages

Use macOS with full Xcode. From a clean checkout, build the Release scheme for both architectures and package it with the stock developer tools.

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
xcodebuild -project Nook.xcodeproj -scheme Nook -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath .build/distribution \
  ONLY_ACTIVE_ARCH=NO build
Scripts/package-release.sh .build/distribution/Build/Products/Release/Nook.app .build/packages
```

The script takes a signed Nook.app and an output directory. It reads the version from Info.plist and refuses to replace existing artifacts. Use a fresh directory for each release.

- The preflight checks the bundle identifier, both architecture slices, code signature, icon, localizations, Focus metadata, models, theme previews and audio.
- The script extracts the ZIP and mounts the compressed DMG read-only. It compares both copies with the input app and verifies the signatures. It also checks the Applications link and the volume icon. Packaging requires no Finder automation.
- Publish the versioned DMG, ZIP and SHA256SUMS.txt together. Image creation times and volume identifiers can vary between runs. Keep the checksums from the exact published run.

The script preserves the input app signature. It does not sign the disk image, submit builds for notarization or establish Gatekeeper acceptance. If signing or stapling changes any artifact after packaging, verify it again and regenerate its checksum before publication.

## 1.0.0 verification

Build 9 includes arm64 and x86_64 slices. The app has an ad hoc signature and the disk image is unsigned. No Developer ID certificate was available for signing or notarization.

The app copied from the read-only DMG matched the Release product. On Apple silicon it opened the room, entered editing, displayed the item catalog and returned to view mode. A second test copy used a temporary home and a distinct bundle identifier to check fresh preferences and the offline starter room. The original layout and backup retained their checksums. A separate macOS account, Intel hardware and Gatekeeper handling of a quarantined download remain untested.
