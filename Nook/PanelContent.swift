import SwiftUI

private struct CanvasView: NSViewRepresentable {
    let room: RoomView

    func makeNSView(context: Context) -> RoomView { room }
    func updateNSView(_ view: RoomView, context: Context) {}
}

struct PanelContent: View {
    @ObservedObject var controls: Controls
    let room: RoomView

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                SkyReadout(environment: controls.environment, weather: controls.environment.weather,
                           visible: controls.visible) { _, sky in sky.gradient }
                CanvasView(room: room)
                if let problem = controls.problem {
                    ContentUnavailableView("Cannot display room", systemImage: "cube",
                                           description: Text(LocalizedStringKey(problem)))
                }
            }
            .overlay(alignment: .top) {
                HStack {
                    icon(controls.editing ? "checkmark" : "pencil",
                         controls.editing ? "Done editing" : "Edit room") {
                        room.cancelDrag()
                        controls.toggleEditing()
                    }
                    .disabled(controls.readOnly)
                    icon("arrow.counterclockwise", "Reset view") { room.reset() }
                    if !controls.editing, let pet = controls.pet {
                        PetMenu(controls: controls, room: room, pet: pet)
                    } else if !controls.editing && !controls.readOnly {
                        icon("pawprint", "Add cat") { controls.inviteCat() }
                    }
                    if controls.editing || controls.readOnly {
                        icon("square.stack", "Layouts") { controls.dialog = .layouts }
                    }
                    Spacer()
                    Menu {
                        Button("Time & weather…") { controls.dialog = .environment }
                        Button("Live time & automatic weather") {
                            controls.environment.clock.mode = .live
                            controls.environment.clock.preset = nil
                            controls.environment.clock.override = nil
                            controls.environment.clock.windy = false
                        }
                        Divider()
                        ForEach(LightingPreset.allCases, id: \.self) { preset in
                            Button { controls.setLighting(preset) } label: {
                                Label(LocalizedStringKey(preset.title), systemImage: preset.symbol)
                            }
                        }
                    } label: {
                        Image(systemName: "sun.horizon.fill")
                            .font(.system(size: 15, weight: .medium))
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .frame(width: 32, height: 32)
                    .background(.regularMaterial, in: Circle())
                    .contentShape(Circle())
                    .accessibilityLabel("Lighting")
                    .help("Time & weather")
                    icon(controls.pinned ? "pin.fill" : "pin",
                         controls.pinned ? "Unpin window" : "Pin window") { controls.pinned.toggle() }
                }
                .padding(12)
            }
            .overlay(alignment: .bottom) {
                if let message = controls.saveError ?? controls.feedback {
                    HStack {
                        Text(controls.preferences.language.text(message)).font(.callout).lineLimit(3)
                        if controls.saveError != nil && !controls.readOnly {
                            Button("Retry") { controls.save() }
                        }
                    }
                    .padding(8)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
                    .padding(8)
                }
            }
            Group {
                if controls.editing {
                    editor
                } else {
                    footer
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 40)
            .background(.regularMaterial)
        }
        .disabled(controls.dialog != nil)
        .overlay {
            if controls.dialog != nil {
                Color.black.opacity(0.18)
                    .onTapGesture { controls.dialog = nil }
                if controls.dialog == .environment {
                    EnvironmentView(environment: controls.environment, weather: controls.environment.weather) {
                        controls.dialog = nil
                    }
                } else if controls.dialog == .layouts {
                    LibraryView(library: controls.library, controls: controls) { controls.dialog = nil }
                } else if let item = controls.selected {
                    let count = controls.layout.subtree(item.id).count - 1
                    VStack(spacing: 12) {
                        Text("Remove \(name(item)) and all attached items (\(count))?")
                            .fontWeight(.medium)
                        Text("Undo restores the whole group.").foregroundStyle(.secondary)
                        HStack {
                            Button("Cancel") { controls.dialog = nil }
                            Button("Remove group", role: .destructive) {
                                controls.dialog = nil
                                controls.remove()
                            }
                        }
                    }
                    .padding(18)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                }
            }
        }
        .onChange(of: controls.visible) {
            if !controls.visible { controls.dialog = nil }
        }
        .environment(\.locale, controls.preferences.language.locale)
    }

    private func catalog(_ title: String, _ kinds: [ItemKind]) -> some View {
        Menu(LocalizedStringKey(title)) {
            ForEach(kinds, id: \.self) { kind in
                Button(LocalizedStringKey(kind.title)) { controls.add(kind) }
            }
        }
    }

    private func name(_ item: RoomItem) -> String {
        let peers = controls.layout.items.filter { $0.kind == item.kind }
        if peers.count > 1, let index = peers.firstIndex(of: item) {
            return "\(controls.preferences.language.text(item.kind.title)) \(index + 1)"
        }
        return controls.preferences.language.text(item.kind.title)
    }

    private func label(_ item: RoomItem) -> String {
        if let parent = controls.layout.item(item.parentID) {
            return name(item) + "  ·  " + name(parent)
        }
        if item.kind.mounted { return name(item) + "  ·  " + controls.preferences.language.text(item.wall.rawValue.capitalized) }
        return name(item)
    }

    @ViewBuilder private func destinations(_ item: RoomItem) -> some View {
        if item.kind == .window {
            Toggle("Curtains", isOn: accessory(item, \.curtains))
            Toggle("String lights", isOn: accessory(item, \.stringLights))
        }
        if let parent = controls.layout.item(item.parentID) {
            Button("Select \(name(parent))") { controls.select(parent.id) }
        }
        if item.kind != .duvet && item.kind != .mattress {
            Menu("Nudge") {
                Button("Left") { controls.nudge(-1, 0) }
                Button("Right") { controls.nudge(1, 0) }
                Button(LocalizedStringKey(item.kind.mounted ? "Up" : "Back")) { controls.nudge(0, -1) }
                Button(LocalizedStringKey(item.kind.mounted ? "Down" : "Forward")) { controls.nudge(0, 1) }
            }
        }
        let subtree = controls.layout.subtree(item.id)
        let targets = controls.layout.items.filter {
            $0.id != item.parentID && !subtree.contains($0.id) && item.kind.fits(on: $0.kind)
        }
        if !targets.isEmpty || (item.parentID != nil && item.kind.floorItem) {
            Menu("Move to") {
                if item.parentID != nil && item.kind.floorItem {
                    Button("Floor") { controls.transfer(to: nil) }
                }
                ForEach(targets) { target in
                    Button(name(target)) { controls.transfer(to: target) }
                }
            }
        }
    }

    private func accessory(_ item: RoomItem, _ key: WritableKeyPath<RoomItem, Bool?>) -> Binding<Bool> {
        Binding(get: { controls.layout.item(item.id)?[keyPath: key] == true }, set: { enabled in
            guard var current = controls.layout.item(item.id) else { return }
            current[keyPath: key] = enabled ? true : nil
            controls.move(current)
        })
    }

    private var editor: some View {
        HStack(spacing: 5) {
            Menu {
                catalog("Furniture", [.desk, .nightstand, .chair, .plant, .bed, .rug])
                catalog("Workstation", [.monitor, .tower, .deskLamp, .deskMat, .mouse, .keyboard])
                catalog("Decor", [.cat, .mug, .books, .headphones, .turntable, .succulent, .bedsideLamp])
                catalog("Bedding", [.mattress, .pillow, .duvet])
                Divider()
                Button("Window") { controls.add(.window) }
                Button("Poster") { controls.add(.poster) }
                Divider()
                Button("Restore starter room") { controls.restore() }
            } label: { Label("Add", systemImage: "plus") }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .accessibilityLabel("Add item")
            Spacer()
            Menu {
                if let selected = controls.selected {
                    destinations(selected)
                    Divider()
                }
                ForEach(controls.layout.items) { item in
                    Button {
                        controls.select(item.id)
                        room.window?.makeFirstResponder(room)
                    } label: {
                        let name = label(item)
                        if controls.selection == item.id {
                            Label(name, systemImage: "checkmark")
                        } else {
                            Text(name)
                        }
                    }
                }
            } label: {
                Text(LocalizedStringKey(controls.selected?.kind.title ?? "Drag an item"))
                    .lineLimit(1).fontWeight(.medium)
            }
            .menuStyle(.borderlessButton)
            .frame(maxWidth: 140)
            .accessibilityLabel("Select or move item")
            Spacer()
            let window = controls.selected?.kind.mounted == true
            Group {
                icon(window ? "arrow.left.arrow.right" : "rotate.right",
                     window ? "Move to other wall" : "Rotate item") { controls.rotate() }
                icon("trash", "Remove item") {
                    if let id = controls.selection, controls.layout.subtree(id).count > 1 {
                        controls.dialog = .removeGroup
                    } else { controls.remove() }
                }
            }
            .disabled(controls.selected == nil)
            Divider().frame(height: 20)
            icon("arrow.uturn.backward", "Undo") { controls.undo() }
                .disabled(!controls.history.canUndo)
            icon("arrow.uturn.forward", "Redo") { controls.redo() }
                .disabled(!controls.history.canRedo)
        }
    }

    private var footer: some View {
        HStack {
            let environment = controls.environment
            let weather = environment.weather
            SkyReadout(environment: environment, weather: weather, visible: controls.visible) { date, sky in
                Button {
                    controls.dialog = .environment
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: sky.symbol)
                        if let item = controls.selected {
                            Text(LocalizedStringKey(item.kind.title)).lineLimit(1)
                        } else if let reading = weather.reading, environment.clock.override == nil {
                            VStack(alignment: .leading, spacing: 0) {
                                Text("\(Int(reading.temperature.rounded())) °C · \(controls.preferences.language.text(sky.weather.title))")
                                Text(LocalizedStringKey(weather.status == nil ? "Open-Meteo" : "Open-Meteo · Cached"))
                                    .font(.caption2).foregroundStyle(.secondary)
                            }
                        } else {
                            Text(LocalizedStringKey(sky.weather.title))
                        }
                        Spacer()
                    }
                    .overlay {
                        HStack(spacing: 4) {
                            if environment.clock.mode != .live {
                                Image(systemName: environment.clock.mode == .demo ? "forward.fill" : "clock")
                                    .font(.caption)
                            }
                            Text(date, style: .time).monospacedDigit()
                        }
                        .offset(x: 12)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .font(.system(size: 13, weight: .medium))
                .help("Time & weather")
            }
            Menu {
                Button("Settings…", systemImage: "gearshape", action: controls.openSettings)
                    .keyboardShortcut(",", modifiers: .command)
                Toggle("Sound", isOn: $controls.preferences.sound.enabled)
                Divider()
                Picker("Panel size", selection: $controls.side) {
                    ForEach([400, 480, 560], id: \.self) { side in
                        Text("\(side) pt").tag(CGFloat(side))
                    }
                }
                Picker("Frame rate", selection: $controls.fps) {
                    Text("30 fps").tag(30)
                    Text("60 fps").tag(60)
                }
                Divider()
                Button("Quit Nook") { NSApp.terminate(nil) }
            } label: {
                Image(systemName: "gearshape").font(.system(size: 16))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("Display settings")
            .help("Display settings")
        }
    }

    private func icon(_ symbol: String, _ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .medium))
                .frame(width: 32, height: 32)
                .background(.regularMaterial, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(Text(LocalizedStringKey(title)))
        .accessibilityLabel(Text(LocalizedStringKey(title)))
    }
}
