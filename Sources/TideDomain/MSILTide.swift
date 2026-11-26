import Foundation

public enum MSILTide {
    public struct SpotGroup: Decodable, Sendable {
        public let area: String
        public let spots: [Spot]
    }

    public struct Spot: Decodable, Identifiable, Sendable {
        public let id: String
        public let name: String
        public let latitude: Double
        public let longitude: Double
        public let nearestTideStation: String?

        public var location: MSILCurrent.Location {
            .init(latitude: latitude, longitude: longitude)
        }
    }

    struct Station: Sendable {
        let code: String
        let name: String
        let location: MSILCurrent.Location
    }

    enum Invalid: Error { case station, prediction }

    static func stations(from data: Data) throws -> [Station] {
        let input = try JSONDecoder().decode(StationResponse.self, from: data)
        let stations = try input.features.map { feature -> Station in
            let coordinates = feature.geometry.coordinates
            let properties = feature.properties
            guard feature.geometry.type == nil || feature.geometry.type == "Point",
                  coordinates.count == 2, validCode(properties.stationCode),
                  !properties.nameJa.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw Invalid.station
            }
            let location = MSILCurrent.Location(latitude: coordinates[1], longitude: coordinates[0])
            guard location.isValid else { throw Invalid.station }
            return Station(code: properties.stationCode, name: properties.nameJa, location: location)
        }
        guard !stations.isEmpty, Set(stations.map(\.code)).count == stations.count else { throw Invalid.station }
        return stations
    }

    static func nearestStation(to location: MSILCurrent.Location, in stations: [Station]) -> Station? {
        guard location.isValid else { return nil }
        return stations.min {
            let left = location.distanceIndex(to: $0.location)
            let right = location.distanceIndex(to: $1.location)
            return left == right ? $0.code < $1.code : left < right
        }
    }

    static func prediction(from data: Data, station: Station, day: String) throws -> TideTable {
        let response = try JSONDecoder().decode(TideResponse.self, from: data)
        guard TideTable.validDay(day), response.stationCode == station.code,
              response.interval == nil || response.interval == 60, response.tide.count == 1440 else {
            throw Invalid.prediction
        }
        return TideTable.prediction(stationName: station.name, day: day, heights: response.tide)
    }

    private static func validCode(_ code: String) -> Bool {
        code.utf8.count == 4 && code.utf8.allSatisfy { (48...57).contains($0) }
    }

    private struct StationResponse: Decodable {
        struct Feature: Decodable {
            struct Geometry: Decodable {
                let type: String?
                let coordinates: [Double]
            }

            struct Properties: Decodable {
                let stationCode: String
                let nameJa: String
            }

            let geometry: Geometry
            let properties: Properties
        }

        let features: [Feature]
    }

    private struct TideResponse: Decodable {
        let stationCode: String
        let interval: Int?
        let tide: [Int]
    }
}
