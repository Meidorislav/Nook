# Nook product specification

Nook is a small, editable 3D apartment for the macOS menu bar. A user can glance at the weather, rearrange the room and return hours later to find the light and the cat in a different state. The room runs locally on Apple silicon. The reference images guide production. Every object in the room must work in real time from multiple camera angles.

## Art direction

The approved [morning image](../Assets/References/morning.png) sets the geometry, palette and texture softness. The [sunset](../Assets/References/sunset.png) and [rainy night](../Assets/References/rainy-night.png) references show the same layout under different lighting. Use the morning image to resolve differences in edge sharpness. The [desktop mockup](../Assets/References/menu-bar.png) shows scale and control placement. Its exact dimensions are illustrative.

- Build a sparse Japanese apartment with the angular silhouettes of an early 3D game. Use broad facets, slightly uneven proportions, vivid color, gently filtered textures and selective glow. Keep the outlines of the cat, chair and foliage legible. Avoid full-frame defocus, square pixel blocks, gray washes and glossy photorealism.
- Keep the technology contemporary. Use a slim widescreen monitor with stylized code, compact mechanical keyboard, mouse, desk mat, articulated lamp, red mug and modern tower with two illuminated fans. Leave room for the blue swivel chair.
- Place the desk under the left window in the starter layout. Keep the right side for a low bed with a faceted teal blanket, pillow, nightstand, lamp and taped print. Place a single plant in the corner and a sleeping ginger cat on a red-bordered rug. Keep the central passage clear.
- The room has a square floor, two walls with finished edges and an open front and top. Use an orthographic camera starting near 45° azimuth and 32° elevation. Match the reference by adjusting the bounds and angle. Keep the base and wall tops visible at reset.
- Morning brings warm sun patches, a blue sky and the red tower. At sunset, lengthen the shadows and shift the sky toward coral. At night, balance cool city spill with pools of warm light. Preserve the folds of the blanket, cat and floor contacts in shadow.

## Window and controls

Use a theme-aware house icon with no Dock entry. Left click opens or closes the borderless panel. Outside clicks dismiss it unless pinned. Right click offers pinning, settings and quit. Keep the panel on the correct display and support Retina scale changes. Default to 480 × 480 pt, adjustable in Settings.

Reserve the upper corners for Edit and Pin. Keep weather, local time and Settings along the lower edge. Use native materials and rounded corners. Keep controls sharp and keyboard accessible. Hover can reveal secondary controls. The panel must remain usable with reduced motion.

In viewing mode, drag the background to orbit, pinch to zoom and double-click the background to reset. Highlight the nearest visible interactive object on hover. Click to switch lamps, cycle the monitor, change string lights, open curtains, start or stop the record player or get the cat's attention. Hidden and removed objects cannot receive clicks.

## Room editor

Editing is a core feature. The starter arrangement is one saved layout. The [document model](ARCHITECTURE.md) defines how edits affect the scene.

- Use the pencil to enter Edit. Add, move, rotate and remove furniture, decorations and tabletop items. Drag a window along its wall, transfer it to the other wall, add a second window or remove all windows. Keep the wall closed everywhere except at valid openings. Recompute the outdoor view, sunlight, glass and rain after edits.
- Show a placement preview and explain invalid drops. Offer snapping, cancel, undo, redo, multiple named layouts and restore defaults. Save locally and reopen the same layout. Move attached items with their support.
- Expand the catalog with curtains, shelves, books, headphones and stand, laptop, clock, calendar, pencil cup, cables, slippers, cat bed, posters, string lights, turntable, records, plants, figurines and storage baskets. Keep extra items optional to preserve space.
- Allow variants for walls, floor, furniture finishes, prints, plants, PC case and lighting, and cat coat. Future themes can reuse the same placement rules.

## Environment and motion

Use real local time by default. Allow fixed time and accelerated playback. Use location-specific sunrise and sunset when available. Blend dawn, morning, daytime, sunset, evening, night and deep night continuously. Interpolate sky color, sun direction, light intensity and temperature, city lights and haze. Keep individual sources independently controllable.

Use a layered skyline with parallax, aerials, wires, distant towers, animated traffic, neon signs, intermittent lit windows, clouds, stars and moon. Keep these layers inside the windows. Animate dust, steam, foliage, curtains, fan speed, computer lights, clock hands, monitor content and the record only when the corresponding objects are present. Space out rare birds, aircraft, trains, shooting stars and playful pet events. Allow a cat to nudge a loose prop without corrupting the saved layout.

| Conditions | Visual response |
| --- | --- |
| Clear, partly cloudy, overcast | Change direct light, sky fill, shadow contrast and cloud cover. |
| Rain and downpour | Vary streak density and speed. Let drops coalesce and slide down the glass, distorting the city and softening its lights. |
| Thunderstorm | Add occasional flashes with a switch to disable them. |
| Snow | Show falling flakes and snowy rooftops. |
| Fog | Fade distant buildings first. |
| Wind | Combine plant and curtain motion with the current weather. |

Use Open-Meteo with a manual city or permission-based location. Refresh roughly every 30 minutes while open. Support cached readings, offline use and forced weather. [Platform details](PLATFORM.md) cover data handling and attribution.

## Cat

Use a rigged, stylized cat with angular ears, blinking, breathing, a mobile tail and several coats. The behavior states are idle, sleeping, walking, sitting, stretching, looking outside, grooming, jumping, playing and reacting to the user. Choose routes and reachable landing points from the active layout. Support the rug, bed, chair, desk and windowsill when present. Respond to cursor proximity, clicks, rain and time of day. Test takeoff, landing, paw contact, transitions and loss of a destination during edits.

## Settings and privacy

Provide a separate native SwiftUI settings window for general settings, appearance, environment, graphics, sound, integrations, pet and about. Plan English and Russian UI localization. Keep project documentation, identifiers and development communication in English.

Offer launch at login and independently switchable local responses to the active application, audio output, CPU load, power, idle time and configured Focus modes. Collect no screen, document, microphone or keyboard content. Keep online weather optional. Sound starts off. Optional spatial effects include rain, city noise, wind, thunder, purring, birds, clock ticks, switches and vinyl crackle. Include volume controls and mute.

## Performance targets

Measure on Apple silicon with Instruments in Release. See [measurements and remaining gaps](PERFORMANCE.md).

| Scenario | Target |
| --- | --- |
| Visible at default size | 60 fps, optional 30 fps energy mode and configurable limit |
| Hidden after queued frames finish | Under 0.5% CPU, no ongoing GPU draws, no high-frequency timers or physics |
| Memory footprint | Aim for 250 MB or less |
| Warm reopen | Within 200 ms from click to first presented frame |

Use Swift, SwiftUI, AppKit, RealityKit and Metal. Build original assets in Blender and export USDZ. Exclude browser runtimes and pre-rendered room substitutes. See [rendering feasibility](RENDERING.md) and [asset acceptance](ASSETS.md).
