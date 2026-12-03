import CoreGraphics
import Foundation

public enum CurrentMapDay {
    public static let areaCode = "01"
    public static let hours = 0...23
    public static let tokyoBayCenter = MSILCurrent.Location(latitude: 35.425, longitude: 139.85)
    public static let tokyoBayLatitudeDelta = 0.58
    public static let tokyoBayLongitudeDelta = 0.54

    public struct NormalizedPoint: Equatable, Sendable {
        public let x: Double
        public let y: Double

        public init(x: Double, y: Double) {
            self.x = x
            self.y = y
        }
    }

    public static func normalizedPosition(
        for location: MSILCurrent.Location,
        center: MSILCurrent.Location = tokyoBayCenter,
        latitudeDelta: Double = tokyoBayLatitudeDelta,
        longitudeDelta: Double = tokyoBayLongitudeDelta
    ) -> NormalizedPoint {
        let x = (location.longitude - center.longitude) / longitudeDelta + 0.5
        let y = (center.latitude - location.latitude) / latitudeDelta + 0.5
        return NormalizedPoint(x: x, y: y)
    }

    /// Fit the bay at the viewport's aspect ratio, shifting only as much as needed
    /// to keep the landmarks inside the unobstructed part of the map.
    public static func fittedMapRect(base: CGRect, landmarks: [CGPoint], viewport: CGSize,
                                     visible: CGRect) -> CGRect {
        guard !landmarks.isEmpty, viewport.width > 0, viewport.height > 0,
              visible.width > 0, visible.height > 0 else { return base }
        let xs = landmarks.map(\.x)
        let ys = landmarks.map(\.y)
        guard let west = xs.min(), let east = xs.max(), let north = ys.min(), let south = ys.max()
        else { return base }
        let scale = max(base.width / viewport.width, base.height / viewport.height,
                        (east - west) / visible.width, (south - north) / visible.height)
        let width = viewport.width * scale
        let height = viewport.height * scale
        let x = min(west - visible.minX * scale, max(east - visible.maxX * scale, base.midX - width / 2))
        let y = min(north - visible.minY * scale, max(south - visible.maxY * scale, base.midY - height / 2))
        return CGRect(x: x, y: y, width: width, height: height)
    }

    public struct SpotTide {
        public let heightCm: Double
        public let trend: CatchConditions.Trend?
        public let nextTurn: TideTable.Event?
        public let nextTurnIsFollowingDay: Bool
    }

    public static func spotTide(hour: Int, table: TideTable, followingDay: TideTable?) -> SpotTide? {
        guard let height = table.hourlyReading(at: hour) else { return nil }
        let state = CatchConditions.tideState(in: table, day: table.day, minute: height.minute)
        let nextToday = state?.nextTurn
        let next = nextToday ?? followingDay?.events.first
        return SpotTide(heightCm: height.heightCm, trend: state?.trend,
                        nextTurn: next, nextTurnIsFollowingDay: nextToday == nil && next != nil)
    }

    public enum SpeedStep: Int, CaseIterable {
        case underHalf, halfToOne, oneToTwo, twoOrMore

        public init(knots: Double) {
            switch knots {
            case ..<0.5: self = .underHalf
            case ..<1: self = .halfToOne
            case ..<2: self = .oneToTwo
            default: self = .twoOrMore
            }
        }
    }

    public struct Mark: Identifiable {
        public let hour: Int
        public let isSlack: Bool
        public let isTurn: Bool
        public var id: Int { hour }
        public var position: Double { Double(hour) / Double(hours.upperBound) }
    }

    public static func hourlyTimes(for day: String) throws -> [String] {
        guard TideTable.validDay(day) else { throw MSILCurrent.ValidationError.invalidRequest }
        let prefix = day.replacingOccurrences(of: "-", with: "")
        return hours.map { prefix + String(format: "%02d00", $0) }
    }

    public static func cacheKey(for day: String, areaCode: String = Self.areaCode) throws -> String {
        guard TideTable.validDay(day), areaCode.utf8.count == 2,
              areaCode.utf8.allSatisfy({ (48...57).contains($0) }) else {
            throw MSILCurrent.ValidationError.invalidRequest
        }
        return "msil-v3-\(areaCode)-\(day).json"
    }

    public static func marks(for location: MSILCurrent.Location,
                             predictions: [MSILCurrent.Prediction]) throws -> [Mark] {
        return try MSILCurrent.timeStrip(for: location, predictions: predictions).compactMap { reading in
            guard reading.isSlack || reading.isTurn,
                  let hour = Int(reading.time.dropFirst(8).prefix(2)) else { return nil }
            return Mark(hour: hour, isSlack: reading.isSlack, isTurn: reading.isTurn)
        }
    }
}
