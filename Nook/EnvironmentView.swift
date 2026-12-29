import SwiftUI

/// Schedule only the small clock and backdrop views, never the Metal host.
struct SkyReadout<Content: View>: View {
    @ObservedObject var environment: RoomEnvironment
    @ObservedObject var weather: WeatherService
    let visible: Bool
    @ViewBuilder let content: (Date, Atmosphere) -> Content

    var body: some View {
        if visible {
            let cadence = environment.clock.mode == .demo ? 0.15 : 1.0
            TimelineView(.periodic(from: .now, by: cadence)) { context in
                let date = environment.clock.date(at: context.date, calendar: environment.calendar)
                content(date, environment.sample(at: context.date))
                    .environment(\.timeZone, environment.calendar.timeZone)
            }
        }
    }
}

extension Atmosphere {
    var symbol: String {
        if weather != .clear { return weather.symbol }
        if gold > 0.35 { return dusk ? "sunset.fill" : "sunrise.fill" }
        return night > 0.5 ? "moon.stars.fill" : "sun.max.fill"
    }

    var gradient: LinearGradient {
        func tint(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>) -> Color {
            let base = a * day + b * gold + c * night
            let haze = SIMD3<Float>(0.50, 0.56, 0.71) * (1 - night)
            let tone = base + (haze - base) * (cloud * 0.5 * (1 - night))
            return Color(red: Double(tone.x), green: Double(tone.y), blue: Double(tone.z))
        }
        let top = tint([0.39, 0.46, 0.90], [0.34, 0.20, 0.41], [0.015, 0.026, 0.16])
        let bottom = tint([0.64, 0.78, 1], [0.83, 0.44, 0.46], [0.085, 0.08, 0.28])
        return LinearGradient(colors: [top, bottom], startPoint: .topTrailing, endPoint: .bottomLeading)
    }
}

struct EnvironmentView: View {
    @ObservedObject var environment: RoomEnvironment
    @ObservedObject var weather: WeatherService
    let close: () -> Void
    @State private var choosingCity = false
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                if choosingCity {
                    Button("Back", systemImage: "chevron.left") { choosingCity = false }
                        .labelStyle(.iconOnly)
                }
                Text(choosingCity ? "Weather source" : "Time & weather").font(.headline)
                Spacer()
                Button("Done", action: close)
            }
            if choosingCity {
                WeatherSettings(service: weather)
            } else {
                settings
            }
        }
        .onChange(of: weather.locationName) {
            if weather.locationName != nil { environment.clock.override = nil }
        }
        .controlSize(.small)
        .padding(18)
        .frame(width: 350, height: choosingCity ? 350 : nil)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
        .shadow(color: .black.opacity(0.17), radius: 20, y: 8)
    }

    private var mode: Binding<SkyClock.Mode> {
        Binding(get: { environment.clock.mode }, set: { newMode in
            var clock = environment.clock
            let now = Date(), calendar = environment.calendar
            let date = clock.date(at: now, calendar: calendar)
            clock.minute = calendar.component(.hour, from: date) * 60 + calendar.component(.minute, from: date)
            clock.mode = newMode
            clock.preset = nil
            clock.anchor = now
            environment.clock = clock
        })
    }

    @ViewBuilder private var settings: some View {
        Picker("Time", selection: mode) {
            Text("Live").tag(SkyClock.Mode.live)
            Text("Fixed").tag(SkyClock.Mode.fixed)
            Text("Demo ×360").tag(SkyClock.Mode.demo)
        }
        .pickerStyle(.segmented).labelsHidden()

        SkyReadout(environment: environment, weather: weather, visible: true) { date, sky in
            HStack {
                Label(sky.phase, systemImage: sky.symbol)
                Spacer()
                Text(date, style: .time).monospacedDigit().fontWeight(.medium)
            }
        }
        if environment.clock.mode == .fixed {
            Slider(value: Binding(get: { Double(environment.clock.minute) }, set: { value in
                environment.clock.preset = nil
                environment.clock.minute = Int(value.rounded())
            }), in: 0...1439) { Text("Time of day") }.labelsHidden()
        }
        Divider()
        Picker("Weather", selection: $environment.clock.override) {
            Text("Automatic").tag(WeatherKind?.none)
            Divider()
            ForEach(WeatherKind.allCases, id: \.self) { kind in
                Label(kind.title, systemImage: kind.symbol).tag(Optional(kind))
            }
        }
        HStack {
            Toggle("Strong wind", isOn: $environment.clock.windy)
            Spacer()
            Toggle("Lightning", isOn: $environment.clock.lightning)
                .disabled(reduced || environment.clock.paused)
                .help("Allow a brief glow during storms")
        }
        Toggle("Pause room and city motion", isOn: $environment.clock.paused)
            .frame(maxWidth: .infinity, alignment: .leading)
            .disabled(reduced)
        if reduced {
            Text("Motion is off in macOS.").font(.caption)
        }
        Divider()
        Button {
            choosingCity = true
        } label: {
            HStack {
                Image(systemName: weather.locationName == nil ? "globe" : "mappin")
                VStack(alignment: .leading) {
                    Text(weather.locationName ?? "Connect local weather").lineLimit(1)
                    Text(weather.status ?? (weather.locationName == nil
                        ? "Offline · Local time · Sun 06:00–18:00" : "Weather via Open-Meteo"))
                        .font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
