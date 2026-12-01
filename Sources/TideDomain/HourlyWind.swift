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
    public static let sampleLabel = "仮のデータ"
    public static let failureMessage = "風の予報を取得できませんでした"
    public static let appleWeatherMark = " Weather"
    public static let appleWeatherLegalURL = URL(string: "https://weatherkit.apple.com/legal-attribution.html")!

    public let rows: [HourlyWind]
    public let isSample: Bool
    public let legalURL: URL

    public init(rows: [HourlyWind], isSample: Bool, legalURL: URL = HourlyWindBatch.appleWeatherLegalURL) {
        self.rows = rows
        self.isSample = isSample
        self.legalURL = legalURL
    }

    public func wind(for day: String, hour: Int) -> HourlyWind? {
        let target = day.replacingOccurrences(of: "-", with: "") + String(format: "%02d00", hour)
        return rows.first { $0.time == target }
    }

    public static func parseSample(_ data: Data) throws -> [HourlyWind] {
        let file = try JSONDecoder().decode(SampleFile.self, from: data)
        return file.hourly
    }

    /// Maps timestamped wind samples onto the JST `yyyyMMddHHmm` hourly strip for `day` (`yyyy-MM-dd`).
    public static func strip(
        for day: String,
        samples: [(date: Date, speedMs: Double, directionDegrees: Double)]
    ) -> [HourlyWind] {
        let targetPrefix = day.replacingOccurrences(of: "-", with: "")
        var byTime: [String: HourlyWind] = [:]
        for sample in samples {
            let slot = PaidPredictions.currentHourSlot(at: sample.date)
            guard slot.hasPrefix(targetPrefix), byTime[slot] == nil else { continue }
            byTime[slot] = HourlyWind(
                time: slot,
                speedMs: sample.speedMs,
                directionDegrees: sample.directionDegrees
            )
        }
        return byTime.values.sorted { $0.time < $1.time }
    }

    private struct SampleFile: Decodable {
        let hourly: [HourlyWind]
    }
}
