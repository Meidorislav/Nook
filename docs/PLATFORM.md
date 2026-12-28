# macOS and weather integrations

Stage 0 establishes which signals Nook can use. The API review covers Apple’s public documentation and the macOS 26.5 SDK. Only the Open-Meteo requests below ran against a live service. The macOS behavior still needs tests in a signed app.

## Menu bar and window

Use an [NSStatusItem button](https://developer.apple.com/documentation/appkit/nsstatusitem/button) with a template house icon. Set [LSUIElement](https://developer.apple.com/documentation/bundleresources/information-property-list/lsuielement) to keep Nook out of the Dock. Retain the status item for the lifetime of the app.

- Left click toggles a borderless [NSPanel](https://developer.apple.com/documentation/appkit/nspanel) hosting SwiftUI. Right click opens a menu with Pin, Settings and Quit. A panel allows the same scene to remain visible when pinned.
- Anchor the panel to the button’s screen coordinates and clamp it to that display’s visible frame. Recompute the position on display, scale and size changes.
- On loss of focus, dismiss an unpinned panel unless a child menu is active. When pinned, disable [hiding on deactivation](https://developer.apple.com/documentation/appkit/nswindow/hidesondeactivate) and keep the panel visible across app switches. Explicit dismissal still works.
- Every dismissal must stop rendering and per-frame work. Opening Settings alone must never start the scene. Test repeated clicks, a click in a different app, a second display, a display disconnect, full-screen Spaces and the return from sleep.
- Offer launch at login through [SMAppService.mainApp](https://developer.apple.com/documentation/servicemanagement/smappservice/mainapp) on macOS 13+. Register only on request, unregister when disabled and read the actual service status. Test pending approval and revocation in System Settings.

## System signals

Offer independent switches, initially off. While the panel is visible, subscribe only to enabled signals. On close, remove observers and cancel sampling. On reopen, read current values. Keep only the derived state in memory. Never capture audio, screen pixels, typed text, document names, URLs or an activity history.

| Scene response | Public source | Limit and acceptance check |
| --- | --- | --- |
| Show stylized code or a browser | [NSWorkspace](https://developer.apple.com/documentation/appkit/nsworkspace/frontmostapplication) and [activation notifications](https://developer.apple.com/documentation/appkit/nsworkspace/didactivateapplicationnotification) | Classify known bundle IDs locally. Prefer the foreground app when both run. Sample before activating Nook and ignore its own activation. Test unknown apps and quitting the active app. |
| Spin the record | [AudioHardwareProcess.isRunningOutput](https://developer.apple.com/documentation/coreaudio/audiohardwareprocess/isrunningoutput) on macOS 15+ | An active output stream in a selected player is a proxy for playback. It cannot identify music or guarantee audible sound. Exclude Nook. Test pause, muted playback and device changes. Keep manual control available. |
| Speed up PC fans | [host_statistics](https://developer.apple.com/documentation/kernel/1502546-host_statistics) with HOST_CPU_LOAD_INFO | Compare aggregate idle and total CPU tick deltas over time. Smooth changes. Discard invalid samples and reset after sleep. Test under sustained load and on return to idle. |
| Dim lights on low battery, light the desk on external power | [IOPowerSources](https://developer.apple.com/documentation/iokit/1523839-iopscopypowersourcesinfo) and [power source type](https://developer.apple.com/documentation/iokit/iopowersources_h/1810316-iopsgetprovidingpowersourcetype) | Subscribe to power changes. Distinguish external power from active charging. Test a full battery on AC and a Mac without an internal battery. |
| Put the monitor to sleep and wake it | [CGEventSource.secondsSinceLastEventType](https://developer.apple.com/documentation/coregraphics/cgeventsource/secondssincelasteventtype%28_%3Aeventtype%3A%29) with kCGAnyInputEventType | Sample elapsed time only. Verify in App Sandbox with default permissions, including keyboard-only activity. If unavailable, fall back to interaction within the panel. |
| Dim decorative lights during Focus | [SetFocusFilterIntent](https://developer.apple.com/documentation/appintents/focus/) on macOS 13+ | The user associates a Nook filter with specific Focus modes. Check activation, removal and restoration of previous lighting. Leave lighting unchanged for unconfigured modes. |

Confirm these APIs in the signed sandbox before promising automatic behavior. If a signal is unavailable, preserve the current manual setting and report the limitation in Settings.

## Location, weather and daylight

1. Offer a manual city via the [Geocoding API](https://open-meteo.com/en/docs/geocoding-api) and an offline simulation. Explain what leaves the Mac before enabling online weather. Send only a submitted city query for search or rounded coordinates for weather.
2. Request [Core Location authorization](https://developer.apple.com/documentation/corelocation/requesting-authorization-to-use-location-services) only when the user selects automatic location. Localize [NSLocationUsageDescription](https://developer.apple.com/documentation/bundleresources/information-property-list/nslocationusagedescription) and the when-in-use purpose string. Request a single fix. A denial must leave manual selection available. Enable only the necessary [App Sandbox capabilities](https://developer.apple.com/documentation/xcode/configuring-the-macos-app-sandbox) for location and outgoing connections.
3. Use the [Forecast API](https://open-meteo.com/en/docs) with timezone=auto. Request temperature, WMO weather code, cloud cover, wind speed and day flag, plus daily sunrise, sunset and daylight duration. Resolve local dates using the returned time zone. Treat wind as a separate effect that can coexist with precipitation.
4. Cache the latest successful response per approximate location with its fetch time. Refresh after about 30 minutes while visible or on the next opening. Coalesce concurrent requests. For timeouts, offline use or HTTP 429, retain the last reading with its age, back off and offer manual weather. Never display a different city’s cached forecast.
5. Test daylight saving transitions, missing observations, unknown weather codes and polar dates. If sunrise and sunset coincide, use daylight duration and the day flag to distinguish polar night from midnight sun. Avoid interpolating over a zero-length interval.

### Live checks

| Request | Observed result |
| --- | --- |
| [Tokyo city lookup](https://geocoding-api.open-meteo.com/v1/search?name=Tokyo&count=1&language=en) | Returned the city name, country, coordinates and Asia/Tokyo time zone. |
| [Tokyo forecast](https://api.open-meteo.com/v1/forecast?latitude=35.68&longitude=139.69&current=temperature_2m,weather_code,wind_speed_10m,cloud_cover&daily=sunrise,sunset&timezone=auto&forecast_days=2) | Returned current weather and two daily sunrise and sunset pairs. |
| [Longyearbyen forecast](https://api.open-meteo.com/v1/forecast?latitude=78.22&longitude=15.65&current=temperature_2m,weather_code,is_day&daily=sunrise,sunset,daylight_duration&timezone=auto&forecast_days=2) | During polar night on 28 December 2026 both solar events were midnight, daylight duration was zero and is_day was 0. This endpoint follows the current season. |

Weather data by [Open-Meteo](https://open-meteo.com/), location data by [GeoNames](https://www.geonames.org/), under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Include attribution with the in-app weather display and identify visual interpretations of the data. The [free API terms and privacy policy](https://open-meteo.com/en/terms) restrict free access to noncommercial use and describe server logs that can contain coordinates for up to 90 days. Recheck usage limits and licensing before distribution. Keep exact device coordinates out of local logs and persisted settings.
