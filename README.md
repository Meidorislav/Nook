# Nook

A small 3D programmer’s apartment for the macOS menu bar, built with AppKit, SwiftUI, RealityKit and MetalKit.

**Stage 4 · Lighting and materials.** Watch warm sunlight cross the floor, then switch to a rainy city at night. Move the desk, lamps or windows to see the light change. Save different arrangements as named layouts.

| Morning | Sunset | Rainy night |
| --- | --- | --- |
| ![Sunlit room with a sleeping tabby](docs/screenshots/stage-4-morning.png) | ![Golden light on the right wall](docs/screenshots/stage-4-sunset.png) | ![Warm desk lamp and neon city through rain](docs/screenshots/stage-4-rainy-night.png) |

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
- Click the lighting icon beside the pin to choose **Morning**, **Sunset** or **Rainy night**. The lighting stays in effect across layouts until quit. The presets and rain are static.
- Use the gear for 400, 480 or 560 pt panels and 30 or 60 fps. Display choices last until quit.

## Edit the room

Click the pencil, then drag an object or pick it from the center menu. Drag empty space to orbit. The outline turns red when a placement is invalid. Press Escape during a drag to cancel.

- Choose **Add** for furniture, workstation parts, decor, bedding, windows and posters. Select a surface first to try placing an item there. Select a book before adding another to stack them.
- A sleeping cat rests on the starter rug. In an existing room, use **Add → Decor → Sleeping cat**. Place it on the rug, a clear desk or the floor.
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

For a quick command-line build, use `swift build`. With full Xcode, `swift test` runs the tests that do not require the application host. See [Stage 4 results](docs/STAGE-4.md) for visual comparisons, checks and current limitations. [Stage 1](docs/STAGE-1.md) contains the original Metal trace results.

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
