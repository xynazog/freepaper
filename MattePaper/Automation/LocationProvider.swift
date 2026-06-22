import CoreLocation
import Foundation

/// Thin CoreLocation wrapper used only by the circadian (solar) schedule.
///
/// Location is requested **lazily** — only when the user actually turns on the
/// sunrise/sunset schedule — and the last known coordinate is cached so we don't
/// need a fix on every launch. If permission is denied, the schedule UI offers a
/// manual latitude/longitude fallback instead.
@MainActor
final class LocationProvider: NSObject, ObservableObject {

    private let manager = CLLocationManager()
    private let defaults = UserDefaults.standard

    /// Called whenever authorization status or the cached coordinate changes.
    var onChange: (() -> Void)?

    @Published private(set) var authorizationStatus: CLAuthorizationStatus

    override init() {
        authorizationStatus = manager.authorizationStatus
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyReduced
    }

    /// The most recent coordinate (from CoreLocation), if any.
    var coordinate: CLLocationCoordinate2D? {
        guard defaults.object(forKey: Keys.lat) != nil else { return nil }
        return CLLocationCoordinate2D(latitude: defaults.double(forKey: Keys.lat),
                                      longitude: defaults.double(forKey: Keys.lon))
    }

    var isAuthorized: Bool {
        authorizationStatus == .authorized || authorizationStatus == .authorizedAlways
    }

    var isDenied: Bool {
        authorizationStatus == .denied || authorizationStatus == .restricted
    }

    /// Ask for permission (if not decided) and request a one-shot location.
    func requestIfNeeded() {
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .authorized, .authorizedAlways:
            manager.requestLocation()
        default:
            break
        }
    }

    private enum Keys {
        static let lat = "locationLatitude"
        static let lon = "locationLongitude"
    }
}

extension LocationProvider: CLLocationManagerDelegate {
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        authorizationStatus = manager.authorizationStatus
        if isAuthorized { manager.requestLocation() }
        onChange?()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last else { return }
        defaults.set(loc.coordinate.latitude, forKey: Keys.lat)
        defaults.set(loc.coordinate.longitude, forKey: Keys.lon)
        onChange?()
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // Keep any previously cached coordinate; nothing else to do.
    }
}
