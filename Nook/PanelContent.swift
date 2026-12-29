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
                LinearGradient(colors: controls.lighting.backdrop,
                               startPoint: .topTrailing, endPoint: .bottomLeading)
                CanvasView(room: room)
                if let problem = controls.problem {
                    ContentUnavailableView("Cannot display room", systemImage: "cube",
                                           description: Text(problem))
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
                    if controls.editing || controls.readOnly {
                        icon("square.stack", "Layouts") { controls.dialog = .layouts }
                    }
                    Spacer()
                    Menu {
                        Picker("Lighting", selection: Binding(get: { controls.lighting },
                                                              set: { controls.setLighting($0) })) {
                            ForEach(LightingPreset.allCases, id: \.self) { preset in
                                Label(preset.title, systemImage: preset.symbol).tag(preset)
                            }
                        }
                        .pickerStyle(.inline)
                    } label: {
                        Image(systemName: controls.lighting.symbol)
                            .font(.system(size: 15, weight: .medium))
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .frame(width: 32, height: 32)
                    .background(.regularMaterial, in: Circle())
                    .contentShape(Circle())
                    .accessibilityLabel("Lighting")
                    .help("Lighting · " + controls.lighting.title)
                    icon(controls.pinned ? "pin.fill" : "pin",
                         controls.pinned ? "Unpin window" : "Pin window") { controls.pinned.toggle() }
                }
                .padding(12)
            }
            .overlay(alignment: .bottom) {
                if let message = controls.saveError ?? controls.feedback {
                    HStack {
                        Text(message).font(.callout).lineLimit(3)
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
                if controls.dialog == .layouts {
                    LibraryView(library: controls.library, controls: controls) { controls.dialog = nil }
                } else if let item = controls.selected {
                    let count = controls.layout.subtree(item.id).count - 1
                    VStack(spacing: 12) {
                        Text(count == 1
                             ? "Remove \(item.kind.title) and 1 attached item?"
                             : "Remove \(item.kind.title) and \(count) attached items?")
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
        .onChange(of: controls.side) { controls.applySize() }
        .onChange(of: controls.fps) { controls.applyRate() }
    }

    private func catalog(_ title: String, _ kinds: [ItemKind]) -> some View {
        Menu(title) {
            ForEach(kinds, id: \.self) { kind in
                Button(kind.title) { controls.add(kind) }
            }
        }
    }

    private func name(_ item: RoomItem) -> String {
        let peers = controls.layout.items.filter { $0.kind == item.kind }
        if peers.count > 1, let index = peers.firstIndex(of: item) {
            return "\(item.kind.title) \(index + 1)"
        }
        return item.kind.title
    }

    private func label(_ item: RoomItem) -> String {
        if let parent = controls.layout.item(item.parentID) {
            return name(item) + "  ·  " + name(parent)
        }
        if item.kind.mounted { return name(item) + "  ·  " + item.wall.rawValue.capitalized }
        return name(item)
    }

    @ViewBuilder private func destinations(_ item: RoomItem) -> some View {
        if let parent = controls.layout.item(item.parentID) {
            Button("Select " + name(parent)) { controls.select(parent.id) }
        }
        if item.kind != .duvet && item.kind != .mattress {
            Menu("Nudge") {
                Button("Left") { controls.nudge(-1, 0) }
                Button("Right") { controls.nudge(1, 0) }
                Button(item.kind.mounted ? "Up" : "Back") { controls.nudge(0, -1) }
                Button(item.kind.mounted ? "Down" : "Forward") { controls.nudge(0, 1) }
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

    private var editor: some View {
        HStack(spacing: 5) {
            Menu {
                catalog("Furniture", [.desk, .nightstand, .chair, .plant, .bed, .rug])
                catalog("Workstation", [.monitor, .tower, .deskLamp, .deskMat, .mouse, .keyboard])
                catalog("Decor", [.cat, .mug, .books, .headphones, .succulent, .bedsideLamp])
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
                Text(controls.selected?.kind.title ?? "Drag an item")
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
            Label(controls.selected?.kind.title ?? "Nook", systemImage: "cube")
                .font(.system(size: 13, weight: .medium))
            Spacer()
            Menu {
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
        .overlay {
            if controls.visible {
                TimelineView(.everyMinute) { context in
                    Text(context.date, style: .time)
                        .monospacedDigit().fontWeight(.medium)
                }
            }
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
        .help(title)
        .accessibilityLabel(title)
    }
}
