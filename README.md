# Nook

A small 3D programmer’s apartment for the macOS menu bar, built with AppKit, SwiftUI, RealityKit and MetalKit.

**Stage 2 · Editable room.** Arrange the furniture and windows in a sunny Tokyo apartment. The room uses original 3D meshes, a layered skyline and lighting that updates with the layout.

<img src="docs/screenshots/stage-2.png" width="480" alt="The Nook panel showing morning light, a Tokyo skyline, a modern workstation and a low bed">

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
- Use the gear for 400, 480 or 560 pt panels and 30 or 60 fps. Display choices last until quit.

## Edit the room

Click the pencil, then drag an object or pick it from the center menu. Drag empty space to orbit. The outline turns red when a placement is invalid. Press Escape during a drag to cancel.

- Use **Add** to place a desk, chair, plant, bed, nightstand, rug or window. A desk moves with its PC and accessories. The bedside lamp moves with its cabinet.
- Rotate furniture in quarter turns. Drag a window horizontally or vertically, drag across the corner or use the two arrows to switch walls. Each wall fits one frame. Removing the last window leaves the room lit by ambient and local light.
- Use the trash button to remove a selection. Undo and redo work within the current session. **Add → Restore starter room** can also be undone. Click the checkmark to leave Edit.

Changes save immediately to `~/Library/Application Support/Nook/room.json` with a backup alongside it. If loading fails and no compatible recovery is possible, Nook shows the starter room with editing disabled.

## Tests

Use the same developer directory as above. The Xcode test host briefly opens the panel on a logged-in Mac with Metal.

```sh
xcodebuild -project Nook.xcodeproj -scheme Nook -configuration Debug \
  -destination 'platform=macOS,arch=arm64' -derivedDataPath .build/xcode test
```

For a quick command-line build, use `swift build`. With full Xcode, `swift test` runs the tests that do not require the application host. See [Stage 2 results](docs/STAGE-2.md) for visual comparisons, checks and current limitations. [Stage 1](docs/STAGE-1.md) contains the original Metal trace results.

## Concept art

These images illustrate the intended complete room and menu bar interface.

| [Sunny morning](Assets/References/morning.png) | [Golden sunset](Assets/References/sunset.png) | [Rainy night](Assets/References/rainy-night.png) |
| --- | --- | --- |
| ![Morning light across the desk and rug](Assets/References/morning.png) | ![Golden light on the bed](Assets/References/sunset.png) | ![Rain on the glass and neon outside](Assets/References/rainy-night.png) |

[![Proposed menu bar panel with Edit and Pin controls](Assets/References/menu-bar.png)](Assets/References/menu-bar.png)

## Design and engineering

- [Product specification](docs/SPEC.md) and [roadmap](docs/ROADMAP.md)
- [App architecture and editable rooms](docs/ARCHITECTURE.md)
- [RealityKit and Metal feasibility](docs/RENDERING.md)
- [Blender and USDZ quality checks](docs/ASSETS.md)
- [macOS integrations and weather](docs/PLATFORM.md)
- [ImageGen prompts](Assets/References/PROMPTS.md)

[MIT license](LICENSE)
