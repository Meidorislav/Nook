# Nook

A small 3D programmer’s apartment for the macOS menu bar, built with AppKit, SwiftUI, RealityKit and MetalKit.

**Stage 1 · Native prototype.** The working scene is a low-poly workstation. The full room, windows and editor are planned for later stages.

<img src="docs/screenshots/stage-1.png" width="480" alt="Nook running on macOS with a modern desktop PC, blue chair and potted plant">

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

## Tests

Use the same developer directory as above. The Xcode test host briefly opens the panel on a logged-in Mac with Metal.

```sh
xcodebuild -project Nook.xcodeproj -scheme Nook -configuration Debug \
  -destination 'platform=macOS,arch=arm64' -derivedDataPath .build/xcode test
```

For a quick command-line build, use `swift build`. With full Xcode, `swift test` runs the tests that do not require the application host. See [Stage 1 results](docs/STAGE-1.md) for profiling and known limitations.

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
