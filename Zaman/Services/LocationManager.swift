import Combine
import CoreLocation
import Foundation

final class LocationManager: NSObject, ObservableObject {
    static let shared = LocationManager()

    @Published private(set) var currentLocation: CLLocation?
    @Published private(set) var resolvedLocation: ResolvedLocation?
    @Published private(set) var authorizationStatus: CLAuthorizationStatus
    @Published private(set) var error: String?

    private let manager: CLLocationManager
    private let geocoder = CLGeocoder()
    private var lastResolvedCoordinate: CLLocation?
    private var resolveGeneration = 0
    private(set) var isAutomaticUpdatesEnabled = false

    init(manager: CLLocationManager = CLLocationManager()) {
        self.manager = manager
        authorizationStatus = manager.authorizationStatus
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
        manager.distanceFilter = 5_000
    }

    func requestLocation() {
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .authorized, .authorizedAlways:
            manager.requestLocation()
        case .denied, .restricted:
            publishAuthorization(manager.authorizationStatus)
        @unknown default:
            break
        }
    }

    func setAutomaticUpdates(_ enabled: Bool) {
        resolveGeneration += 1
        isAutomaticUpdatesEnabled = enabled
        if enabled {
            manager.startUpdatingLocation()
            requestLocation()
        } else {
            manager.stopUpdatingLocation()
            geocoder.cancelGeocode()
        }
    }

    func resolve(city: City) async throws -> ResolvedLocation {
        let placemarks = try await geocoder.geocodeAddressString("\(city.name), \(city.countryCode)")
        guard let placemark = placemarks.first,
              let coordinate = placemark.location?.coordinate,
              CLLocationCoordinate2DIsValid(coordinate),
              let timezone = placemark.timeZone?.identifier else {
            throw CLError(.geocodeFoundNoResult)
        }
        let label = [placemark.locality, placemark.administrativeArea, placemark.country]
            .compactMap { $0 }
            .joined(separator: ", ")
        return ResolvedLocation(
            latitude: coordinate.latitude,
            longitude: coordinate.longitude,
            label: label.isEmpty ? city.name : label,
            timezone: timezone
        )
    }

    func stop() {
        resolveGeneration += 1
        isAutomaticUpdatesEnabled = false
        manager.stopUpdatingLocation()
        geocoder.cancelGeocode()
    }

    func isSignificantMovement(from old: CLLocation?, to new: CLLocation) -> Bool {
        guard let old else { return true }
        return old.distance(from: new) >= 5_000
    }

    private func publishAuthorization(_ status: CLAuthorizationStatus) {
        DispatchQueue.main.async { [weak self] in self?.authorizationStatus = status }
    }

    private func resolve(_ location: CLLocation) {
        guard isAutomaticUpdatesEnabled else { return }
        guard isSignificantMovement(from: lastResolvedCoordinate, to: location) else { return }
        resolveGeneration += 1
        let generation = resolveGeneration
        geocoder.cancelGeocode()
        geocoder.reverseGeocodeLocation(location) { [weak self] placemarks, error in
            let placemark = placemarks?.first
            guard let timezone = placemark?.timeZone?.identifier else {
                DispatchQueue.main.async {
                    guard let self, self.isAutomaticUpdatesEnabled, self.resolveGeneration == generation else { return }
                    self.error = error?.localizedDescription ?? "Could not determine the local timezone."
                }
                return
            }
            let label = [placemark?.locality, placemark?.administrativeArea, placemark?.country]
                .compactMap { $0 }
                .joined(separator: ", ")
            let resolved = ResolvedLocation(
                latitude: location.coordinate.latitude,
                longitude: location.coordinate.longitude,
                label: label.isEmpty ? "Current location" : label,
                timezone: timezone
            )
            DispatchQueue.main.async {
                guard let self else { return }
                guard self.isAutomaticUpdatesEnabled, self.resolveGeneration == generation else { return }
                self.lastResolvedCoordinate = location
                self.resolvedLocation = resolved
                self.error = error?.localizedDescription
            }
        }
    }

}

extension LocationManager: CLLocationManagerDelegate {
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        publishAuthorization(manager.authorizationStatus)
        if isAutomaticUpdatesEnabled,
           manager.authorizationStatus == .authorized || manager.authorizationStatus == .authorizedAlways {
            manager.requestLocation()
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last, location.horizontalAccuracy >= 0 else { return }
        DispatchQueue.main.async {
            self.currentLocation = location
            self.error = nil
        }
        guard isAutomaticUpdatesEnabled else { return }
        resolve(location)
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        DispatchQueue.main.async { self.error = error.localizedDescription }
    }
}
