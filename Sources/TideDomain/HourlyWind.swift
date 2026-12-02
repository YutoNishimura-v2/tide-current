import Foundation

public struct HourlyWind: Codable, Equatable, Sendable {
    public let time: String
    public let speedMs: Double
    public let directionDegrees: Double

    public init(time: String, speedMs: Double, directionDegrees: Double) {
        self.time = time
        self.speedMs = speedMs
        self.directionDegrees = directionDegrees
    }

    public static func directionLabel(degrees: Double) -> String {
        let directions = [
            "北", "北北東", "北東", "東北東", "東", "東南東", "南東", "南南東",
            "南", "南南西", "南西", "西南西", "西", "西北西", "北西", "北北西",
        ]
        let normalized = (degrees.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
        let index = Int((normalized / 22.5).rounded()) % directions.count
        return directions[index]
    }
}

public struct HourlyWindBatch: Equatable, Sendable {
    public static let failureMessage = "風の予報を取得できませんでした"
    public static let appleWeatherMark = " Weather"
    public static let appleWeatherLegalURL = URL(string: "https://weatherkit.apple.com/legal-attribution.html")!

    public let rows: [HourlyWind]
    public let isSample: Bool
    public let legalURL: URL
    public let sourceName: String
    public let fetchedAt: Date?
    public let isReplay: Bool
    public var liveTargetHours: String? {
        guard !isReplay, let first = rows.first, let last = rows.last else { return nil }
        let start = first.time.dropFirst(8).prefix(2)
        let end = last.time.dropFirst(8).prefix(2)
        return start == end ? "\(start):00" : "\(start):00〜\(end):00"
    }
    public var sourceURL: URL {
        sourceName == Self.appleWeatherMark ? legalURL : URL(string: "https://open-meteo.com/")!
    }

    public init(rows: [HourlyWind], isSample: Bool, legalURL: URL = HourlyWindBatch.appleWeatherLegalURL,
                sourceName: String = HourlyWindBatch.appleWeatherMark, fetchedAt: Date? = nil,
                isReplay: Bool = false) {
        self.rows = rows
        self.isSample = isSample
        self.legalURL = legalURL
        self.sourceName = sourceName
        self.fetchedAt = fetchedAt
        self.isReplay = isReplay
    }

    public func wind(for day: String, hour: Int) -> HourlyWind? {
        let target = day.replacingOccurrences(of: "-", with: "") + String(format: "%02d00", hour)
        return rows.first { $0.time == target }
    }

    public static func replayOpenMeteo(_ data: Data, day: String) throws -> HourlyWindBatch? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let recording = try decoder.decode(Recording.self, from: data)
        let hourly = recording.response.hourly
        guard recording.response.timezone == "Asia/Tokyo",
              recording.response.hourly_units["wind_speed_10m"] == "m/s",
              recording.response.hourly_units["wind_direction_10m"] == "°",
              hourly.time.count == hourly.wind_speed_10m.count,
              hourly.time.count == hourly.wind_direction_10m.count else { return nil }
        let rows = hourly.time.indices.compactMap { index -> HourlyWind? in
            let time = hourly.time[index]
            guard time.hasPrefix(day + "T"), time.count == 16, time.hasSuffix(":00"),
                  let speed = hourly.wind_speed_10m[index], speed.isFinite, speed >= 0,
                  let direction = hourly.wind_direction_10m[index], direction.isFinite else { return nil }
            return HourlyWind(time: time.filter(\.isNumber), speedMs: speed, directionDegrees: direction)
        }
        guard !rows.isEmpty else { return nil }
        return HourlyWindBatch(rows: rows, isSample: false,
                               legalURL: URL(string: "https://open-meteo.com/en/licence")!,
                               sourceName: "Open-Meteo", fetchedAt: recording.fetchedAt, isReplay: true)
    }

    /// Maps timestamped wind samples onto the JST `yyyyMMddHHmm` hourly strip for `day` (`yyyy-MM-dd`).
    public static func strip(
        for day: String,
        samples: [(date: Date, speedMs: Double, directionDegrees: Double)],
        fetchedAt: Date? = nil
    ) -> [HourlyWind] {
        let targetPrefix = day.replacingOccurrences(of: "-", with: "")
        var byTime: [String: HourlyWind] = [:]
        for sample in samples {
            if let fetchedAt {
                guard let start = PaidPredictions.calendar.dateInterval(of: .hour, for: sample.date)?.start,
                      start > fetchedAt else { continue }
            }
            let slot = PaidPredictions.currentHourSlot(at: sample.date)
            guard slot.hasPrefix(targetPrefix), byTime[slot] == nil,
                  sample.speedMs.isFinite, sample.speedMs >= 0, sample.directionDegrees.isFinite else { continue }
            byTime[slot] = HourlyWind(
                time: slot,
                speedMs: sample.speedMs,
                directionDegrees: sample.directionDegrees
            )
        }
        return byTime.values.sorted { $0.time < $1.time }
    }

    private struct Recording: Decodable {
        struct Response: Decodable {
            struct Hourly: Decodable {
                let time: [String]
                let wind_speed_10m: [Double?]
                let wind_direction_10m: [Double?]
            }

            let timezone: String
            let hourly_units: [String: String]
            let hourly: Hourly
        }

        let fetchedAt: Date
        let response: Response
    }
}
