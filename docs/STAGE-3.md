# Stage 3 · Furniture and editor verification

The starter room has 21 editable objects. The catalog has 22 kinds, including the optional headphones. The comparison uses the default camera and fixed morning light. The panel was captured at 480 × 480 pt on a 2× display with a 960 × 880 px Metal viewport.

| Morning concept | Stage 2 panel | Stage 3 panel |
| --- | --- | --- |
| ![Reference with a sunlit desk and low bed](../Assets/References/morning.png) | ![Previous grouped furniture](screenshots/stage-2.png) | ![Furniture with individual accessories](screenshots/stage-3.png) |

The blue chair, thin monitor, twin PC fans, red mug, angular foliage and turquoise duvet preserve the main color blocks. The plant has folded leaves and a tapered pot. The wall print is a separate taped sheet. The render still looks sharper than the reference, particularly on the bedding. The morning light has less contrast and the cast shadows are simpler. The static cat, lighting presets and final material work belong to [Stage 4](ROADMAP.md#4-lighting-and-materials).

## Details at maximum zoom

The capture harness centered the camera on each subject at the normal zoom limit. The left image includes headphones added through the editor. Open either image at full resolution to inspect the geometry.

| Workstation | Bedding and bedside lamp |
| --- | --- |
| ![Keycaps, lamp hinges, coffee, fan blades and three Blender imports](screenshots/stage-3-desk.png) | ![Pillow seam, folded duvet, hem and drawer pull](screenshots/stage-3-bed.png) |

The [three Blender models](DECOR.md) use the same meter scale as the procedural furniture. RealityKit import tests check the texture, dimensions, floor contact and rotated bounds. The 17 procedural furniture and accessory meshes are tested for collapsed triangles and support clearance. The duvet hem extends below the mattress and clears the floor.

## Rearrangement

| Second opening in the panel | Rearranged scene rendered offscreen |
| --- | --- |
| ![New window beside the poster](screenshots/stage-3-windows.png) | ![Moved workstation and mug on the nightstand](screenshots/stage-3-moved.png) |

The second window fits beside the print. In the right image, the desk carries the keyboard, mouse, lamp, headphones, computer, plant and book. The monitor has a new local offset. The mug sits beside the lamp on the nightstand. The offscreen check uses the same RealityRenderer scene with a solid background and no panel controls.

## Checks on Apple silicon

- [Build and test commands](../README.md#tests) passed with 50 Xcode tests and 49 SwiftPM tests. The additional hosted test exercises the panel lifecycle. The signed local Release bundle passed strict code signature verification and contains all three USDZ files.
- Tests cover duplicate chairs, nested transfers, group preview, cancellation, deletion, undo, support cycles, collisions, wall openings, changing light, migration and save recovery. A failed render leaves the previous layout selected.
- In an isolated copy of the app, dragging the mug moved it independently. Duplicating the room, moving the book in the copy and reopening the original preserved the original book position. Reopening the app retained both entries. The layout dialog blocked arrow-key edits and Escape closed it.
- A schema 1 test room with six groups opened as 18 items. Its group positions, rotations and window were preserved. The optional book and succulent appear in fresh rooms and remain available through Add in migrated rooms.
- The instrumented panel took 112–117 ms from warm reopen to presentation across three runs. Hidden intervals and simulated sleep produced zero new frame submissions. Short samples counted 64 submissions at the 60 fps setting and 30 at the 30 fps setting. Adding a second window took about 23 ms. These are local observations from a short run. Sustained frame pacing and energy measurements remain open.

## Placement limits

Mattresses snap to frames and duvets to mattresses. A pillow can block flipping a duvet. Move it first or turn the mattress with both items attached. Headphones and their stand form one catalog item. Placement uses conservative rectangular bounds, so some visually plausible gaps are too narrow. The editor previews the window outline during a drag and rebuilds the opening and light on release.
