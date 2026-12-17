import CoreLocation

/// Background location updates keep the app running, and with it the simulated location.
/// iOS goes back to the real location as soon as the app's connection closes.
final class KeepAlive: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()

    /// Where iOS says the phone is now, real or simulated.
    var lastPlace: Place? { manager.location.map { Place($0.coordinate) } }

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyThreeKilometers
        manager.pausesLocationUpdatesAutomatically = false
    }

    func requestPermission() { manager.requestWhenInUseAuthorization() }

    func start() {
        requestPermission()
        manager.allowsBackgroundLocationUpdates = true
        manager.showsBackgroundLocationIndicator = true
        manager.startUpdatingLocation()
    }

    func stop() {
        manager.stopUpdatingLocation()
        manager.allowsBackgroundLocationUpdates = false
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {}
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}
}
