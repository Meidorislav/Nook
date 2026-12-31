import SwiftUI

enum SettingsPage: String, CaseIterable {
    case general, appearance, environment, graphics, sound, integrations, pet, about

    var icon: String {
        switch self {
        case .general: "gearshape.fill"
        case .appearance: "paintpalette.fill"
        case .environment: "cloud.sun.fill"
        case .graphics: "cube.fill"
        case .sound: "waveform"
        case .integrations: "switch.2"
        case .pet: "pawprint.fill"
        case .about: "info.circle.fill"
        }
    }

    var tint: Color {
        switch self {
        case .general: .gray
        case .appearance: .pink
        case .environment: .blue
        case .graphics: .indigo
        case .sound: .teal
        case .integrations: .purple
        case .pet: .orange
        case .about: .secondary
        }
    }
}

struct SettingsView: View {
    @ObservedObject var controls: Controls
    @State private var page: SettingsPage = .general
    @StateObject private var login = LoginItem()

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Nook").font(.system(size: 21, weight: .bold, design: .rounded))
                    .padding(.leading, 12).padding(.bottom, 10)
                ForEach(SettingsPage.allCases, id: \.self) { tab in
                    if tab == .about { Spacer() }
                    Button { page = tab } label: {
                        HStack(spacing: 10) {
                            Image(systemName: tab.icon)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(.white)
                                .frame(width: 24, height: 24)
                                .background(tab.tint.gradient, in: RoundedRectangle(cornerRadius: 6))
                            Text(LocalizedStringKey(tab.rawValue.capitalized)).fontWeight(page == tab ? .semibold : .regular)
                            Spacer()
                        }
                        .padding(.horizontal, 10).frame(height: 37)
                        .background(page == tab ? Color.primary.opacity(0.09) : .clear,
                                    in: RoundedRectangle(cornerRadius: 9))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(page == tab ? .isSelected : [])
                }
            }
            .padding(.horizontal, 12).padding(.top, 47).padding(.bottom, 14)
            .frame(width: 198).background(.regularMaterial)
            Divider()
            VStack(alignment: .leading, spacing: 0) {
                Text(LocalizedStringKey(page.rawValue.capitalized))
                    .font(.system(size: 23, weight: .bold, design: .rounded))
                    .padding(.top, 42).padding(.leading, 26).padding(.bottom, 5)
                Form {
                    switch page {
                    case .general: general
                    case .appearance: AppearanceSettings(controls: controls, environment: controls.environment)
                    case .environment: EnvironmentSettings(controls: controls, environment: controls.environment,
                                                           weather: controls.environment.weather)
                    case .graphics: graphics
                    case .sound: SoundSettings(controls: controls, audio: controls.audio)
                    case .integrations: IntegrationSettings(controls: controls, system: controls.system)
                    case .pet: pet
                    case .about: about
                    }
                }
                .id(page)
                .formStyle(.grouped)
                .toggleStyle(.switch)
                .scrollContentBackground(.hidden)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color(nsColor: .windowBackgroundColor))
        }
        .ignoresSafeArea()
        .environment(\.locale, controls.preferences.language.locale)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            login.refresh()
        }
        .onChange(of: page) {
            controls.settingsWeather = page == .environment
            if page != .sound { controls.audio.stopPreview() }
        }
    }

    @ViewBuilder private var general: some View {
        Section {
            Toggle("Launch at login", isOn: Binding(get: { login.status == .on || login.status == .approval },
                                                   set: login.setEnabled))
                .disabled(login.status == .unavailable)
            if login.status == .approval || login.status == .unavailable || login.failed {
                HStack {
                    Group {
                        if login.failed { Text("macOS could not update the login item.") }
                        else if login.status == .approval { Text("Allow Nook in Login Items to finish setup.") }
                        else { Text("Move Nook to Applications and reopen it, or add it in Login Items.") }
                    }
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button("Login Items…", action: login.openSettings)
                }
            }
            Picker("Language", selection: $controls.preferences.language) {
                Text("System default").tag(Language.system)
                Text(verbatim: "English").tag(Language.en)
                Text(Language.ru.text("Russian")).tag(Language.ru)
            }
        }
        Section("Menu bar") {
            Picker("Window size", selection: $controls.side) {
                ForEach([400, 480, 560], id: \.self) { Text("\($0) pt").tag(CGFloat($0)) }
            }.pickerStyle(.segmented)
            Toggle(isOn: $controls.pinned) {
                Text("Pin window")
                Text("Keep the room visible when switching apps.")
            }
        }
        Section {
            Button("Quit Nook") { NSApp.terminate(nil) }
        }
    }

    @ViewBuilder private var graphics: some View {
        Section {
            Picker("Quality", selection: $controls.preferences.antialiasing) {
                Text("Economy").tag(false)
                Text("High · 4× MSAA").tag(true)
            }.pickerStyle(.segmented)
            Picker("Frame rate", selection: $controls.fps) {
                Text("30 fps").tag(30)
                Text("60 fps").tag(60)
            }.pickerStyle(.segmented)
        }
        Section("Details") {
            Toggle("Object shadows", isOn: $controls.preferences.display.shadows)
            Toggle("Dust and steam", isOn: $controls.preferences.display.effects)
            Toggle("Soft glow", isOn: $controls.preferences.glow)
        }
        Text("Rendering pauses while the room is hidden.").foregroundStyle(.secondary)
    }

    @ViewBuilder private var pet: some View {
        Section {
            if let pet = controls.pet {
                Picker("Coat", selection: Binding(get: { pet.coat ?? .ginger }, set: controls.setCoat)) {
                    ForEach(CatCoat.allCases, id: \.self) { coat in
                        Text(LocalizedStringKey(coat.rawValue.capitalized)).tag(coat)
                    }
                }.disabled(controls.readOnly || controls.editing)
            } else {
                Button("Add cat", action: controls.inviteCat).disabled(controls.readOnly || controls.editing)
            }
            if controls.editing { Text("Finish editing the room to change your cat.").foregroundStyle(.secondary) }
            if let message = controls.saveError ?? controls.feedback { Text(controls.preferences.language.text(message)) }
        }
        Section("Behavior") {
            Toggle(isOn: $controls.preferences.roaming) {
                Text("Explore on its own")
                Text("Finish the current trip before resting. You can still choose a destination.")
            }
            Toggle("Watch the pointer", isOn: $controls.preferences.cursor)
        }
        Text("Double-click the cat to follow it. Use the paw menu to play or visit a reachable spot.")
            .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var about: some View {
        Section {
            HStack(spacing: 18) {
                ThemeImage(theme: controls.preferences.display.theme).frame(width: 130, height: 119)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Nook").font(.title.bold())
                    let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
                    Text("Version \(version)").foregroundStyle(.secondary)
                    Link("Release notes", destination: URL(string: "https://github.com/Meidorislav/Nook/releases")!)
                }
            }.padding(.vertical, 8)
        }
        Section("Credits") {
            Link("Open-Meteo", destination: URL(string: "https://open-meteo.com/")!)
            Link("GeoNames · CC BY 4.0", destination: URL(string: "https://creativecommons.org/licenses/by/4.0/")!)
            Link("GitHub · MIT", destination: URL(string: "https://github.com/Meidorislav/Nook")!)
        }
    }
}

struct ThemeImage: View {
    let theme: RoomTheme

    var body: some View {
        #if SWIFT_PACKAGE
        let bundle = Bundle.module
        #else
        let bundle = Bundle.main
        #endif
        if let url = bundle.url(forResource: "Theme-" + theme.rawValue, withExtension: "png"),
           let image = NSImage(contentsOf: url) {
            Image(nsImage: image).resizable().aspectRatio(contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 9)).accessibilityHidden(true)
        }
    }
}
