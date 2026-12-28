# Nook

A little 3D programmer’s apartment for the macOS menu bar. Move the desk, change the windows and watch the light move across the room.

**Stage 0 · Design proposal.** The images below are concept art and a desktop mockup. There is no runnable app yet.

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

The proposed baseline is Apple silicon and macOS 15 or later. Stage 1 needs full Xcode, the Metal compiler and Instruments. Check [Apple’s compatibility table](https://developer.apple.com/xcode/system-requirements) before selecting Xcode.

## Stage 0 environment

| Component | Observed on the development Mac |
| --- | --- |
| System | macOS 26.7.3 (25G342), arm64, Apple A18 Pro, Metal 4 |
| Swift | Apple Swift 6.3.3, Command Line Tools 26.6, macOS SDK 26.5 |
| Xcode | No full installation found. The selected tools lack xcodebuild support, metal and xctrace. |
| Asset tools | Blender 5.3.0 via Steam, Apple USD Tools 0.25.2 |

[Command Line Tools](https://developer.apple.com/documentation/xcode/installing-the-command-line-tools) were sufficient for SDK inspection. No application build, RealityKit visual test or Instruments measurement has run.

[MIT license](LICENSE)
