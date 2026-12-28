# Nook roadmap

**Current stage — 0.** The morning reference is approved. The architecture and feasibility proposal await review. No application code or production models exist yet.

Each stage has a specific check before the next stage begins. Use a focused branch and PR, run the relevant checks, then verify the merge. A documentation merge records the proposal. Implementation starts after agreement on the architecture and technical limits.

## 0. Concept and feasibility

- [x] Inspect the existing repository, Mac, Swift toolchain, Blender and USD tools.
- [x] Check public APIs and document risks for rendering, input, weather and macOS integrations.
- [x] Agree on the morning style and derive sunset, rainy night and the menu bar mockup.
- [x] Specify editable furniture, wall openings, persistence and visual acceptance checks.
- [ ] Review the remaining concepts, deployment target, rendering experiment and editor design.

## 1. Native shell and render lifecycle

Select full Xcode and verify the Metal compiler and Instruments. Create an Xcode project and test target. Implement the status item, panel, pinning and dismissal. Display real geometry through the orthographic camera.

**Check** — test open, close, pin, outside click, display changes, sleep and repeated reopen. Record a screenshot and a trace showing that frame submissions stop when hidden. Confirm the camera and picking approach on overlapping geometry.

## 2. Editable shell

Build the floor, two walls, one window module, skyline and initial daylight. Introduce a versioned layout, the editor preview and undo. Use a simple movable object to test contact and scale. Prove the Blender export path with a calibrated fixture.

**Check** — add a second window, move it across walls, reject overlap, remove both and undo. Check seams, light leaks, parallax, rain masks and collisions across the orbit. Save, relaunch and compare layouts. Test malformed data, unsupported versions and recovery.

## 3. Furniture and editor

Build the modern workstation and chair first, then bed, lamp, plant, poster and rug. Import each model into RealityKit. Add catalog placement, rotation, deletion, support relationships, multiple layouts and reset. Add optional decor in small groups.

**Check** — duplicate the chair, move the desk with its accessories, delete and undo the group. Reject invalid support and overlap. Verify selection, persistence, material response and visual quality at panel size and maximum zoom.

## 4. Lighting and materials

Match the three reference frames with fixed time presets and a static cat pose. Test filtered materials, sun masks, shadows, local lighting, sky fill, rain glass, antialiasing and subtle bloom. Evaluate depth-dependent effects separately.

**Check** — compare real captures side by side with the references. Repeat with rearranged furniture and windows. Measure each effect's cost. Discuss alternative rendering if fidelity or performance falls short.

## 5. Living environment

Connect time, weather, the cache and location controls. Animate the city and room. Add rare events, fixed presets and accelerated time.

**Check** — exercise seasonal transitions, polar day and night, daylight saving changes, offline starts, stale data, denied location, manual overrides and long hidden intervals. Verify that rain stays outside and stops when the last window is removed.

## 6. Interaction and pet

Complete camera gestures, hover, object interactions, the cat rig and autonomous movement. Keep editing and viewing input separate.

**Check** — test all state transitions with reproducible random seeds, obstructed paths, unreachable perches, moving furniture and removing a support. Capture real movement at target frame rates.

## 7. System features and personalization

Add localized settings, optional login registration, opt-in system signals, sound controls and appearance variants. Confirm capability and privacy behavior in a signed sandbox.

**Check** — test each permission and opt-out independently, initial silence, login registration changes, both languages, focus filters and manual overrides. Verify graceful behavior without weather access or any integrations.

## 8. Profiling and release

Profile a Release build with Instruments and compare against the [performance targets](SPEC.md). Record the hardware, display scale, scene, weather, frame time distribution, CPU, GPU, footprint and warm reopen times. Include an extended hidden run and a busy rainy layout.

**Check** — run regression tests, verify installation on a clean account, review attribution and signing requirements, prepare the icon, app bundle, disk image and documentation. Record the actual signing and notarization status.

## Evidence for visual changes

Build and run the app after every visual stage. Capture the actual panel at 480 × 480 pt and record display scale. Lock the camera, layout, time, weather and pose for comparisons. Include a detail crop, the relevant concept, known differences and measurements in the PR. Run Swift Testing or XCTest for affected logic. A passing build alone cannot establish visual quality.
