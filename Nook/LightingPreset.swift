enum LightingPreset: String, CaseIterable, Codable, Sendable {
    case morning, sunset, rainyNight

    var title: String {
        switch self {
        case .morning: "Morning"
        case .sunset: "Sunset"
        case .rainyNight: "Rainy night"
        }
    }

    var symbol: String {
        switch self {
        case .morning: "sun.max.fill"
        case .sunset: "sunset.fill"
        case .rainyNight: "cloud.moon.rain.fill"
        }
    }
}
