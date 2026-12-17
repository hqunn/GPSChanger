import CoreLocation

/// A point on the map.
struct Place: Codable, Equatable {
    var latitude: Double
    var longitude: Double

    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }

    /// "10.77250, 106.69800"
    var text: String { String(format: "%.5f, %.5f", latitude, longitude) }

    init(latitude: Double, longitude: Double) {
        self.latitude = latitude
        self.longitude = longitude
    }

    init(_ coordinate: CLLocationCoordinate2D) {
        self.init(latitude: coordinate.latitude, longitude: coordinate.longitude)
    }

    /// Reads "lat, lng" or "lat lng". Returns nil for anything else.
    init?(text: String) {
        let parts = text.split(whereSeparator: { ", ;\t\n()".contains($0) })
        guard parts.count == 2, let latitude = Double(parts[0]), let longitude = Double(parts[1]),
              (-90...90).contains(latitude), (-180...180).contains(longitude) else { return nil }
        self.init(latitude: latitude, longitude: longitude)
    }

    /// The point this many meters to the north and east.
    func moved(north: Double, east: Double) -> Place {
        let metersPerDegree = 111_320.0
        let eastScale = max(0.01, cos(latitude * .pi / 180))
        var newLongitude = longitude + east / (metersPerDegree * eastScale)
        if newLongitude > 180 { newLongitude -= 360 }
        if newLongitude < -180 { newLongitude += 360 }
        return Place(latitude: min(90, max(-90, latitude + north / metersPerDegree)), longitude: newLongitude)
    }

    func distance(to other: Place) -> Double {
        CLLocation(latitude: latitude, longitude: longitude)
            .distance(from: CLLocation(latitude: other.latitude, longitude: other.longitude))
    }
}
