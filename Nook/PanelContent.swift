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
                LinearGradient(colors: [Color(red: 0.46, green: 0.52, blue: 0.93),
                                        Color(red: 0.65, green: 0.80, blue: 1)],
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
                    Spacer()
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
        .onChange(of: controls.side) { controls.applySize() }
        .onChange(of: controls.fps) { controls.applyRate() }
    }

    private var editor: some View {
        HStack(spacing: 5) {
            Menu {
                ForEach(ItemKind.allCases, id: \.self) { kind in
                    Button(kind.title) { controls.add(kind) }
                }
                Divider()
                Button("Restore starter room") { controls.restore() }
            } label: { Label("Add", systemImage: "plus") }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .accessibilityLabel("Add item")
            Spacer()
            Menu {
                ForEach(Array(controls.layout.items.enumerated()), id: \.element.id) { index, item in
                    Button("\(index + 1). \(item.kind.title)") { controls.select(item.id) }
                }
            } label: {
                Text(controls.selected?.kind.title ?? "Drag an item")
                    .lineLimit(1).fontWeight(.medium)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .accessibilityLabel("Select item")
            Spacer()
            let window = controls.selected?.kind == .window
            Group {
                icon(window ? "arrow.left.arrow.right" : "rotate.right",
                     window ? "Move to other wall" : "Rotate 90 degrees") { controls.rotate() }
                icon("trash", "Remove item") { controls.remove() }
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
