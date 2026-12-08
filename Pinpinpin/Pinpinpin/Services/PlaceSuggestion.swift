import CoreLocation
import MapKit

/// Point d'intérêt Apple Plans le plus proche (commerce, restaurant, parc…).
enum PlaceSuggestion {
    struct Place: Equatable {
        let name: String
        /// Type de lieu Apple Plans (`MKPointOfInterestCategory.rawValue`), s'il est connu.
        let category: String?
    }

    static func nearest(to location: CLLocation, radius: CLLocationDistance = 60) async -> Place? {
        let request = MKLocalPointsOfInterestRequest(center: location.coordinate, radius: radius)
        guard let response = try? await MKLocalSearch(request: request).start() else { return nil }

        var best: Place?
        var bestDistance = CLLocationDistance.greatestFiniteMagnitude
        for item in response.mapItems {
            guard let name = item.name, !name.isEmpty else { continue }
            let coordinate = item.placemark.coordinate
            let distance = location.distance(from: CLLocation(latitude: coordinate.latitude,
                                                              longitude: coordinate.longitude))
            if distance < bestDistance {
                bestDistance = distance
                best = Place(name: name, category: item.pointOfInterestCategory?.rawValue)
            }
        }
        return best
    }

    static func nearestName(to location: CLLocation, radius: CLLocationDistance = 60) async -> String? {
        await nearest(to: location, radius: radius)?.name
    }
}
