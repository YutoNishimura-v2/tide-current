
import MapKit
import SwiftUI
import TideDomain

/// An original, approximate shoreline for offline screenshots of the live map's overlays.
struct DemoBayMap<Arrow: View>: View {
    let points: [MSILCurrent.Point]
    let region: MKCoordinateRegion
    let fishingSpot: MSILTide.Spot?
    let currentReference: MSILCurrent.Location?
    @ViewBuilder let arrow: (MSILCurrent.Point) -> Arrow

    private static var shoreline: [CLLocationCoordinate2D] {
        [
            (35.73, 139.51), (35.73, 140.18), (35.31, 140.18),
            (35.28, 139.78), (35.33, 139.83), (35.40, 139.91),
            (35.49, 139.97), (35.55, 140.06), (35.61, 140.08),
            (35.66, 140.00), (35.68, 139.94), (35.65, 139.85),
            (35.60, 139.81), (35.54, 139.79), (35.48, 139.70),
            (35.40, 139.66), (35.32, 139.68), (35.26, 139.72),
            (35.21, 139.65), (35.21, 139.51)
        ].map { CLLocationCoordinate2D(latitude: $0.0, longitude: $0.1) }
    }

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            ZStack(alignment: .topLeading) {
                Color.teal.opacity(0.22)
                Path { path in
                    path.addLines(Self.shoreline.map { position($0, in: size) })
                    path.closeSubpath()
                }
                .fill(.background)
                ForEach(points.indices, id: \.self) { index in
                    let point = points[index]
                    let coordinate = CLLocationCoordinate2D(latitude: point.location.latitude,
                                                            longitude: point.location.longitude)
                    arrow(point).position(position(coordinate, in: size))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("東京湾").font(.headline)
                    Text("略図").font(.caption)
                }
                .padding(12)
                .background(.background, in: RoundedRectangle(cornerRadius: 8))
                .padding(8)
                if let currentReference {
                    pin(at: currentReference, title: "潮流の基準点", landmark: .reference, in: size)
                }
                if let fishingSpot {
                    pin(at: fishingSpot.location, title: fishingSpot.name, landmark: .fishingSpot, in: size)
                }
            }
        }
        .background(.background)
    }

    private func pin(at location: MSILCurrent.Location, title: String, landmark: CurrentMapLandmark, in size: CGSize) -> some View {
        let point = position(mapCoordinate(location), in: size)
        let anchor = landmark.anchor(fishingSpot: fishingSpot, reference: currentReference)
        return CurrentMapPin(title: title, landmark: landmark)
            .position(x: point.x, y: point.y + (0.5 - anchor.y) * CurrentMapPin.size)
    }

    private func position(_ coordinate: CLLocationCoordinate2D, in size: CGSize) -> CGPoint {
        let x = (coordinate.longitude - region.center.longitude) / region.span.longitudeDelta + 0.5
        let y = (region.center.latitude - coordinate.latitude) / region.span.latitudeDelta + 0.5
        return CGPoint(x: size.width * CGFloat(x), y: size.height * CGFloat(y))
    }
}

enum CurrentMapLandmark {
    case fishingSpot, reference

    var symbol: String {
        switch self {
        case .fishingSpot: "mappin.circle.fill"
        case .reference: "scope"
        }
    }

    // Extend the markers away from each other, even when their coordinates coincide.
    func anchor(fishingSpot: MSILTide.Spot?, reference: MSILCurrent.Location?) -> UnitPoint {
        let northMarker: Self = if let fishingSpot, let reference, fishingSpot.location.latitude < reference.latitude {
            .reference
        } else {
            .fishingSpot
        }
        return self == northMarker ? .bottom : .top
    }
}

struct CurrentMapPin: View {
    static let size: CGFloat = 28
    let title: String
    let landmark: CurrentMapLandmark

    var body: some View {
        Image(systemName: landmark.symbol)
            .font(.system(size: 19, weight: .semibold))
            .foregroundStyle(.primary)
            .frame(width: Self.size, height: Self.size)
            .background(.background, in: Circle())
            .overlay { Circle().strokeBorder(Color.primary.opacity(0.35), lineWidth: 1) }
            .accessibilityLabel(title)
    }
}
