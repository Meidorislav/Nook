# Stage 5 · Living environment

These images show the running AppKit panel on an Apple A18 Pro Mac at 480 × 480 pt and 2× scale. The review build used a temporary copy of the starter layout. Each full panel is 960 × 960 pixels, including the 40 pt footer. The smaller comparison images are reduced to 480 pixels.

## Reference check

| Morning | Sunset | Rainy night |
| --- | --- | --- |
| ![Morning reference](../Assets/References/morning.png) | ![Sunset reference](../Assets/References/sunset.png) | ![Rainy night reference](../Assets/References/rainy-night.png) |
| ![Morning with drifting clouds and dust](screenshots/stage-5-morning.png) | ![Warm sky and oblique sunlight](screenshots/stage-5-sunset.png) | ![Neon and rain behind the desk](screenshots/stage-5-rainy-night.png) |

The three shortcuts keep the original camera, furniture, light directions and sleeping pose for comparison. Sky, steam and fans keep moving. The reference uses broader highlights across the bed and a brighter reflection on the floor. In the app, the monitor and plant interrupt the window beam. At night, the leaves pick up green bounce light and the two neon strips follow the window position.

[![Rain, neon, steam, screen and fans at close range](screenshots/stage-5-glass.png)](screenshots/stage-5-glass.png)

The glass uses two scales of beads that slide and merge, refract the city and soften background lights. Rain and snow render in pane coordinates. The desk, steam and monitor remain in front of the glass.

| Dawn at 06:00 | Snow at noon | Fog at noon |
| --- | --- | --- |
| ![Pink sky](screenshots/stage-5-dawn.png) | ![Snow on the skyline](screenshots/stage-5-snow.png) | ![Fog over the city](screenshots/stage-5-fog.png) |

| Second window | Desk shifted, right window only | Both windows removed |
| --- | --- | --- |
| ![Rain in two panes](screenshots/stage-5-both.png) | ![A single right view and lamp spill on the left](screenshots/stage-5-moved.png) | ![No city or rain](screenshots/stage-5-closed.png) |

The right opening shows the other half of the skyline. A passing train, plane or flock crosses the corner once. Removing the last window discards both city surfaces, removes dust and stops the storm glow. Lamp pools stay anchored to their supports.

## Controls

![Time and weather settings](screenshots/stage-5-settings.png)

- **Live** follows the selected city's time zone when a forecast is available. Offline mode follows the Mac. **Fixed** holds a chosen time. **Demo ×360** traverses a normal day in four minutes and accounts for daylight saving changes.
- The eight weather choices work offline. Wind can accompany precipitation. Lightning starts off. Both the motion switch and macOS Reduce Motion stop ambient movement and flashes. The clock stays independent.
- Choose **Connect local weather** for explicit city search or a single location request. The panel displays the temperature and provider for automatic readings. A stale reading gets a cached label and age. **Go offline** clears saved readings and selection. See [data handling and attribution](PLATFORM.md#location-weather-and-daylight).
- Events use a session seed and visible time. Each 165-second interval has one short opportunity, shortened to an 18-second interval in demo mode. Weather and daylight limit which events appear. A monitor can show a small heart. A missing object has no corresponding effect.

## Verification

macOS 26.7.3, Xcode 27.3. All 80 hosted Xcode tests and 79 SwiftPM tests passed. The Release app passed local signature verification. The live UI check searched for Tokyo, loaded the forecast, switched time zones, returned offline and exercised all three clock modes. Tests simulated denied authorization without requesting the device location.

| Check | Result |
| --- | --- |
| Normal, short, overnight and polar daylight, spring and autumn DST, long elapsed intervals | Clock and blend tests passed |
| Offline launch, cached restart, stale refresh, backoff, different cities and late completion after hide | Isolated preference and transport tests passed |
| Eight weather modes, event silhouettes, two sides, camera movement, rain at two times | Metal readback tests passed |
| Moving parts, shared textures, support movement and canceled light updates | Scene tests passed |
| 480 pt, requested 60 fps | 308 submissions in a five-second accelerated sunset sample |
| 400 pt, requested 30 fps | 30 submissions in one second |
| Simulated sleep and three hidden intervals | Zero additional submissions |
| Warm reopen to first presented drawable | 163, 152 and 178 ms |

The timings are short samples from an optimized review build. The shared city atlas and Metal pipeline took roughly 0.35–0.55 s on first preparation in separate runs. The static panorama covers setup. These checks do not measure sustained frame pacing. Full Instruments profiling remains scheduled for Stage 8.

## Current limits

The [lighting pass](RENDERING.md#stage-5-implementation) samples changes in the solar curve. During fast scrubbing the previous lightmaps remain visible until the background bake completes. Fine foliage and rotor motion use rest-pose shadows. The offline sunrise and sunset are fixed at 06:00 and 18:00. Demo mode changes time while retaining the current weather reading or override. Curtains, a wall clock and a turntable are optional catalog additions and do not yet have models. The cat keeps its sleeping pose until Stage 6.
