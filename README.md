# Nook

A small 3D programmer’s apartment for the macOS menu bar, built with AppKit, SwiftUI, RealityKit and MetalKit.

**Stage 6 · Meet the cat.** A ginger tabby sleeps on the rug, wakes up to play and finds a way onto the bed. Move the desk away from the window and the cat can climb onto the sill to watch the rain.

| Morning | Say hello | Rain at the window |
| --- | --- | --- |
| ![Starter room](docs/screenshots/stage-6-room.png) | ![Ginger tabby looking toward the camera](docs/screenshots/stage-6-hello.png) | ![Cat beside rain on the glass](docs/screenshots/stage-6-window-detail.png) |

[Download a macOS preview](https://github.com/Meidorislav/Nook/releases) or build from source. Preview builds are ad hoc signed and lack Apple notarization. macOS may block a downloaded app.

## Run on macOS

Use Apple silicon, macOS 15 or later and full Xcode. Open `Nook.xcodeproj`, select **Nook** and run on **My Mac**. Alternatively, from the repository root run the following in a shell.

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
xcodebuild -project Nook.xcodeproj -scheme Nook -configuration Release \
  -destination 'platform=macOS,arch=arm64' -derivedDataPath .build/xcode build
open .build/xcode/Build/Products/Release/Nook.app --args --show
```

- Click the house in the menu bar to show or hide Nook. Right-click for Pin Window and Quit. An unpinned panel closes when you click outside it.
- Drag to orbit and pinch to zoom. Double-click empty space or use the reset button to restore the camera. Click an object to see its name in the footer.
- Use the sun icon beside the pin for **Morning**, **Sunset** and **Rainy night**. Choose **Live time & automatic weather** to clear these overrides.
- Use the gear for 400, 480 or 560 pt panels and 30 or 60 fps. Display choices last until quit.

## Meet the cat

- If the room has no cat, click the paw to add one. Hover near the cat to catch its eye. Click to say hello or double-click to follow. Pinch to frame a close-up.
- Open the paw menu for **Play**, **Explore**, **Nap at home**, **Visit** and **Coat**. Choose ginger, silver or tuxedo. With several cats, choose which one explores. The others rest.
- **Visit** lists reachable surfaces. Keep space beside a chair for takeoff and clear the landing area. The starter desk occupies the windowsill. Moving it can give the cat a new view.
- Switch to Edit to move the cat’s home. Its travels leave your saved layout untouched.

## Switches

Click a lamp to switch it on or off. Click the monitor to cycle through code, a sunset and sleep. Add a **Turntable** from **Decor** and click to start or stop the record. Playback is silent.

Select a window in Edit and open the center menu to add **Curtains** or **String lights**. In the regular view, click the fabric to draw it or the strand to cycle between warm, colorful and off. These attachments move with the window. Switch positions last for the current room session.

## Time and weather

Click the weather or clock along the bottom edge. Choose **Live** to follow the clock, **Fixed** to scrub through a day or **Demo ×360** to speed up time. Weather can follow the selected city or stay on any of eight conditions. Strong wind works independently. Storm lighting is opt-in. Pause room and city motion to keep the view still while the clock runs.

Nook starts offline with local time and daylight from 06:00 to 18:00. Choose **Connect local weather** to search for a city or request one location fix. Search sends only submitted queries. Weather requests send coordinates rounded to 0.01°. Nook uses the city's time zone, sunrise and sunset when available. It keeps recent readings locally, refreshes about every 30 minutes while visible and shows the age of stale data in settings. Choose **Go offline** to forget the location and cache. Time and weather overrides last until quit.

Weather scenes interpret data from [Open-Meteo](https://open-meteo.com/). City names come from [GeoNames](https://www.geonames.org/). See [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) and the [service and privacy notes](docs/PLATFORM.md#location-weather-and-daylight).

## Edit the room

Click the pencil, then drag an object or pick it from the center menu. Drag empty space to orbit. The outline turns red when a placement is invalid. Press Escape during a drag to cancel.

- Choose **Add** for furniture, workstation parts, decor, bedding, windows and posters. Select a surface first to try placing an item there. Select a book before adding another to stack them.
- Choose **Add → Decor → Cat** to place another cat on a rug, a clear desk or the floor.
- Drag an item to a compatible surface or choose **Move to** from the center menu. Use **Nudge** or the arrow keys for fine adjustments. Attached items move in 1 cm steps along their support. Floor and wall items move in 5 cm steps.
- Drag a desk to carry its contents. Hold **Option** while starting a drag on any accessory to move its entire group. Move the desk mat alone to carry just the objects on it.
- Rotate furniture in quarter turns. Mattresses and duvets snap to matching supports and turn in half turns when clear. Move a window or poster along the wall, drag across the corner or use the two arrows to switch walls. Each wall fits one window.
- Use the trash button to remove a selection. Confirm group removal when other items depend on it. Undo restores the whole group. **Add → Restore starter room** can also be undone. Click the checkmark to leave Edit.
- Click the stack icon in Edit to duplicate, rename or switch layouts. Inactive copies can move to Trash and be restored. Switching layouts clears the undo history.

Nook saves the original layout to `~/Library/Application Support/Nook/room.json` and keeps copies in `Layouts/` beside it. Each layout has its own backup. Existing rooms gain editable accessories on load. The first saved edit backs up the old file. Add the book, succulent or headphones from **Add → Decor** in an existing room.

## Tests

Use the same developer directory as above. The Xcode test host briefly opens the panel on a logged-in Mac with Metal.

```sh
xcodebuild -project Nook.xcodeproj -scheme Nook -configuration Debug \
  -destination 'platform=macOS,arch=arm64' -derivedDataPath .build/xcode test
```

For a quick command-line build, use `swift build`. With full Xcode, `swift test` runs the tests that do not require the application host. See [Stage 6 results](docs/STAGE-6.md) for visual comparisons, checks and current limitations. [Stage 1](docs/STAGE-1.md) contains the original Metal trace results.

## Concept art

These images illustrate the intended complete room and menu bar interface.

| [Sunny morning](Assets/References/morning.png) | [Golden sunset](Assets/References/sunset.png) | [Rainy night](Assets/References/rainy-night.png) |
| --- | --- | --- |
| ![Morning light across the desk and rug](Assets/References/morning.png) | ![Golden light on the bed](Assets/References/sunset.png) | ![Rain on the glass and neon outside](Assets/References/rainy-night.png) |

[![Proposed menu bar panel with Edit and Pin controls](Assets/References/menu-bar.png)](Assets/References/menu-bar.png)

## Design and engineering

- [Product specification](docs/SPEC.md) and [roadmap](docs/ROADMAP.md)
- [App architecture and editable rooms](docs/ARCHITECTURE.md)
- [RealityKit and Metal rendering](docs/RENDERING.md)
- [Blender and USDZ quality checks](docs/ASSETS.md) and [desk accessories](docs/DECOR.md)
- [macOS integrations and weather](docs/PLATFORM.md)
- [ImageGen prompts](Assets/References/PROMPTS.md)

[MIT license](LICENSE)
