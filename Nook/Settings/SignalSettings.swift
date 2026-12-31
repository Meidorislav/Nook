import SwiftUI

struct IntegrationSettings: View {
    @ObservedObject var controls: Controls
    @ObservedObject var system: SystemMonitor

    var body: some View {
        Section {
            option("Active app", "Show code or a browser on the monitor.", \.foreground,
                   available: system.state.foreground != nil)
            option("Media players", "Spin the record when a supported player has an active output stream.",
                   \.audio, available: system.state.audio != nil)
            option("CPU load", "Speed up the PC fans during heavy work.", \.cpu, available: system.state.cpu != nil)
            option("Power source", "Light the desk on external power. Dim lights at 20% battery.",
                   \.power, available: system.state.power != nil)
            option("Idle time", "Sleep the monitor until you return.", \.idle, available: system.state.idle != nil)
            if controls.preferences.integrations.idle {
                Stepper(value: $controls.preferences.integrations.idleMinutes, in: 1...60) {
                    Text("After \(controls.preferences.integrations.idleMinutes) min")
                }
            }
            option("Focus", "Add the Nook filter to a Focus in System Settings to dim decorative lights.",
                   \.focus, available: system.state.focus != nil)
        }
        if !controls.overrides.isEmpty {
            Button("Resume automatic control", action: controls.resumeAutomation)
        }
        Section {
            Text("Signals stay on this Mac and pause when the room closes. Nook never reads screen contents, audio samples or keystrokes.")
                .fixedSize(horizontal: false, vertical: true)
            Text("Clicking a lamp, monitor or record player takes manual control of that item.")
                .fixedSize(horizontal: false, vertical: true)
        }.font(.callout).foregroundStyle(.secondary)
    }

    private func option(_ title: LocalizedStringKey, _ detail: LocalizedStringKey,
                        _ path: WritableKeyPath<IntegrationOptions, Bool>, available: Bool) -> some View {
        let binding = $controls.preferences.integrations[dynamicMember: path]
        return Toggle(isOn: binding) {
            Text(title)
            Text(detail).fixedSize(horizontal: false, vertical: true)
            if binding.wrappedValue && controls.visible && !available {
                Text("Waiting for macOS. Manual controls remain available.").foregroundStyle(.secondary)
            }
        }
    }
}

struct SoundSettings: View {
    @ObservedObject var controls: Controls
    @ObservedObject var audio: RoomSound

    var body: some View {
        Section {
            Toggle("Room sound", isOn: $controls.preferences.sound.enabled)
            HStack {
                Label("Volume", systemImage: "speaker.wave.2")
                Spacer()
                level($controls.preferences.sound.volume, title: "Volume")
            }
            Toggle("Stereo follows the camera", isOn: $controls.preferences.sound.spatial)
        }
        Section {
            VStack(spacing: 10) {
                ForEach(SoundCue.allCases) { cue in
                    let playing = audio.previewing == cue
                    let title = LocalizedStringKey(cue.title)
                    HStack(spacing: 10) {
                        Button { audio.preview(cue) } label: {
                            Image(systemName: playing ? "stop.circle.fill" : "play.circle.fill")
                                .font(.system(size: 19))
                                .foregroundStyle(playing ? Color.orange : Color.accentColor)
                        }
                        .buttonStyle(.plain)
                        .disabled(controls.preferences.sound.master == 0 || controls.preferences.sound[cue] == 0)
                        .accessibilityLabel(playing ? Text("Stop preview") : Text("Preview \(controls.preferences.language.text(cue.title))"))
                        .help(playing ? Text("Stop preview") : Text("Preview sound"))
                        Text(title)
                        Spacer()
                        if audio.unavailable.contains(cue) {
                            Text("Unavailable").foregroundStyle(.secondary)
                        } else {
                            level(Binding(get: { controls.preferences.sound[cue] },
                                          set: { controls.preferences.sound[cue] = $0 }), title: title)
                        }
                    }
                }
            }
        } header: {
            HStack {
                Text("Mix")
                Spacer()
                Button("Reset levels") {
                    audio.stopPreview()
                    var sound = controls.preferences.sound
                    for cue in SoundCue.allCases { sound[cue] = cue.defaultLevel }
                    controls.preferences.sound = sound
                }.controlSize(.small)
            }
        } footer: {
            Text("Preview plays one sound even when room sound is off.").foregroundStyle(.secondary)
        }
        if audio.failed {
            Text("Audio output unavailable. Check your output device and try again.").foregroundStyle(.orange)
        }
    }

    private func level(_ value: Binding<Double>, title: LocalizedStringKey) -> some View {
        HStack {
            Slider(value: value, in: 0...1) { Text(title) }.labelsHidden().frame(maxWidth: 220)
            Text(value.wrappedValue, format: .percent.precision(.fractionLength(0)))
                .font(.callout.monospacedDigit()).foregroundStyle(.secondary).frame(width: 44, alignment: .trailing)
        }.frame(maxWidth: 275, alignment: .trailing)
    }
}
