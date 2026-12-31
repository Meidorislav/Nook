import SwiftUI

struct PetMenu: View {
    @ObservedObject var controls: Controls
    let room: RoomView
    let pet: RoomItem

    var body: some View {
        let pets = controls.layout.items.filter { $0.kind == .cat }
        Menu {
            if pets.count > 1 {
                Picker("Active cat", selection: Binding(get: { pet.id }, set: { controls.petID = $0 })) {
                    ForEach(pets) { entry in
                        Text("Cat \((pets.firstIndex(of: entry) ?? 0) + 1)").tag(entry.id)
                    }
                }
            }
            Button(LocalizedStringKey(controls.following ? "Return to room" : "Follow cat"),
                   systemImage: controls.following ? "arrow.down.right.and.arrow.up.left" : "viewfinder") {
                controls.following.toggle()
            }
            Divider()
            Button("Say hello", systemImage: "hand.wave") { room.ask(.greet, of: pet.id) }
            Button("Play", systemImage: "tennisball") { room.ask(.play, of: pet.id) }
            Button("Explore", systemImage: "pawprint") { room.ask(.roam, of: pet.id) }
            Button("Nap at home", systemImage: "moon.zzz") { room.ask(.nap, of: pet.id) }
            let targets = room.destinations(for: pet.id)
            if !targets.isEmpty {
                Menu("Visit") {
                    ForEach(targets, id: \.self) { kind in
                        Button(LocalizedStringKey(kind == .window ? "Windowsill" : kind.title)) {
                            room.ask(.visit(kind), of: pet.id)
                        }
                    }
                }
            }
            Divider()
            Picker("Coat", selection: Binding(get: { pet.coat ?? .ginger }, set: { controls.setCoat($0) })) {
                ForEach(CatCoat.allCases, id: \.self) { coat in
                    Text(LocalizedStringKey(coat.rawValue.capitalized)).tag(coat)
                }
            }
            .disabled(controls.readOnly)
        } label: {
            Image(systemName: controls.following ? "viewfinder" : "pawprint.fill")
                .font(.system(size: 15, weight: .medium))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .frame(width: 32, height: 32)
        .background(.regularMaterial, in: Circle())
        .contentShape(Circle())
        .accessibilityLabel("Cat")
        .help("Cat")
    }
}
