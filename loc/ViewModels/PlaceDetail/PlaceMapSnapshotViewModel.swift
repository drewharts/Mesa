//
//  PlaceMapSnapshotViewModel.swift
//  loc
//
//  Renders (and caches per place id) the small static map with a pin shown on place detail.
//  The image is nil until ready, so the map row simply does not exist while loading.
//

import CoreLocation
import MapKit
import UIKit

@MainActor
final class PlaceMapSnapshotViewModel: ObservableObject {
    /// Snapshot height in points.
    static let height: CGFloat = 120
    private static let cacheLimit: Int = 40
    private static var cache: [String: UIImage] = [:]

    @Published private(set) var image: UIImage?

    /// Loads the snapshot for a place (from the cache when possible); clears it when there is no usable coordinate.
    func load(placeId: String, coordinate: CLLocationCoordinate2D?) async {
        guard let coordinate, coordinate.isValidForNavigation else {
            image = nil
            return
        }
        if let cached = Self.cache[placeId] {
            image = cached
            return
        }
        image = nil
        guard let rendered = await render(coordinate: coordinate), !Task.isCancelled else { return }
        store(rendered, for: placeId)
        image = rendered
    }

    /// Takes a map snapshot centered on the coordinate and draws the pin on it; nil when MapKit fails.
    private func render(coordinate: CLLocationCoordinate2D) async -> UIImage? {
        let options = MKMapSnapshotter.Options()
        options.region = MKCoordinateRegion(center: coordinate, latitudinalMeters: 450, longitudinalMeters: 450)
        options.size = CGSize(width: max(UIScreen.main.bounds.width - 32, 200), height: Self.height)
        options.pointOfInterestFilter = .excludingAll
        guard let snapshot = try? await MKMapSnapshotter(options: options).start() else { return nil }
        return Self.drawPin(on: snapshot, at: coordinate)
    }

    /// Returns the snapshot image with a red pin drawn at the coordinate.
    private static func drawPin(on snapshot: MKMapSnapshotter.Snapshot, at coordinate: CLLocationCoordinate2D) -> UIImage {
        let point = snapshot.point(for: coordinate)
        let configuration = UIImage.SymbolConfiguration(pointSize: 30, weight: .semibold)
        let pin = UIImage(systemName: "mappin.circle.fill", withConfiguration: configuration)?
            .withTintColor(.systemRed, renderingMode: .alwaysOriginal)
        return UIGraphicsImageRenderer(size: snapshot.image.size).image { _ in
            snapshot.image.draw(at: .zero)
            guard let pin else { return }
            pin.draw(at: CGPoint(x: point.x - pin.size.width / 2, y: point.y - pin.size.height / 2))
        }
    }

    /// Caches the image, dropping an arbitrary older entry when the cache is full.
    private func store(_ image: UIImage, for placeId: String) {
        if Self.cache.count >= Self.cacheLimit, let evicted = Self.cache.keys.first {
            Self.cache.removeValue(forKey: evicted)
        }
        Self.cache[placeId] = image
    }
}
