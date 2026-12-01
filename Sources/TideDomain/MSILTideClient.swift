import Foundation

public struct MSILTideClient: Sendable {
    private let bundle: Bundle
    private let session: URLSession
    private var relayBaseURL: String { bundle.object(forInfoDictionaryKey: "MSILRelayBaseURL") as? String ?? "" }

    public init(bundle: Bundle = .main, session: URLSession = .shared) {
        self.bundle = bundle
        self.session = session
    }

    public func predictions(for spot: MSILTide.Spot, day: String, includeFollowingDay: Bool = true,
                            allowCached: Bool = true) async throws -> [TideTable] {
        try await forecast(for: spot, day: day, includeFollowingDay: includeFollowingDay,
                           allowCached: allowCached).tables
    }

    public func forecast(for spot: MSILTide.Spot, day: String, includeFollowingDay: Bool = true,
                         allowCached: Bool) async throws -> (tables: [TideTable], savedAt: Date?) {
        try await predictions(location: spot.location, day: day, includeFollowingDay: includeFollowingDay,
                              timeout: 8, allowCached: allowCached)
    }

    public func predictions(near location: MSILCurrent.Location, day: String, includeFollowingDay: Bool,
                            timeout: TimeInterval = 8) async throws -> [TideTable] {
        try await predictions(location: location, day: day, includeFollowingDay: includeFollowingDay,
                              timeout: timeout, allowCached: true).tables
    }

    private func predictions(location: MSILCurrent.Location, day: String,
                             includeFollowingDay: Bool, timeout: TimeInterval,
                             allowCached: Bool) async throws -> (tables: [TideTable], savedAt: Date?) {
        guard TideTable.validDay(day) else { throw MSILTide.Invalid.prediction }
        try Task.checkCancellation()
        let days = Self.days(from: day, includeFollowingDay: includeFollowingDay)
        do {
            let station = try await station(for: location, timeout: timeout)
            let first = try await fetchTide(station: station, day: day, timeout: timeout)
            try Task.checkCancellation()
            let tables = [first.table]
            let savedAt = first.savedAt
            guard let next = days.last, next != day else { return (tables, savedAt) }
            do {
                let following = try await fetchTide(station: station, day: next, timeout: timeout)
                try Task.checkCancellation()
                return (tables + [following.table], savedAt)
            } catch {
                try Task.checkCancellation()
                return (tables + Self.saved(location: location, days: [next]).map(\.table), savedAt)
            }
        } catch {
            try Task.checkCancellation()
            let cached = allowCached ? Self.saved(location: location, days: days) : []
            guard let first = cached.first, first.table.day == day else { throw error }
            return (cached.map(\.table), first.savedAt)
        }
    }

    private func station(for location: MSILCurrent.Location, timeout: TimeInterval) async throws -> MSILTide.Station {
        let stations: [MSILTide.Station]
        if let cached = Cache.read("stations.json"), let parsed = try? MSILTide.stations(from: cached) {
            stations = parsed
        } else {
            let request = try MSILCurrent.relayRequest(baseURL: relayBaseURL, path: "/tide/station", query: [],
                                                       timeout: timeout)
            let data = try await MSILTransport.responseData(for: request, session: session)
            stations = try MSILTide.stations(from: data)
            Cache.save(data, name: "stations.json")
        }
        guard let station = MSILTide.nearestStation(to: location, in: stations) else {
            throw MSILTide.Invalid.station
        }
        return station
    }

    private func fetchTide(station: MSILTide.Station, day: String,
                           timeout: TimeInterval) async throws -> (table: TideTable, savedAt: Date?) {
        let date = day.replacingOccurrences(of: "-", with: "")
        let request = try MSILCurrent.relayRequest(baseURL: relayBaseURL, path: "/tide", query: [
            URLQueryItem(name: "stationCode", value: station.code),
            URLQueryItem(name: "date", value: date),
        ], timeout: timeout)
        let data = try await MSILTransport.responseData(for: request, session: session)
        let table = try MSILTide.prediction(from: data, station: station, day: day)
        guard !table.isEmpty else { throw MSILTide.Invalid.prediction }
        let savedAt = Cache.save(data, name: "tide-\(station.code)-\(day).json")
        return (table, savedAt)
    }

    public func cachedPredictions(for spot: MSILTide.Spot, day: String) -> [TideTable] {
        cachedForecast(for: spot, day: day).tables
    }

    public func cachedForecast(for spot: MSILTide.Spot, day: String, includeFollowingDay: Bool = true)
        -> (tables: [TideTable], savedAt: Date?) {
        guard TideTable.validDay(day) else { return ([], nil) }
        let days = Self.days(from: day, includeFollowingDay: includeFollowingDay)
        let saved = Self.saved(location: spot.location, days: days)
        return (saved.map(\.table), saved.first { $0.table.day == day }?.savedAt)
    }

    private static func saved(location: MSILCurrent.Location,
                              days: [String]) -> [(table: TideTable, savedAt: Date?)] {
        guard let station = Cache.read("stations.json")
            .flatMap({ try? MSILTide.stations(from: $0) })
            .flatMap({ MSILTide.nearestStation(to: location, in: $0) }) else {
            return []
        }
        return days.compactMap { day in
            let file = "tide-\(station.code)-\(day).json"
            guard let data = Cache.read(file),
                  let table = try? MSILTide.prediction(from: data, station: station, day: day),
                  !table.isEmpty else { return nil }
            return (table, Cache.savedAt(file))
        }
    }

    private static func days(from day: String, includeFollowingDay: Bool) -> [String] {
        guard includeFollowingDay, let next = Self.day(after: day), TideTable.validDay(next) else { return [day] }
        return [day, next]
    }

    private static func day(after day: String) -> String? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(secondsFromGMT: 9 * 3600)
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.date(from: day).map { formatter.string(from: $0.addingTimeInterval(86_400)) }
    }

    private enum Cache {
        private static func file(_ name: String) -> URL {
            URL.cachesDirectory.appendingPathComponent("TokyoBayTides", isDirectory: true)
                .appendingPathComponent(name)
        }

        @discardableResult
        static func save(_ data: Data, name: String) -> Date? {
            MSILDiskCache.save(data, to: file(name), protecting: ["stations.json"])
        }

        static func savedAt(_ name: String) -> Date? {
            try? file(name).resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        }

        static func read(_ name: String) -> Data? {
            try? Data(contentsOf: file(name))
        }
    }
}
