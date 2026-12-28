import SwiftUI

@MainActor
final class Controls: ObservableObject {
    @Published var pinned = false
    @Published var selection: String?
    @Published var problem: String?
    @Published var visible = false
    @Published var fps = 60
    @Published var side: CGFloat = 480
    var applySize: () -> Void = {}
    var applyRate: () -> Void = {}
}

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
                    icon("arrow.counterclockwise", "Reset view") { room.reset() }
                    Spacer()
                    icon(controls.pinned ? "pin.fill" : "pin",
                         controls.pinned ? "Unpin window" : "Pin window") { controls.pinned.toggle() }
                }
                .padding(12)
            }
            HStack {
                Label(controls.selection ?? "Desk", systemImage: "cube")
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
            .padding(.horizontal, 16)
            .frame(height: 40)
            .overlay {
                if controls.visible {
                    TimelineView(.everyMinute) { context in
                        Text(context.date, style: .time)
                            .monospacedDigit().fontWeight(.medium)
                    }
                }
            }
            .background(.regularMaterial)
        }
        .onChange(of: controls.side) { controls.applySize() }
        .onChange(of: controls.fps) { controls.applyRate() }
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
