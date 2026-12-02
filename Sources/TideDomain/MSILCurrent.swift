import Foundation

public enum MSILCurrent {
    public struct Location: Hashable, Sendable {
        public let latitude: Double
        public let longitude: Double

        public init(latitude: Double, longitude: Double) {
            self.latitude = latitude
            self.longitude = longitude
        }

        var isValid: Bool {
            (-90...90).contains(latitude) && (-180...180).contains(longitude)
        }

        func distanceIndex(to other: Location) -> Double {
            // The haversine is monotonic in great-circle distance.
            let radians = Double.pi / 180
            let latitudeSine = sin((other.latitude - latitude) * radians / 2)
            let longitudeSine = sin((other.longitude - longitude) * radians / 2)
            return latitudeSine * latitudeSine +
                cos(latitude * radians) * cos(other.latitude * radians) * longitudeSine * longitudeSine
        }
    }

    public struct Point: Sendable {
        public let location: Location
        public let direction: Double
        public let speedMs: Double
        public let speedKt: Double

        public init(location: Location, direction: Double, speedMs: Double, speedKt: Double) {
            self.location = location
            self.direction = direction
            self.speedMs = speedMs
            self.speedKt = speedKt
        }
    }

    public struct Prediction: Sendable {
        public let time: String
        public let points: [Point]

        public init(time: String, points: [Point]) {
            self.time = time
            self.points = points
        }
    }

    public struct Reading {
        public let time: String
        public let point: Point
        public let isSlack: Bool
        public let isTurn: Bool
    }

    public enum ValidationError: Error {
        case invalidResponse, invalidSeries, invalidRequest, emptyResponse
    }

    public static func parse(_ data: Data) throws -> [Point] {
        let collection = try JSONDecoder().decode(Collection.self, from: data)
        guard collection.type == "FeatureCollection" else { throw ValidationError.invalidResponse }
        guard !collection.features.isEmpty else { throw ValidationError.emptyResponse }
        return try collection.features.map { feature in
            let coordinates = feature.geometry.coordinates
            guard feature.type == "Feature", feature.geometry.type == "Point", coordinates.count == 2 else {
                throw ValidationError.invalidResponse
            }
            let location = Location(latitude: coordinates[1], longitude: coordinates[0])
            let properties = feature.properties
            guard location.isValid, (0...360).contains(properties.currentDirection),
                  properties.currentSpeedMs.isFinite, properties.currentSpeedMs >= 0,
                  properties.currentSpeedKt.isFinite, properties.currentSpeedKt >= 0 else {
                throw ValidationError.invalidResponse
            }
            return Point(location: location, direction: properties.currentDirection,
                         speedMs: properties.currentSpeedMs, speedKt: properties.currentSpeedKt)
        }
    }

    public static func nearestPoint(to location: Location, in points: [Point]) -> Point? {
        guard location.isValid else { return nil }
        return points.min {
            location.distanceIndex(to: $0.location) < location.distanceIndex(to: $1.location)
        }
    }

    public static func timeStrip(for location: Location, predictions: [Prediction]) throws -> [Reading] {
        guard location.isValid, predictions.allSatisfy({ validTime($0.time) }),
              Set(predictions.map(\.time)).count == predictions.count else {
            throw ValidationError.invalidSeries
        }
        let sorted = predictions.sorted { $0.time < $1.time }
        let formatter = predictionTimeFormatter()
        let dates = sorted.map { formatter.date(from: $0.time) }
        let hasPreviousHour = dates.indices.map { index in
            guard index > 0, let previous = dates[index - 1], let current = dates[index] else { return false }
            return current.timeIntervalSince(previous) == 3600
        }
        let points = try sorted.map { prediction in
            guard let point = nearestPoint(to: location, in: prediction.points) else {
                throw ValidationError.invalidSeries
            }
            return point
        }
        var minimumStarts: Set<Int> = []
        var start = 0
        for end in points.indices {
            let speed = points[end].speedKt
            let nextSpeed = end + 1 < points.count && hasPreviousHour[end + 1] ? points[end + 1].speedKt : nil
            if nextSpeed == speed { continue }
            let previousSpeed = hasPreviousHour[start] ? points[start - 1].speedKt : nil
            // A nonzero minimum needs a higher reading on both sides. An observed zero
            // can be marked at the edge, and a flat minimum is marked at its first hour.
            if (previousSpeed ?? .infinity) > speed, (nextSpeed ?? .infinity) > speed,
               speed == 0 || (previousSpeed != nil && nextSpeed != nil) {
                minimumStarts.insert(start)
            }
            start = end + 1
        }
        return sorted.indices.map { index in
            let point = points[index]
            let change = hasPreviousHour[index] ? abs(point.direction - points[index - 1].direction) : 0
            let isTurn = min(change, 360 - change) > 90
            return Reading(time: sorted[index].time, point: point,
                           isSlack: minimumStarts.contains(index) || isTurn, isTurn: isTurn)
        }
    }

    static func predictionTimeFormatter() -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = PaidPredictions.calendar
        formatter.timeZone = PaidPredictions.calendar.timeZone
        formatter.dateFormat = "yyyyMMddHHmm"
        return formatter
    }

    public static func request(areaCode: String, time: String, relayBaseURL: String) throws -> URLRequest {
        guard areaCode.utf8.count == 2, asciiDigits(areaCode), validTime(time) else {
            throw ValidationError.invalidRequest
        }
        return try relayRequest(baseURL: relayBaseURL, path: "/current", query: [
            URLQueryItem(name: "areaCode", value: areaCode), URLQueryItem(name: "time", value: time),
        ])
    }

    static func relayRequest(baseURL: String, path: String, query: [URLQueryItem],
                             timeout: TimeInterval = 8) throws -> URLRequest {
        guard var components = URLComponents(string: baseURL),
              let host = components.host, !host.isEmpty,
              isAllowedScheme(components.scheme, host: host),
              components.user == nil, components.password == nil,
              components.query == nil, components.fragment == nil,
              components.path.isEmpty || components.path == "/" else {
            throw ValidationError.invalidRequest
        }
        components.path = path
        components.queryItems = query.isEmpty ? nil : query
        guard let url = components.url else { throw ValidationError.invalidRequest }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
        request.httpMethod = "GET"
        return request
    }

    private static func isAllowedScheme(_ scheme: String?, host: String) -> Bool {
        if scheme == "https" { return true }
        #if DEBUG && targetEnvironment(simulator)
        if scheme == "http", host == "127.0.0.1" || host == "localhost" { return true }
        #endif
        return false
    }

    private static func asciiDigits(_ value: String) -> Bool {
        value.utf8.allSatisfy { (48...57).contains($0) }
    }

    static func validTime(_ time: String) -> Bool {
        guard time.utf8.count == 12, asciiDigits(time) else { return false }
        let year = time.prefix(4)
        let month = time.dropFirst(4).prefix(2)
        let day = time.dropFirst(6).prefix(2)
        let hour = time.dropFirst(8).prefix(2)
        let minute = time.suffix(2)
        return TideTable.validDay("\(year)-\(month)-\(day)") && hour < "24" && minute < "60"
    }

    private struct Collection: Decodable {
        let type: String
        let features: [Feature]
    }

    private struct Feature: Decodable {
        let type: String
        let geometry: Geometry
        let properties: Properties
    }

    private struct Geometry: Decodable {
        let type: String
        let coordinates: [Double]
    }

    private struct Properties: Decodable {
        let currentDirection: Double
        let currentSpeedMs: Double
        let currentSpeedKt: Double

        private enum CodingKeys: String, CodingKey {
            case currentDirection, currentSpeedMs, currentSpeedMS, currentSpeedKt
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            currentDirection = try container.decode(Double.self, forKey: .currentDirection)
            currentSpeedMs = try container.decodeIfPresent(Double.self, forKey: .currentSpeedMs)
                ?? container.decode(Double.self, forKey: .currentSpeedMS)
            currentSpeedKt = try container.decode(Double.self, forKey: .currentSpeedKt)
        }
    }
}

