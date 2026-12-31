# Stage 7 · Settings, macOS and sound

Right-click the house and choose **Settings…**. The gear inside the room opens the same window. Pin the room first to see changes as you make them.

## The same room in three finishes

The captures use the starter layout at 08:00, clear skies, the classic camera and a sleeping tabby with motion paused. Each native panel measures 480 × 480 pt at 2× scale. The [morning concept](../Assets/References/morning.png) guides the warm wood, soft surface detail and angular silhouettes. The running room has a narrower desk, a more detailed cat and a separate control bar.

| Classic | Coastal | Sakura |
| --- | --- | --- |
| ![Classic finish](screenshots/stage-7-classic.png) | ![Coastal finish](screenshots/stage-7-coastal.png) | ![Sakura finish](screenshots/stage-7-sakura.png) |

![Detail of the Coastal desk, chair and window](screenshots/stage-7-detail.png)

Changing a theme updates wall color, wood, textiles, poster and reflected light. The PC lights have a separate color control. All themes use the same editable objects and window openings. The detail above is a 520 × 380 pixel crop from the Coastal panel.

![Appearance settings](screenshots/stage-7-appearance.png)

## Listening

![Sound settings](screenshots/stage-7-sound.png)

Room sound starts off. A play button auditions one effect briefly even when the room is closed or muted. The master level and the track fader still apply. Leaving Sound or closing Settings ends the preview.

- With clear daylight the window carries birdsong. After dark it carries the distant city. Wind and rain respond to weather. Thunder can play even with flashes disabled.
- Orbit around the desk or move the window to the other wall. Closing the curtains reduces level and high frequencies. Removing the last window silences outdoor sources.
- Purring follows the active cat when it rests. A spinning turntable adds crackle. Switches produce a short click. The clock stays in the center. Disable camera tracking to center every sound.

The nine original effects were generated with OpenAI Sound, then edited, filtered and level matched for this room. The bundle contains seven loops and two one-shots as mono 48 kHz, 16-bit PCM in CAF files. The clock has two ticks in 96,000 samples. The output uses camera-relative stereo panning and attenuation. There is no microphone input, music playback or head tracking.

## System responses

![Integration settings](screenshots/stage-7-integrations.png)

Each switch starts off. The scene keeps only the current derived readings in memory. Hiding or fully covering the room stops sampling and clears the readings. Click a lamp, screen or turntable to override that item until **Resume automatic control** or a room change.

| Option | Behavior and limits |
| --- | --- |
| Active app | Recognized code editors and browsers select fictional screen artwork. Nook reads no window title, document, URL or pixels. |
| Media players | Checks the Core Audio output state of Music, Spotify, VLC, IINA, Podcasts, QuickTime Player, TIDAL and foobar2000. Muted streams can still count. Browser tabs are excluded. |
| CPU load | Smoothed deltas from host CPU counters drive the fans. |
| Power source | External power lights the desk. At or below 20% on battery the lights dim. |
| Idle time | The screen sleeps after 1–60 minutes. If system idle time is unavailable Nook uses local interaction. |
| Focus | Add the Nook filter to a Focus in System Settings and enable dimming. Nook receives the dimming choice without reading the Focus name. |

## Checks and boundaries

- On Apple silicon with macOS 26.7.3 and Xcode 27.3, 143 hosted tests and 142 SwiftPM tests passed. The suites overlap. The hosted run adds panel lifecycle coverage. Audio checks run offline using bundled samples and a manual AVAudioEngine graph. They cover loop seams, level bounds, left and right channel balance, centered output, interruption, mute and preview cancellation.
- A temporary native app exercised all eight settings pages in English and Russian. Opening Settings alone submitted zero Metal frames. With the panel pinned it remained visible. With pinning disabled the submission count stayed at 197 for a one-second hidden check. Both checks used an isolated layout.
- An ad hoc signed probe using the same six providers returned all six readings with App Sandbox enabled and with it disabled. Hiding cleared all six. This verifies API availability on the test Mac. Different device routes, authorization states and system versions may give different results.
- Login registration, approval, failure and Focus transitions use injected state in tests. No real login item or Focus was changed. The probe outside Applications reported an unavailable login item. Nook offers a link to Login Items in that case. Live approval and revocation still need a signed distribution test.
- The preview keeps the existing non-sandboxed storage path and ad hoc signature. It has no Developer ID signature or Apple notarization. See [platform notes](PLATFORM.md) for the public APIs and optional weather service.
