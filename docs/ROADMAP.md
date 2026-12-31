# Nook roadmap

**Nook 1.0.0** · [Performance measurements](PERFORMANCE.md) · [Installation and packaging](DISTRIBUTION.md)

Earlier work includes [settings and sound checks](STAGE-7.md), [cat and interaction checks](STAGE-6.md), [environment captures](STAGE-5.md), [lighting comparisons](STAGE-4.md), [furniture and editor checks](STAGE-3.md), [Stage 2 verification](STAGE-2.md) and [Stage 1 profiling](STAGE-1.md).

Use a focused branch and PR for each stage. Run the relevant checks, merge on GitHub with a merge commit and verify that the branch tip is part of main.

## 0. Concept and feasibility

- [x] Inspect the existing repository, Mac, Swift toolchain, Blender and USD tools.
- [x] Check public APIs and document risks for rendering, input, weather and macOS integrations.
- [x] Agree on the morning style and derive sunset, rainy night and the menu bar mockup.
- [x] Specify editable furniture, wall openings, persistence and visual acceptance checks.
- [x] Review the remaining concepts, deployment target, rendering experiment and editor design.

## 1. Native shell and render lifecycle

- [x] Build and run the Xcode project with its shared scheme and test target.
- [x] Add the status item, borderless panel, pinning, dismissal and display controls.
- [x] Render a 3D workstation through an orthographic camera. Check orbit, reset and picking.
- [x] Capture the real panel and verify hidden rendering in Instruments. Test simulated sleep and wake, panel placement on synthetic display bounds and repeated reopen.
- [ ] Repeat on two physical displays, across full-screen Spaces and after hardware sleep.

## 2. Editable shell

- [x] Build the floor, two walls with real openings, a movable frame, a layered skyline and initial daylight.
- [x] Add a versioned layout, snapping, placement previews, undo, redo, automatic saves and recovery.
- [x] Exercise the editor with six movable low-poly furniture groups and a window catalog entry.
- [x] Add a second window, reject overlap, transfer between walls, remove both, undo and relaunch with a saved layout.
- [x] Check lighting, seams, contact, parallax, a static rain mask and camera limits. Test invalid data and future schemas.
- [x] Verify a calibrated [Blender export](FIXTURE.md) in RealityKit.

## 3. Furniture and editor

- [x] Refine the workstation, bed, chair, lamps and plants against the morning reference.
- [x] Compare three [Blender imports](DECOR.md) with the procedural furniture at panel size and maximum zoom.
- [x] Separate the print, peripherals, lamps and bedding. Add support transfers, group dragging and fine positioning.
- [x] Check duplicate chairs, nested moves, deletion, undo, invalid supports, wall conflicts and lamp response.
- [x] Migrate original rooms, preserve backups and test switching, renaming, archiving and restoring layouts.

## 4. Lighting and materials

- [x] Compare fixed morning, sunset and rainy night presets with the three references and a sleeping cat pose.
- [x] Build shadows from movable geometry, window masks, contact shading and local light pools.
- [x] Filter the materials and city layers, add rain on the glass and retain 4× MSAA.
- [x] Check Metal bloom, alpha coverage, GPU cost and public depth output availability.
- [x] Exercise a moved desk, two windows, a single right opening, no windows and removed lamps. Record [captures and timings](STAGE-4.md).

## 5. Living environment

- [x] Drive sunlight, indirect light and city colors from live, fixed and accelerated clocks.
- [x] Add opt-in weather, city search, a single location fix, per-location caching and independent weather overrides.
- [x] Animate the skyline, precipitation, wind, dust, steam, computer and occasional events.
- [x] Exercise polar dates, seasonal daylight, DST, stale responses, denial, long hidden intervals and moving or removing windows. See [Stage 5 results](STAGE-5.md).

## 6. Interaction and pet

- [x] Add pointer-centered zoom, follow mode, live picking and hover. Reserve placement for Edit.
- [x] Switch individual lamps, monitor images, record players, curtains and string lights.
- [x] Animate the cat, vary its coat and plan movement from the current layout.
- [x] Exercise seeded behavior, blocked paths, unreachable perches, moving furniture and removed supports. [Stage 6 checks](STAGE-6.md) include movement captures and frame counts.

## 7. System features and personalization

- [x] Add an English and Russian settings window, appearance variants, graphics options and persistent preferences.
- [x] Provide optional login registration and six independent local integrations with per-item overrides.
- [x] Mix nine effects with master and individual controls, camera-relative stereo, previews and an initially silent room.
- [x] Check [sandbox sensor availability, offline audio, both languages and fallback behavior](STAGE-7.md). Login registration and Focus changes use controlled tests. Live approval and revocation remain distribution checks.

## 8. Profiling and release

- [x] Measure frame intervals, CPU, GPU time, footprint and reopen latency at full resolution, including a busy rainy layout and 90 seconds hidden. See the [performance report](PERFORMANCE.md).
- [x] Test hidden and paused rendering, wake, changes to a static scene, atlas reclamation and recovery. Compare the room with the previous build and the concepts.
- [x] Prepare the app icon, universal app, DMG, ZIP, checksums and installation guide. Review assets, weather credits and ad hoc signing.
- [ ] Meet the 250 MB target while visible and consistently reopen within 200 ms after extended idle.
- [ ] Verify on Intel and a separate macOS account. Developer ID signing, notarization and a quarantined download test remain open.

## Evidence for visual changes

Build and run the app after every visual stage. Capture the actual panel at 480 × 480 pt and record display scale. Lock the camera, layout, time, weather and pose for comparisons. Include a detail crop, the relevant concept, known differences and measurements in the PR. Run Swift Testing or XCTest for affected logic. A passing build alone cannot establish visual quality.
