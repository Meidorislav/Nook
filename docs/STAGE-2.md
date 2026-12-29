# Stage 2 verification

The captures below show the real macOS panel at 480 × 480 pt on a 2× Retina display. The Metal viewport is 960 × 880 px. An optimized local review harness used a temporary document directory, additional frame timing and window-only capture. The Release app was tested separately with pointer input and a full process restart.

| Approved morning | Stage 2 at reset |
| --- | --- |
| ![Reference room](../Assets/References/morning.png) | ![Nook with one window](screenshots/stage-2.png) |

## Visual review

The starter room is 4.2 m square with two 2.65 m walls. The initial orthographic camera looks down at about 26° from an azimuth of 50°. The chair was offset to expose both fan rings. Enlarging the furniture and deepening the folds in the duvet improved the silhouettes at panel size. The camera backs out at steep angles to keep the top of the walls visible until the user zooms in.

<img src="screenshots/stage-2-desk.png" width="480" alt="Detail view with the lamp, code display, compact keyboard, mug and tower">

The detail capture uses a 2.5 m vertical span and a test camera target centered on the workstation. The current view is crisper than the concept. The window is narrower relative to the wall and the light patch on the floor is smaller. The print is part of the unbroken right wall finish. The rug is empty pending the cat pose in stage 4.

| Window transferred | Two openings |
| --- | --- |
| ![Right window](screenshots/stage-2-right.png) | ![Both windows](screenshots/stage-2-both.png) |
| Both walls closed | Static rain boundary test |
| ![Lamp light only](screenshots/stage-2-closed.png) | ![Streaks confined to the two panes](screenshots/stage-2-mask.png) |

These four captures are reduced to 480 px. The city uses three layers with different parallax rates and separate crops for the two walls. The test rain overlay stays fixed to each opening and is disabled in normal use. The camera was also checked at 0.30 and 1.27 radians of azimuth and 0.23 and 0.91 radians of elevation.

The six furniture groups use original procedural meshes and filtered color maps. The room uses unlit RealityKit materials with generated lighting. Moving furniture updates floor contacts. Moving a lamp or window also updates the walls. Sun patches trace back through the window and its central rail. Direct light vanishes with the last window. This first lighting pass approximates contact shadows and lamp spill. It does not yet cast detailed shadows from furniture, change time of day or apply bloom. See the [Blender calibration](FIXTURE.md) for the separate USDZ test and validator diagnostic.

## Functional checks

- The [Xcode test command](../README.md#tests) passed 33 tests in eight suites on macOS 26.7.3, Apple A18 Pro and Xcode 27.3. SwiftPM passed the 32 tests independent of the app host. The Release app passed local ad hoc signature verification.
- In the running Release app, dragging a window across the corner closed the original opening. Moving and rotating a chair updated the floor. Dragging it into the desk showed an error and retained the previous position. Adding a second window through the catalog succeeded. After relaunch, both windows and the rotated chair matched the saved layout.
- Dragging a window onto the other opening was rejected. Removing both left intact walls and illuminated lamps, monitor and fans. Undo restored a window. Restore starter room returned the original composition.
- Automated checks cover every starter pick, grip height, snapping, bounds, duplicate furniture, preview rollback, shadow movement, history, atomic saves, damaged data and future schemas. The center menu can select occluded items. Picking uses the group bounds, so clicks through gaps such as the space between table legs may select the group.
- The prototype supports one layout, one frame per wall and grouped accessories. Independent props, alternate frame sizes and multiple named layouts remain future work.

## Timing sample

An optimized review run recorded 64 submissions in a one-second sample at the 60 fps setting and 31 at the 30 fps setting with a 400 pt panel. The requested frame rate is a preference. Creating the second window took 48 ms in that run, including rendering resource preparation and the save. Edits rebuild the affected surfaces on the main thread at release, so larger layouts may need background preparation. During dragging the app updates the preview only.

Three warm reopens took 109, 140 and 89 ms from show to first drawable presentation. The submission count stayed unchanged during three one-second hidden intervals and simulated display sleep. These short checks do not replace the sustained performance and power measurements planned for stage 8.
