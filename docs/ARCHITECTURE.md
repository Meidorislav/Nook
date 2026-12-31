# Nook architecture

Nook connects independently editable rooms to optional sound, system signals and user preferences. Keep the saved room independent of RealityKit. A layout must survive closing the panel, rebuilding the renderer, replacing an asset and loading a newer version of the app.

## Responsibility and lifetime

| Owner | Owns | Lifetime |
| --- | --- | --- |
| AppKit app delegate | Status item, panel controller, settings window and login registration | Process |
| SwiftUI views | Controls, accessibility, catalog, placement preview and settings | Window |
| Room document | Committed layout, independent object state and undoable edits | Selected room |
| Scene controller | Map of instance IDs to RealityKit entities, lighting, cameras and hit volumes | Loaded room |
| Frame driver | MetalKit drawable sizing, clock, render submissions and optional effects | Visible panel |
| Environment services | Weather cache, location, permission state and opt-in system observations | On demand |

Use the main actor for AppKit, scene mutation and presentation. Use cancellable Swift concurrency tasks for I/O and an actor for cache writes. Decode data away from the render loop. Ignore results for a previous room, city or presentation generation. Load USDZ asynchronously and share mesh and material resources. Keep per-instance switches independent.

## Rooms and editing

`Controls` owns the current history, selection and save status. Schema 2 stores a flat array of instances. Each child records its parent's UUID, local X/Z coordinates in meters and a relative quarter turn. `RoomLayout.pose(of:)` resolves the chain for rendering, hit testing, contact lighting and placement. A tower attached to a desk occupies the bay below the work surface. Wall items use wall, horizontal offset and bottom height.

`RoomView` projects the pointer onto eligible supports, excluding the moving subtree. Option selects the root. The preview moves the subtree together. Windows show a placement outline until release. Validation checks parent chains, footprints, wall clearance and height. The renderer prepares new resources before the editor commits a change. `RoomScene` caches source geometry and generates instance-specific shading. Walls can be reused when no sun is casting and all local and exterior sources are unchanged. The three small [USDZ models](DECOR.md) load synchronously on first use.

`LayoutStore` upgrades schema 1 in memory. The first save backs up the original bytes. Unknown kinds and future versions block editing. `RoomLibrary` indexes copies by UUID in `Layouts/index.json` and keeps the selected ID in preferences. Archiving changes the index and preserves both room files. The original and active layouts cannot be archived. Switching requires a successful load and render before replacing the history.

## View input and pet simulation

In View, the nearest ray hit wins. The cat’s live box replaces its home box. Chair seats and backrests leave a gap for picking the occupant. A second projection into the window plane separates fabric, glass and lights. `RoomSwitches` tracks controls by UUID, rolls back a failed render and resets on room changes. Opening, turning off or playing an object never adds an undo entry.

[CatNavigation](../Nook/CatNavigation.swift) builds a visibility graph per cat from the committed support poses, obstacles and jump clearances. Reachability starts at home. [CatBrain](../Nook/CatBrain.swift) chooses an action from visible time, weather, attention and a seed. A new command in flight waits for the current landing. A coat change transfers the running simulation to a new rig.

Entering Edit returns the cat to its saved placement and stops camera tracking. Moving a support carries the home with it. Deleting a visited object removes its destinations. Deleting a group that includes a saved cat removes that cat with the group and undo restores it.

## Lighting lifetime

The lighting preset persists in preferences. Changing it rebuilds the scene with the current layout, preserves selection and leaves the document and its history untouched. A failed refresh restores the previous preset. Schema 2 stores each cat’s home and optional coat. Window curtains and string lights are optional fields on the opening. Existing rooms keep their saved contents.

[Window projections](../Nook/Scene/WindowShadow.swift) and [surface lighting](../Nook/Scene/SurfaceLight.swift) use the same poses as the editor. Only a committed change rebuilds the lighting. During a drag, the preview carries the previous surface colors. The camera changes city parallax independently. [Rendering notes](RENDERING.md) cover the final GPU pass.

## Editing is part of the room model

The catalog describes a reusable asset by stable key, version, resource, dimensions in meters, permitted support types, footprint, attachment points, interaction targets, and optional light or pet anchors. Instances have distinct persistent IDs. The same chair can appear twice. An asset update must preserve its anchors or supply a migration.

A document stores a schema version, theme, shell dimensions, instances, per-instance variants and local placements. Store versioned Codable files in Application Support using atomic replacement, with a last good copy. Use UserDefaults for small preferences such as pinning, size, language and the selected layout ID. Keep the factory layout immutable. Preserve unknown asset records on load and surface a missing-item warning. Never overwrite an unreadable or newer document with defaults.

| Placement | Coordinates | Examples |
| --- | --- | --- |
| Floor | X/Z position and yaw, relative to the center of the finished floor | Bed, chair, desk, plant, rug |
| Wall | Wall ID, offset along the wall, height above floor, width and height from the asset | Poster, shelf, window opening |
| Surface | Parent instance ID, support ID and local offset and rotation | Monitor, mug, desk lamp |
| Attachment | Parent instance ID and named socket | Curtains on a window, blanket on a bed |

**Edit flow.** Select an item or drag a new one from the catalog. Cast a ray from the current camera to the eligible support. Preview snapping and rotation. Mark invalid placement with a reason. Validate support bounds, overlap, headroom, parent cycles and wall keep-out zones before applying one command. A rug may sit under a chair. Two solid chairs cannot share a footprint. Cancel restores the original state. Moving a parent moves its children. Removing it previews the affected group and returns the group to the catalog in one reversible operation. Allow individual child removal as well.

After each commit, update the affected entities, light positions, collision volumes, navigation and pet destinations. Save only valid states. Undo and redo operate on the full change including children. A failed save keeps the edit visible and reports the failure. Switching layouts with pending changes requires saving or explicitly discarding them.

## Windows change the shell

Treat a window as a wall opening plus a reusable frame, glass, optional attachments and an exterior view. The starter shell has two independently editable walls. Permit zero or multiple windows, including windows on both walls.

1. Project a proposed opening into wall coordinates. Reserve space for posts, trim and the entire frame. Reject overlapping openings and conflicts with mounted decorations. Allow furniture below a sill when clear.
2. Split the wall at the sorted edges of its openings. Emit front and back faces only for solid cells, with returns around the openings and matching collision surfaces. Derive UVs from wall coordinates so that plaster stays continuous. Rebuild only affected walls when committing or undoing a move.
3. Align the frame, glass, curtains and sill with the opening. Clip the city and glass effects to its bounds for the whole camera orbit. Test layered geometry and a window-local city texture with camera-dependent parallax. Outside layers must never leak around the cutaway.
4. Update sunlight, shadows, rain and light spill. Keep direct light and movable-object shadows out of baked maps. Test for stray light entering from the open sides. Use hidden light blockers or a projected window mask if necessary. After removing the last window retain ambient and local light, stop exterior effects and remove direct window light.
5. Invalidate lost pet perches and paths. Return a visiting cat to its saved home before editing the opening. Recompute destinations from the current layout.

## Presenting a frame

A borderless NSPanel hosts the SwiftUI overlay and an MTKView. Nook uses RealityKit's RealityRenderer with an orthographic camera. This gives the application a place to stop frame submissions and to add Metal color effects. [Rendering notes](RENDERING.md) cover depth limitations, picking and the fallback experiment.

- **Show.** Resolve screen and drawable size, restore the committed room, sample the wall clock and available observations, reconcile elapsed time, reset the monotonic frame clock and present. Refresh stale data asynchronously.
- **Visible.** Evaluate time and weather, then apply enabled system responses and explicit user overrides. Advance the pet and animations with bounded frame deltas. Update only changed entities. Present at the selected cadence. While editing, reserve scene input for placement and pause autonomous pet movement.
- **Paused motion.** For a fixed sky, stop the display link once the city and lightmaps settle. Invalidate on control, weather, accessibility, pointer or camera changes. Live solar light and enabled storm sound get a one-second refresh while motion is paused. Accelerated time keeps its normal cadence.
- **Hide, occlusion or sleep.** Pause the view, stop manual draws, animation, audio and polling. Cancel redundant requests. Drain in-flight work. Release drawables and glow targets. After queued city reads complete, mark the shared atlas volatile. A quick reopen cancels the pending release. Regenerate discarded slices and mipmaps before sampling on the same queue. Reopening derives current state directly without replaying missed frames or random events.

`RoomEnvironment` owns the room clock and `WeatherService`. `SkyClock` uses civil time or maps elapsed seconds into the selected local day, including 23- and 25-hour days. `Atmosphere` evaluates light, weather and rare events without a renderer. The display link advances a separate visible-time counter for ambient animation. Visibility changes also cancel pending lookups, refresh timers and background light bakes. A new layout replaces all motion bindings together.

The weather service stores up to eight rounded-coordinate readings in preferences. Selection never reuses a different location's forecast. With no solar events for the date, Nook falls back to local 06:00 and 18:00. `Go offline` removes the entire preference. See [Stage 5](STAGE-5.md) for lifecycle and offline checks.

Individual light controls share the room clock. Resolve sunrise and sunset for the selected location's date. Derive lighting from continuous curves, then weather modifiers. An explicit lamp switch wins over automatic lighting. The camera, layout validator, weather mapping and pet state machine must be testable without a GPU. [Platform notes](PLATFORM.md) describe privacy and fallback behavior.

## Settings and sound

The app delegate hosts one independent settings window. `Controls` restores a versioned preferences snapshot from UserDefaults. The camera preset, theme, clock, sound levels and integration choices apply across rooms. Individual click overrides, sensor values and the active preview stay in memory. The Environment page can keep weather active while the renderer sleeps.

`SystemMonitor` subscribes to enabled sources only while the scene runs. It samples CPU deltas, player output and seconds since activity away from the main actor. `RoomSwitches.resolved` combines these signals with the manual state by item identity. Scene refreshes preserve the placement tree and undo history.

`RoomSound` lazily loads the mono clips. `SoundMix` projects sources onto the current camera axis and accounts for window covers and distance. Each voice receives its stereo gains, filtering and trigger counter through one atomic value. The AVAudioEngine callback ramps levels and limits peaks. The same render path runs offline in tests.

## Prototype findings

The [native prototype](STAGE-1.md) validates panel lifecycle, orthographic rendering and picking on Apple silicon. The [editable shell](STAGE-2.md) validates wall cutouts, furniture placement and local recovery. The [gauge](FIXTURE.md) checks scale and handedness. [Stage 3](STAGE-3.md) shows the imported accessories alongside the procedural models. Keep the option of a dedicated Metal renderer open for discussion if real captures or profiling show a material shortfall. No engine change or visible quality reduction is implicit in this proposal.
