# Rendering and power in Nook 1.0

## What changed

A fixed sky with motion paused now goes quiet after the final texture upload. Moving the camera, editing a room or changing a setting wakes it. With Reduce Motion, live daylight still updates and accelerated time still works. Hiding or covering the panel stops the renderer, releases drawables and bloom targets, and lets macOS reclaim the city texture. The next open restores any discarded pixels before the shader reads them.

Animated rooms reuse city panes across lighting changes. The shader skips sky layers with zero weight. The CPU reuses curtain fold calculations, fixed daylight samples and unchanged cat, monitor and particle properties. Mesh detail, shadow maps, native resolution, 4× MSAA, precipitation, particles and bloom remain enabled at their usual settings.

## Measurements

Apple A18 Pro, macOS 26.7.3, Xcode 27.3. The 480 × 480 pt panel used a 2× display and a 960 × 880 pixel Metal drawable beneath the controls. Both versions ran the same optimized probe, with the classic camera, sound off and optional integrations off.

Each pair shows 0.7.0 → 1.0.0. The runs used identical Swift compiler flags and ran in sequence. Clear uses the starter room. Rain uses 26 items, two windows with moving curtains and lights, strong wind, a downpour and a spinning record.

| Scene | Presented fps | CPU % of one core | Footprint, MB | Process energy rate, mW |
| --- | ---: | ---: | ---: | ---: |
| Clear, 7 s | 59.83 → 59.98 | 28.41 → 28.51 | 316 → 310 | 67.7 → 47.5 |
| Clear at 30 fps, 5 s | 29.83 → 30.08 | 16.38 → 19.51 | 316 → 310 | 32.5 → 15.3 |
| Paused, 4 s | 59.97 → 0 | 30.38 → 0.21 | 321 → 250 | 28.3 → 0.30 |
| Rain, 7 s | 59.88 → 59.85 | 29.55 → 27.75 | 328 → 316 | 65.3 → 52.0 |
| Hidden, 10 s | 0 → 0 | 0.105 → 0.111 | 264 → 228 | 0.07 → 0.12 |

**Idle.** The paused room dropped from 245 submissions to zero. A separate 90-second hidden run had zero submissions, 0.052% CPU and a 223 MB footprint. The visible room still exceeds the 250 MB target. Peak footprint in the paired run fell from 336 MB to 321 MB.

**Frame pacing.** Presentation intervals at p50, p95 and p99 were all 16.67 ms for clear and rain in both versions. At 30 fps they were 33.34, 50.01 and 50.01 ms in 1.0, versus 33.34, 50.01 and 66.69 ms in 0.7. The averages hide uneven pacing in this mode. CPU time also rose in the 30 fps test.

**Opening.** From calling `show()` to the first presented drawable after ten seconds hidden took 233 ms in 0.7 and 208 ms in 1.0. Four subsequent opens separated by half a second hidden took 57–70 ms in 1.0. The first open after 90 seconds hidden took 393 ms, followed by 62–91 ms. The 200 ms target is still missed after longer idle periods. These times exclude physical input latency.

**Counters.** Frame timing uses positive Metal drawable presentation timestamps. CPU is process CPU time divided by measured wall time. Footprint uses `ri_phys_footprint` in decimal MB. The last column divides the change in macOS `ri_energy_nj` by elapsed time. It estimates process energy use only. Clock speeds, system load and scheduling vary, so these short runs cannot predict battery life.

**GPU.** Separate Instruments Metal System Trace runs on 0.7 and the optimized release candidate recorded 13.25% → 22.40% active time in clear weather and 29.03% → 24.95% in rain. Both runs had zero Nook command buffers and zero active intervals during the sampled hidden window. These are unions of per-process active intervals across GPU channels, with 200 ms excluded at each end of the phase. The hide transition itself can submit a final fence. The clear result increased, so these short samples do not establish an overall GPU speedup. A repeat trace stalled during Instruments startup and was excluded.

## Image comparison

| | Morning | Downpour |
| --- | --- | --- |
| Concept | ![Morning concept](../Assets/References/morning.png) | ![Night concept](../Assets/References/rainy-night.png) |
| App at 2× | ![Morning capture](screenshots/classic.png) | ![Two rainy windows](screenshots/rain.png) |

![Detail of rain, string lights, desk and curtains](screenshots/rain-detail.png)

The working room has a wider camera angle, a smaller rug and a brighter window than the morning painting. The heavy-rain test deliberately replaces the poster with a second opening and adds props. The detail above is a native crop of the left window.

For each app version, capture the same layout with time fixed and motion paused. Compare decoded RGBA pixels at identical coordinates. Both rooms matched 0.7.0 below the top controls. Small differences in the translucent toolbar are outside the room comparison. This covers two stills. The moving shots were profiled separately.

## Reproduce on Apple silicon

Use a logged-in desktop with full Xcode. Leave the panel visible and keep the pointer away from it. Avoid other builds during measurements. The probe builds a separate app with a temporary layout and a presentation callback. It is absent from the shipped app.

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
Tools/Profiling/build.sh Nook .build/profile
(cd .build/profile && Profile.app/Contents/MacOS/NookProfile --long)
(cd .build/profile && Profile.app/Contents/MacOS/NookProfile --capture)
Tools/Profiling/trace.sh .build/profile
```

Omit `--long` for the ten-second hidden test. `--capture` writes morning.png and rain.png in the current directory. Use a fresh output directory for each recording. It records an abbreviated sequence using Instruments Metal System Trace, exports XML and prints the process totals. Keep raw system traces local. The XML schema and console timestamps were tested with the Xcode version above.

Build the comparison app from the earlier tag using the same tooling.

```sh
mkdir -p .build/before
git archive v0.7.0 Nook | tar -xf - -C .build/before
Tools/Profiling/build.sh .build/before/Nook .build/before
(cd .build/before && Profile.app/Contents/MacOS/NookProfile)
Tools/Profiling/trace.sh .build/before
```
