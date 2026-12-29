import CoreLocation

/// Constructed only by the explicit location button. The current location is
/// sampled once. Subsequent forecasts use the saved, rounded coordinates.
@MainActor
final class LocationFix: NSObject, @preconcurrency CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var completion: ((WeatherPlace?) -> Void)?
    private var requested = false

    init(completion: @escaping (WeatherPlace?) -> Void) {
        self.completion = completion
        super.init()
    }

    func request() {
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
        if manager.authorizationStatus == .notDetermined {
            manager.requestWhenInUseAuthorization()
        } else {
            locationManagerDidChangeAuthorization(manager)
        }
    }

    func cancel() {
        completion = nil
        manager.delegate = nil
        manager.stopUpdatingLocation()
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard let completion, let allowed = Self.allowed(manager.authorizationStatus) else { return }
        guard allowed else { completion(nil); return }
        guard !requested else { return }
        requested = true
        manager.requestLocation()
    }

    static func allowed(_ status: CLAuthorizationStatus) -> Bool? {
        switch status {
        case .notDetermined: nil
        case .authorizedAlways: true
        default: false
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let completion else { return }
        guard let fix = locations.last, fix.horizontalAccuracy >= 0 else { completion(nil); return }
        completion(WeatherPlace(name: "My location", latitude: fix.coordinate.latitude,
                                longitude: fix.coordinate.longitude))
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        completion?(nil)
    }
}
