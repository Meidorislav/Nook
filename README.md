<p align="center"><img src="Assets/Icon/Nook.png" width="128" alt="A sleeping ginger cat in a sunlit room"></p>

<h1 align="center">Nook</h1>
<p align="center">A little 3D room that lives in your Mac’s menu bar.</p>

<p align="center">
  <a href="https://github.com/Meidorislav/Nook/releases/latest"><strong>Download for macOS</strong></a> ·
  <a href="docs/DISTRIBUTION.md">Installation</a> ·
  <a href="docs/PERFORMANCE.md">Performance</a>
</p>

Click the house to look in on your cat. Move the desk closer to the window, turn on a lamp or listen to the rain. Pin the room beside your work, or close it to stop rendering.

| Classic | Coastal | Sakura |
| --- | --- | --- |
| ![Warm wood and a green quilt](docs/screenshots/classic.png) | ![Blue walls and an orange quilt](docs/screenshots/coastal.png) | ![Pink plaster and a lilac quilt](docs/screenshots/sakura.png) |

## Install

Download the DMG from [GitHub Releases](https://github.com/Meidorislav/Nook/releases/latest). Open it, drag **Nook** to **Applications**, eject the disk image and launch Nook. Look for the house in the menu bar. Nook has no Dock icon.

Requires macOS 15 or later and Metal. The app includes Apple silicon and Intel binaries. Testing was on Apple silicon. The current build is ad hoc signed and lacks Apple notarization. Gatekeeper may block the download. You can also [build from source](#build-from-source).

## Explore

- **Move around.** Drag empty space to orbit and pinch to zoom. Double-click empty space to restore your camera.
- **Meet the cat.** Click to say hello or double-click to follow. Use the paw menu to play, change its coat or send it to a reachable perch. Move the desk away from the window to make room on the sill.
- **Set the mood.** Try Morning, Sunset or Rainy night from the sun menu. Click the clock to follow local time, choose an hour or speed up a whole day.
- **Use the room.** Click a lamp, monitor, turntable, curtain or string of lights. Right-click the house for Settings, pinning and Quit. An unpinned room closes when you click outside.

## Arrange your room

Click the pencil to edit. Drag a piece of furniture to move everything resting on it. Hold **Option** while dragging an accessory to move its entire group. A red outline means the item needs a different spot.

Choose **Add** for furniture, computer parts, bedding, plants, posters, windows and cats. Use the center menu to select a small object, change its support or add curtains and string lights to a window. Drag a window across the corner to change walls. Each wall fits one window.

Use the arrows to rotate, the trash button to remove and the checkmark to finish. Undo restores a removed group or a reset to the starter room. Use the stack icon to duplicate, rename and switch layouts. Nook saves rooms and backups in `~/Library/Application Support/Nook/`.

## Make it yours

Open **Settings…** from the gear or by right-clicking the house. Choose English or Russian, set launch at login and pick a panel size. Themes change finishes without moving furniture. Graphics offers 60 and 30 fps, antialiasing, shadows, particles and glow.

| Appearance | Sound |
| --- | --- |
| ![Room themes and lighting](docs/screenshots/appearance.png) | ![Nine independent sound controls](docs/screenshots/sound.png) |

Sound starts off. Preview each of the nine effects or enable **Room sound** for a camera-relative stereo mix. Try drawing the curtains on a rainy night. The rain softens and the purring stays close to the cat.

## Privacy and integrations

Nook starts offline. Each [macOS integration](docs/PLATFORM.md) is optional. The monitor can follow an editor, browser or idle time. Fans can react to CPU load, lamps to power and decorative lights to a configured Focus filter. A supported media player’s output flag can spin the record even when muted. Click an automated device to take manual control. Nook reads no screen contents, keystrokes, audio samples or track names.

For local weather, search for a city or request one location fix. [Open-Meteo](https://open-meteo.com/) receives submitted searches and coordinates rounded to 0.01° for updates. Forecasts refresh about every 30 minutes while the room or Environment settings are open. **Go offline** clears the saved location and cache. Weather scenes interpret Open-Meteo data with city names from [GeoNames](https://www.geonames.org/) under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).

## Build from source

Open `Nook.xcodeproj` in Xcode and run the **Nook** scheme on **My Mac**, or use the following commands from the repository root.

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
xcodebuild -project Nook.xcodeproj -scheme Nook -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath .build/distribution build
open .build/distribution/Build/Products/Release/Nook.app --args --show
```

## Tests

Use the same developer directory. The Xcode test host briefly opens the panel on a logged-in Mac with Metal. SwiftPM runs the subset that does not require the app host.

```sh
xcodebuild -project Nook.xcodeproj -scheme Nook -configuration Debug \
  -destination 'platform=macOS' -derivedDataPath .build/xcode test
xcrun swift test
```

[Architecture](docs/ARCHITECTURE.md) · [Rendering](docs/RENDERING.md) · [3D assets](docs/ASSETS.md) · [Packaging](docs/DISTRIBUTION.md) · [MIT license](LICENSE)
