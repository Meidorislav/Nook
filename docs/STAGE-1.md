# Stage 1 verification

The prototype runs as an accessory app with a template status item and a borderless panel. The screenshot below shows the real 480 × 480 pt panel on a 2× Retina display. The Metal viewport is 960 × 880 pixels. The remaining 40 pt are SwiftUI controls.

<img src="screenshots/stage-1.png" width="480" alt="The native workstation study running on macOS">

## Visual comparison

The [morning reference](../Assets/References/morning.png) informed the wide monitor, stylized code, two fan rings, blue chair, desk lamp, mug, plant and sun patches. The camera starts at about 55° azimuth and 32° elevation so the chair leaves both fans visible. Dragging rotates the projection around real geometry. The footer names the selected object. The prototype uses an independent clock and a display settings menu.

For the renderer test, Swift builds one mesh and one unlit material. The filtered 256 × 253 texture stores palette swatches, wood grain and fixed lighting on the floor and desk. The room still needs its walls, window, exterior, bed, cat and movable assets. The next stages must replace layout-dependent shadows when objects move. The current light is static and the edges are crisper than the target. No reference image is in the app bundle.

## Build and interaction

Tested on macOS 26.7.3, Apple A18 Pro, Xcode 27.3 (27C47), Swift 6.4.4 in Swift 5 mode and SDK 27.3. The separate Metal toolchain was installed and verified. Blender 5.3.0 and Apple USD Tools 0.25.2 remain available for the asset pipeline.

- The Release build passed local code signature verification. It uses ad hoc signing for development.
- The [Xcode test command](../README.md#tests) passed 14 tests across four suites. SwiftPM passed the 13 tests independent of the app host.
- The hosted test exercises toggle, pin policy, dismissal, pause and reopen. It sends sleep and wake notifications in process. Placement tests include a second display with negative coordinates.
- On the running app, changing to 400 pt resized the panel and its drawable. After a drag, selecting the monitor showed its name. Reset restored the original camera and picking the overlapping chair selected the chair. Switching to Finder stopped rendering on the unpinned panel.
- Verify physical monitor changes, sleep, pinch input and status-item mouse gestures on hardware before release. The tests exercise their underlying logic to varying degrees. There is no full hardware compatibility or sustained energy benchmark yet.

## Render measurements

A local instrumented build ran the same panel and renderer with an additional presentation callback and a timed show/hide sequence. Three 480 pt warm opens took **108, 134 and 104 ms** from the show call to the first positive drawable presentation timestamp. This excludes input delivery. A one-second sample saw 62 submissions at the 60 fps setting and 30 at the 30 fps setting. Submission counts can vary with timer scheduling.

A separate Instruments Metal System Trace run took 11.46 s. Its application command buffer table contained 1,108 submissions for the test process. The table below counts new command buffers within each pause, relative to trace start.

| Pause | Start (s) | End (s) | New command buffers |
| --- | ---: | ---: | ---: |
| Simulated screen sleep | 5.677 | 6.208 | 0 |
| Panel hidden, first cycle | 6.946 | 7.989 | 0 |
| Panel hidden, second cycle | 8.358 | 9.443 | 0 |
| Panel hidden, third cycle | 9.871 | 10.949 | 0 |

To repeat, profile the Nook process with Metal System Trace, open and hide the panel several times, then compare the Nook command buffer timeline with the `com.meidorislav.Nook` rendering log. Allow pending GPU work to finish. Keep raw system traces local.

Two checks caught visible issues. RealityKit took half the intended vertical span as its orthographic scale. A Metal layer under the SwiftUI host also started with zero contents scale despite a correctly sized drawable. The renderer sets both explicitly. The tests check the captured viewport against 11 pick locations and the live layer against the display scale.
