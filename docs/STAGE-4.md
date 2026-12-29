# Stage 4 · Lighting and materials

The lighting menu next to the pin switches between three fixed presets. The captures use the same starter document, reset camera and sleeping pose. They show the native panel at 480 × 480 pt on a 2× display, including the 960 × 880 px Metal viewport. A local optimized build captured its own window with a temporary layout store.

| Morning | Sunset | Rainy night |
| --- | --- | --- |
| ![Morning reference](../Assets/References/morning.png) | ![Sunset reference](../Assets/References/sunset.png) | ![Rainy night reference](../Assets/References/rainy-night.png) |
| ![Morning panel](screenshots/stage-4-morning.png) | ![Sunset panel](screenshots/stage-4-sunset.png) | ![Rainy night panel](screenshots/stage-4-rainy-night.png) |

Morning keeps the blue skyline, warm floorboards and teal bedding. A lower, warmer key lengthens the sunset projection. At night the windows add cool fill, pink and blue reflections and rain on the glass. The lamps, display and case fans contribute local light. Compared with the references, the monitor is larger and blocks more sun. Shadows on the starter floor break into smaller patches. The city has fewer light sources and the night lighting is softer around the work surface.

## Detail checks

| Filtered cloth, fur and floor | Desk lamp, glass and display |
| --- | --- |
| ![Cat on the woven rug](screenshots/stage-4-cat.png) | ![Workstation at night](screenshots/stage-4-desk.png) |

The capture harness centered the camera on each subject at maximum zoom. The sleeping cat is an original 396-triangle mesh. Its paws, stripes, ears and tail are separate facets. The rug carries it when moved. Dragging the cat alone can transfer it to another suitable surface. Existing saved layouts keep their original contents.

## Layout checks

| Both windows in rain | Right window and moved desk at sunset |
| --- | --- |
| ![Separate panes with their own rain](screenshots/stage-4-both.png) | ![Light and chair shadow on the opposite side](screenshots/stage-4-moved.png) |
| No windows | No windows or lamps |
| ![Closed plaster and warm light pools](screenshots/stage-4-closed.png) | ![Screen and PC still lit](screenshots/stage-4-dark.png) |

These four panel captures are reduced to 480 px. Adding a second window keeps the poster. Removing the left window moves the visible projection to the other side. Removing the last window eliminates city imagery, streaks and direct sunlight. Removing the lamps then leaves ambient light and the computer. The Release app also cycled through all three presets in a previously saved room. The original document and backup checksums stayed unchanged.

## Measurements

Apple A18 Pro, macOS 26.7.3, Xcode 27.3. The [test commands](../README.md#tests) passed with 60 hosted Xcode tests and 59 SwiftPM tests. The Release app passed local signature verification.

| Check | Result |
| --- | --- |
| Warm reopen to first presented drawable | 118, 108 and 116 ms |
| Three hidden samples and simulated display sleep | Zero new submissions |
| Short one-second submission counts | 64 at 480 pt with 60 fps requested, 31 at 400 pt with 30 fps requested |
| First switch to sunset and rainy night | 65 and 67 ms to prepare and apply the scene |
| Second window in rain and desk move at sunset | 48 and 54 ms including the edit |
| Metal finish pass at 960 × 880 | About 0.61 ms median GPU time for each preset |

The GPU measurement used a fixed input texture, 20 warm-up frames and 120 timed samples per preset. It excludes RealityRenderer. The scene measurements include multiple effects together. These short checks do not establish sustained frame pacing. Shader setup can take up to about 250 ms on first use in the isolated benchmark.

## Boundaries

- The [lighting model](RENDERING.md#stage-4-implementation) regenerates on release, undo, redo, layout switch and preset change. Preview uses the previous light until drop. Sunlight uses geometry-based depth maps. Local lamp shadows and reflections use approximate falloff and footprints.
- The current macOS 27.3 SDK descriptor for RealityRenderer camera output supplies color textures and viewports. Depth-dependent blur and screen-space reflection remain outside this path. The Metal pass uses only color and coverage.
- Rain and the cat pose are static. Real weather, automatic time transitions and animation remain on the [roadmap](ROADMAP.md).
