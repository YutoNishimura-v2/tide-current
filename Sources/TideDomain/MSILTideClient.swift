import Foundation

public struct MSILTideClient: Sendable {
    private let bundle: Bundle
    private let session: URLSession
    private static let catalog: Catalog? = {
        guard let url = Bundle.main.url(forResource: "jma-tide-stations", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Catalog.self, from: data)
    }()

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
        try await predictions(port: Self.catalog?.spots[spot.id]?.code, location: spot.location,
                              day: day, includeFollowingDay: includeFollowingDay, timeout: 8,
                              allowCached: allowCached)
    }

    public func predictions(near location: MSILCurrent.Location, day: String, includeFollowingDay: Bool,
                            timeout: TimeInterval = 8) async throws -> [TideTable] {
        try await predictions(port: Self.catalog?.nearest(to: location), location: location,
                              day: day, includeFollowingDay: includeFollowingDay, timeout: timeout,
                              allowCached: true).tables
    }

    private func predictions(port: String?, location: MSILCurrent.Location, day: String,
                             includeFollowingDay: Bool, timeout: TimeInterval,
                             allowCached: Bool) async throws -> (tables: [TideTable], savedAt: Date?) {
        guard TideTable.validDay(day) else { throw MSILTide.Invalid.prediction }
        try Task.checkCancellation()
        let days = Self.days(from: day, includeFollowingDay: includeFollowingDay)
        do {
            guard let port else { throw MSILTide.Invalid.station }
            let year = Self.year(of: day)
            let data = try await fetch(port: port, year: year, timeout: timeout)
            let sameYear = days.filter { Self.year(of: $0) == year }
            let tables = try Self.tables(from: data, port: port, year: year, days: sameYear)
            guard tables.first?.day == day else { throw MSILTide.Invalid.prediction }
            try Task.checkCancellation()
            let savedAt = Cache.save(data, port: port, year: year)
            guard let next = days.last, Self.year(of: next) != year else { return (tables, savedAt) }
            let nextYear = Self.year(of: next)
            do {
                let data = try await fetch(port: port, year: nextYear, timeout: timeout)
                let following = try Self.tables(from: data, port: port, year: nextYear, days: [next])
                try Task.checkCancellation()
                if !following.isEmpty { _ = Cache.save(data, port: port, year: nextYear) }
                return (tables + following, savedAt)
            } catch {
                try Task.checkCancellation()
                return (tables + Self.saved(port: port, location: location, days: [next]).map(\.table), savedAt)
            }
        } catch {
            try Task.checkCancellation()
            let cached = allowCached ? Self.saved(port: port, location: location, days: days) : []
            guard let first = cached.first, first.table.day == day else { throw error }
            return (cached.map(\.table), first.savedAt)
        }
    }

    private func fetch(port: String, year: Int, timeout: TimeInterval) async throws -> Data {
        let base = bundle.object(forInfoDictionaryKey: "MSILRelayBaseURL") as? String ?? ""
        let request = try MSILCurrent.relayRequest(baseURL: base, path: "/tide", query: [
            URLQueryItem(name: "port", value: port), URLQueryItem(name: "year", value: String(year)),
        ], timeout: timeout)
        return try await MSILTransport.responseData(for: request, session: session)
    }

    private static func tables(from data: Data, port: String, year: Int, days: [String]) throws -> [TideTable] {
        let input = try JSONDecoder().decode(AnnualTable.self, from: data)
        let source = input.source.url
        guard input.port == port, input.year == year, !input.attribution.isEmpty,
              source.scheme == "https", source.host == "www.data.jma.go.jp" else {
            throw MSILTide.Invalid.prediction
        }
        let attribution = TideTable.Attribution(text: input.attribution, url: input.source.url)
        return try days.compactMap { day in
            guard let match = input.days.first(where: { $0.day == day }) else { return nil }
            return try TideTable.validated(match, attribution: attribution)
        }
    }

    public func cachedPredictions(for spot: MSILTide.Spot, day: String) -> [TideTable] {
        cachedForecast(for: spot, day: day).tables
    }

    public func cachedForecast(for spot: MSILTide.Spot, day: String, includeFollowingDay: Bool = true)
        -> (tables: [TideTable], savedAt: Date?) {
        guard TideTable.validDay(day) else { return ([], nil) }
        let days = Self.days(from: day, includeFollowingDay: includeFollowingDay)
        let saved = Self.saved(port: Self.catalog?.spots[spot.id]?.code, location: spot.location, days: days)
        return (saved.map(\.table), saved.first { $0.table.day == day }?.savedAt)
    }

    private static func saved(port: String?, location: MSILCurrent.Location,
                              days: [String]) -> [(table: TideTable, savedAt: Date?)] {
        let legacyStation = Cache.read("stations.json")
            .flatMap { try? MSILTide.stations(from: $0) }
            .flatMap { MSILTide.nearestStation(to: location, in: $0) }
        var tables: [String: (TideTable, Date?)] = [:]
        if let port {
            for (year, dates) in Dictionary(grouping: days, by: Self.year(of:)) {
                let file = Cache.annualFile(port: port, year: year)
                guard let data = try? Data(contentsOf: file),
                      let loaded = try? Self.tables(from: data, port: port, year: year, days: dates) else { continue }
                let savedAt = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
                for table in loaded where !table.isEmpty { tables[table.day] = (table, savedAt) }
            }
        }
        return days.compactMap { day in
            if let saved = tables[day] { return saved }
            guard let station = legacyStation else { return nil }
            let file = "tide-\(station.code)-\(day).json"
            guard let data = Cache.read(file),
                  let table = try? MSILTide.prediction(from: data, station: station, day: day),
                  !table.isEmpty else { return nil }
            return (table, Cache.savedAt(file))
        }
    }

    private static func year(of day: String) -> Int {
        // Only called for days validated by TideTable or generated from them.
        Int(day.prefix(4)) ?? 0
    }

    private static func days(from day: String, includeFollowingDay: Bool) -> [String] {
        guard includeFollowingDay, let next = Self.day(after: day), TideTable.validDay(next) else { return [day] }
        return [day, next]
    }

    private struct AnnualTable: Decodable {
        struct Source: Decodable { let url: URL }
        let port: String
        let year: Int
        let source: Source
        let attribution: String
        let days: [TideTable.Input]
    }

    private struct Catalog: Decodable {
        struct Station: Decodable {
            let latitude: Double
            let longitude: Double
            var location: MSILCurrent.Location { .init(latitude: latitude, longitude: longitude) }
        }
        struct Mapping: Decodable { let code: String }
        let stations: [String: Station]
        let spots: [String: Mapping]

        func nearest(to location: MSILCurrent.Location) -> String? {
            guard location.isValid else { return nil }
            return stations.min { left, right in
                let lhs = location.distanceIndex(to: left.value.location)
                let rhs = location.distanceIndex(to: right.value.location)
                return lhs == rhs ? left.key < right.key : lhs < rhs
            }?.key
        }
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
        static func annualFile(port: String, year: Int) -> URL {
            URL.cachesDirectory.appendingPathComponent("JMATides", isDirectory: true)
                .appendingPathComponent("\(port)-\(year).json")
        }

        static func save(_ data: Data, port: String, year: Int) -> Date? {
            MSILDiskCache.save(data, to: annualFile(port: port, year: year), protecting: [])
        }

        private static func file(_ name: String) -> URL {
            URL.cachesDirectory.appendingPathComponent("TokyoBayTides", isDirectory: true)
                .appendingPathComponent(name)
        }

        static func savedAt(_ name: String) -> Date? {
            try? file(name).resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        }

        static func read(_ name: String) -> Data? {
            try? Data(contentsOf: file(name))
        }
    }
}
