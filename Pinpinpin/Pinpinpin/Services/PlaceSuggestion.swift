import CoreLocation
import MapKit

/// Nom du point d'intérêt Apple Plans le plus proche (commerce, restaurant, parc…).
enum PlaceSuggestion {
    static func nearestName(to location: CLLocation, radius: CLLocationDistance = 60) async -> String? {
        let request = MKLocalPointsOfInterestRequest(center: location.coordinate, radius: radius)
        guard let response = try? await MKLocalSearch(request: request).start() else { return nil }

        var bestName: String?
        var bestDistance = CLLocationDistance.greatestFiniteMagnitude
        for item in response.mapItems {
            guard let name = item.name, !name.isEmpty else { continue }
            let coordinate = item.placemark.coordinate
            let distance = location.distance(from: CLLocation(latitude: coordinate.latitude,
                                                              longitude: coordinate.longitude))
            if distance < bestDistance {
                bestDistance = distance
                bestName = name
            }
        }
        return bestName
    }
}
