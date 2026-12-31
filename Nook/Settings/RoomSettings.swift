import SwiftUI

struct AppearanceSettings: View {
    @ObservedObject var controls: Controls
    @ObservedObject var environment: RoomEnvironment

    private enum Lighting: Hashable {
        case automatic, custom, preset(LightingPreset)
    }

    private var lighting: Binding<Lighting> {
        Binding(get: {
            if let preset = environment.clock.preset { return .preset(preset) }
            return environment.clock.mode == .live ? .automatic : .custom
        }, set: {
            switch $0 {
            case .automatic:
                environment.changeMode(.live)
                environment.clock.override = nil
            case .preset(let preset): controls.setLighting(preset)
            case .custom: break
            }
        })
    }

    var body: some View {
        Section("Room theme") {
            HStack(spacing: 15) {
                ForEach(RoomTheme.allCases, id: \.self) { theme in
                    let selected = theme == controls.preferences.display.theme
                    Button { controls.preferences.display.theme = theme } label: {
                        VStack(spacing: 8) {
                            ThemeImage(theme: theme)
                                .padding(3)
                                .overlay(RoundedRectangle(cornerRadius: 12)
                                    .strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 2))
                            Text(LocalizedStringKey(theme.rawValue.capitalized))
                                .fontWeight(selected ? .semibold : .regular)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }.padding(.vertical, 8)
        }
        Section {
            Picker("Lighting", selection: lighting) {
                Text("Automatic").tag(Lighting.automatic)
                if lighting.wrappedValue == .custom { Text("Custom").tag(Lighting.custom) }
                ForEach(LightingPreset.allCases, id: \.self) { preset in
                    Text(LocalizedStringKey(preset.title)).tag(Lighting.preset(preset))
                }
            }
            Picker("PC lights", selection: $controls.preferences.display.pcLight) {
                ForEach(PCLight.allCases, id: \.self) { led in
                    Text(LocalizedStringKey(led.rawValue.capitalized)).tag(led)
                }
            }
            Picker("Camera", selection: $controls.preferences.camera) {
                Text("Classic").tag(CameraAngle.classic)
                Text("Side view").tag(CameraAngle.wide)
                Text("Overhead").tag(CameraAngle.overhead)
            }
        }
        Text("Themes change the finishes in every layout. Your furniture stays in place.")
            .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
}

struct EnvironmentSettings: View {
    @ObservedObject var controls: Controls
    @ObservedObject var environment: RoomEnvironment
    @ObservedObject var weather: WeatherService
    @State private var choosingCity = false
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        Section {
            Picker("Time of day", selection: Binding(get: { environment.clock.mode },
                                                    set: { environment.changeMode($0) })) {
                Text("Live").tag(SkyClock.Mode.live)
                Text("Fixed").tag(SkyClock.Mode.fixed)
                Text("Demo").tag(SkyClock.Mode.demo)
            }.pickerStyle(.segmented)
            SkyReadout(environment: environment, weather: weather, visible: true) { date, sky in
                HStack {
                    Label(LocalizedStringKey(sky.phase), systemImage: sky.symbol)
                    Spacer()
                    Text(date, style: .time).monospacedDigit()
                }
            }
            if environment.clock.mode == .fixed {
                Slider(value: Binding(get: { Double(environment.clock.minute) }, set: {
                    environment.clock.preset = nil
                    environment.clock.minute = Int($0.rounded())
                }), in: 0...1439, step: 1) { Text("Time of day") }.labelsHidden()
            }
            if environment.clock.mode == .demo {
                Picker("Simulation speed", selection: Binding(get: { environment.clock.speed }, set: {
                    environment.changeMode(.demo, speed: $0)
                })) {
                    ForEach([60, 180, 360, 720], id: \.self) { Text(verbatim: "×\($0)").tag($0) }
                }
            }
        }
        Section("Weather") {
            HStack {
                Text("Location")
                Spacer()
                if let name = weather.locationName {
                    (name == "My location" ? Text("My location") : Text(name)).lineLimit(1).foregroundStyle(.secondary)
                } else {
                    Text("Offline").foregroundStyle(.secondary)
                }
                Button("Change…") { choosingCity = true }
            }
            .onChange(of: weather.locationName) {
                if weather.locationName != nil { environment.clock.override = nil }
            }
            .sheet(isPresented: $choosingCity) {
                VStack {
                    HStack {
                        Text("Weather source").font(.headline)
                        Spacer()
                        Button("Done") { choosingCity = false }.keyboardShortcut(.cancelAction)
                    }
                    WeatherSettings(service: weather)
                }.padding(20).frame(width: 440, height: 394)
            }
            Picker("Weather", selection: $environment.clock.override) {
                Text("Automatic").tag(WeatherKind?.none)
                ForEach(WeatherKind.allCases, id: \.self) { kind in
                    Label(LocalizedStringKey(kind.title), systemImage: kind.symbol).tag(Optional(kind))
                }
            }
            Toggle("Strong wind", isOn: $environment.clock.windy)
            Toggle("Lightning", isOn: $environment.clock.lightning)
                .disabled(reduced || environment.clock.paused)
        }
        Toggle("Pause room and city motion", isOn: $environment.clock.paused).disabled(reduced)
        if reduced { Text("Motion is off in macOS.").foregroundStyle(.secondary) }
        Section {
            Text("Weather scenes adapted from [Open-Meteo](https://open-meteo.com/). Cities by [GeoNames](https://www.geonames.org/). [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

extension RoomEnvironment {
    func changeMode(_ mode: SkyClock.Mode, speed: Int? = nil, now: Date = Date()) {
        var next = clock
        let date = next.date(at: now, calendar: calendar)
        next.minute = calendar.component(.hour, from: date) * 60 + calendar.component(.minute, from: date)
        next.mode = mode
        next.preset = nil
        next.anchor = now
        if let speed { next.speed = speed }
        clock = next
    }
}
