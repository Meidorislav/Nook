import SwiftUI

struct WeatherSettings: View {
    @ObservedObject var service: WeatherService
    @State private var query = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if let name = service.locationName {
                    HStack {
                        (name == "My location" ? Text("My location") : Text(name)).fontWeight(.semibold).lineLimit(2)
                        Spacer()
                        Button("Go offline") { service.select(nil) }
                            .help("Stop updates and clear saved weather and location")
                    }
                    if let reading = service.reading {
                        HStack {
                            Label(LocalizedStringKey(reading.kind.title), systemImage: reading.kind.symbol)
                            Text("\(Int(reading.temperature.rounded())) °C")
                            Spacer()
                            Text("\(reading.fetchedAt, style: .relative) ago").foregroundStyle(.secondary)
                        }
                        .font(.callout)
                    }
                    if let status = service.status { Text(LocalizedStringKey(status)).foregroundStyle(.secondary) }
                    Divider()
                }
                Text("Open-Meteo receives your city search. If you choose a city or use your location, Nook saves coordinates rounded to 0.01° and sends them for updates while the room or weather settings are open.")
                    .font(.callout).fixedSize(horizontal: false, vertical: true)
                HStack {
                    TextField("City name", text: $query)
                        .onChange(of: query) { service.cancelLookup() }
                        .onSubmit { service.find(query) }
                    Button("Search") { service.find(query) }
                        .disabled(query.trimmingCharacters(in: .whitespacesAndNewlines).count < 2)
                }
                if let message = service.lookupMessage {
                    Text(LocalizedStringKey(message)).foregroundStyle(.secondary)
                }
                ForEach(Array(service.matches.enumerated()), id: \.offset) { _, place in
                    Button {
                        service.select(place)
                        query = ""
                    } label: {
                        HStack {
                            Text(place.name).multilineTextAlignment(.leading)
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                if service.searching {
                    HStack {
                        ProgressView().controlSize(.small)
                        Button("Cancel", action: service.cancelLookup)
                    }
                } else {
                    Button("Use my location", systemImage: "location", action: service.useLocation)
                }
                Text("Weather scenes adapted from [Open-Meteo](https://open-meteo.com/). Cities by [GeoNames](https://www.geonames.org/). [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 3)
            .controlSize(.small)
        }
        .onDisappear { service.cancelLookup() }
    }
}
