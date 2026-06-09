import Foundation
import CoreLocation
#if canImport(GooglePlaces)
import GooglePlaces
#endif

/// Google Places Autocomplete for the location picker — so a searched place ("Mercer Island
/// High School") resolves to Google's exact coordinate. Uses the same API key as the map
/// (provided in MapsBootstrap). Requires the **Places API** enabled on that key in Google Cloud.
final class GooglePlacesSearch: ObservableObject {
    struct Prediction: Identifiable, Hashable {
        let id: String        // Google placeID
        let title: String
        let subtitle: String
    }

    @Published var results: [Prediction] = []

    #if canImport(GooglePlaces)
    private let client = GMSPlacesClient.shared()
    private var token = GMSAutocompleteSessionToken()
    private var biasCenter: CLLocationCoordinate2D?

    func setBias(_ center: CLLocationCoordinate2D?) {
        if let center, CLLocationCoordinate2DIsValid(center),
           !(center.latitude == 0 && center.longitude == 0) {
            biasCenter = center
        } else {
            biasCenter = nil
        }
    }

    func update(_ query: String) {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { results = []; return }
        let filter = GMSAutocompleteFilter()
        if let c = biasCenter {
            let d = 0.3   // ~33 km box
            filter.locationBias = GMSPlaceRectangularLocationOption(
                CLLocationCoordinate2D(latitude: c.latitude + d, longitude: c.longitude + d),
                CLLocationCoordinate2D(latitude: c.latitude - d, longitude: c.longitude - d))
        }
        client.findAutocompletePredictions(fromQuery: q, filter: filter, sessionToken: token) { [weak self] preds, error in
            DispatchQueue.main.async {
                if let error {
                    print("[Places] autocomplete error: \(error.localizedDescription)")
                    self?.results = []
                    return
                }
                self?.results = (preds ?? []).prefix(6).map {
                    Prediction(id: $0.placeID,
                               title: $0.attributedPrimaryText.string,
                               subtitle: $0.attributedSecondaryText?.string ?? "")
                }
            }
        }
    }

    /// Resolve a prediction to its precise coordinate via Place Details.
    func resolve(_ prediction: Prediction) async -> (String, CLLocationCoordinate2D)? {
        await withCheckedContinuation { (cont: CheckedContinuation<(String, CLLocationCoordinate2D)?, Never>) in
            client.fetchPlace(fromPlaceID: prediction.id, placeFields: [.coordinate, .name],
                              sessionToken: token) { [weak self] place, error in
                self?.token = GMSAutocompleteSessionToken()   // a details fetch ends the session
                if let place {
                    cont.resume(returning: (place.name ?? prediction.title, place.coordinate))
                } else {
                    if let error { print("[Places] fetchPlace error: \(error.localizedDescription)") }
                    cont.resume(returning: nil)
                }
            }
        }
    }
    #else
    func setBias(_ center: CLLocationCoordinate2D?) {}
    func update(_ query: String) {}
    func resolve(_ prediction: Prediction) async -> (String, CLLocationCoordinate2D)? { nil }
    #endif

    /// Last-resort geocode for free-typed text Google didn't predict.
    func geocode(_ text: String) async -> CLLocationCoordinate2D? {
        try? await CLGeocoder().geocodeAddressString(text).first?.location?.coordinate
    }
}
