import SwiftUI

struct LibraryView: View {
    @ObservedObject var library: RoomLibrary
    @ObservedObject var controls: Controls
    let onClose: () -> Void

    private enum Action {
        case duplicate
        case rename(RoomLibrary.Entry)
        case archive(RoomLibrary.Entry)
    }

    @State private var action: Action?
    @State private var draft = ""
    @State private var error: String?
    @State private var trash = false
    @FocusState private var naming: Bool

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text(LocalizedStringKey(trash ? "Layout Trash" : "Layouts")).font(.headline)
                Spacer()
                Button(LocalizedStringKey(trash ? "Back" : "Trash")) {
                    cancel()
                    trash.toggle()
                }
                .controlSize(.small)
                Button("Close layouts", systemImage: "xmark.circle.fill", action: onClose)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
            }
            Divider()
            let entries = library.rooms.filter { $0.archived == trash }
            ScrollView {
                VStack(spacing: 4) {
                    ForEach(entries) { entry in row(entry) }
                }
                .padding(.trailing, 4)
            }
            .frame(height: 110)
            .overlay {
                if entries.isEmpty { Text("Trash is empty").foregroundStyle(.secondary) }
            }
            .disabled(action != nil)
            Divider()
            if let message = error ?? library.warning {
                Text(controls.preferences.language.text(message)).font(.callout).lineLimit(3).foregroundStyle(.secondary)
            }
            switch action {
            case .none:
                if trash {
                    Text("Removed layouts stay here until you restore them.")
                        .font(.caption).foregroundStyle(.secondary)
                } else {
                    Button("Duplicate layout", systemImage: "plus.square.on.square") {
                        draft = ""
                        error = nil
                        action = .duplicate
                    }
                    .disabled(controls.readOnly || controls.saveError != nil)
                }
            case .duplicate:
                nameField("Duplicate") {
                    let copy = try library.duplicate(controls.layout, named: draft)
                    cancel()
                    try open(copy)
                }
            case .rename(let entry):
                nameField("Rename") {
                    try library.rename(entry.id, to: draft)
                    cancel()
                }
            case .archive(let entry):
                Text("Move “\(entry.name)” to Trash?").lineLimit(2)
                HStack {
                    Button("Cancel", action: cancel)
                    Button("Move to Trash", role: .destructive) {
                        perform {
                            try library.setArchived(true, for: entry.id)
                            cancel()
                        }
                    }
                }
            }
        }
        .padding(14)
        .frame(width: 318)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.18), radius: 12, y: 4)
        .onExitCommand { if action == nil { onClose() } else { cancel() } }
    }

    private func row(_ entry: RoomLibrary.Entry) -> some View {
        let active = library.selectedID == entry.id
        return HStack {
            if trash {
                Text(entry.name == "My room" ? controls.preferences.language.text("My room") : entry.name).lineLimit(1)
                Spacer()
                Button("Restore") { perform { try library.setArchived(false, for: entry.id) } }
            } else {
                Button {
                    if active { onClose() } else { perform { try open(entry) } }
                } label: {
                    HStack {
                        Image(systemName: active ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(active ? Color.accentColor : Color.secondary)
                        Text(entry.name == "My room" ? controls.preferences.language.text("My room") : entry.name).lineLimit(1)
                        Spacer()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(active ? "Current layout, \(entry.name)" : "Open \(entry.name)")
                Button("Rename \(entry.name)", systemImage: "pencil") {
                    error = nil
                    draft = entry.name
                    action = .rename(entry)
                }
                .labelStyle(.iconOnly)
                .help("Rename layout")
                Button("Remove \(entry.name)", systemImage: "trash") {
                    error = nil
                    action = .archive(entry)
                }
                .labelStyle(.iconOnly)
                .disabled(!library.canArchive(entry))
                .help(Text(LocalizedStringKey(library.canArchive(entry) ? "Move to Trash" : "Only inactive copies can be removed")))
            }
        }
        .controlSize(.small)
        .frame(height: 26)
    }

    private func nameField(_ title: String, submit: @escaping () throws -> Void) -> some View {
        VStack {
            TextField("Layout name", text: $draft)
                .focused($naming)
                .onAppear { naming = true }
                .onSubmit { perform(submit) }
            HStack {
                Spacer()
                Button("Cancel", action: cancel)
                Button(LocalizedStringKey(title)) { perform(submit) }.buttonStyle(.borderedProminent)
            }
        }
    }

    private func cancel() {
        action = nil
        error = nil
        naming = false
    }

    private func open(_ entry: RoomLibrary.Entry) throws {
        try library.select(entry.id, using: controls.switchRoom)
        onClose()
    }

    private func perform(_ operation: () throws -> Void) {
        error = nil
        do { try operation() }
        catch { self.error = error.localizedDescription }
    }
}
