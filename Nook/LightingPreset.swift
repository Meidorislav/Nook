import SwiftUI

enum LightingPreset: String, CaseIterable, Sendable {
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

    var backdrop: [Color] {
        switch self {
        case .morning: [Color(red: 0.39, green: 0.46, blue: 0.90), Color(red: 0.64, green: 0.78, blue: 1)]
        case .sunset: [Color(red: 0.34, green: 0.20, blue: 0.41), Color(red: 0.83, green: 0.44, blue: 0.46)]
        case .rainyNight: [Color(red: 0.015, green: 0.026, blue: 0.16), Color(red: 0.085, green: 0.08, blue: 0.28)]
        }
    }
}
