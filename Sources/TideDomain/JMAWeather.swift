import Foundation

public struct JMAWeatherForecast: Equatable, Sendable {
    public struct DayForecast: Equatable, Sendable {
        public let date: Date
        public let weather: String
        public let wind: String
        public let wave: String?

        public init(date: Date, weather: String, wind: String, wave: String?) {
            self.date = date
            self.weather = weather
            self.wind = wind
            self.wave = wave
        }
    }

    public struct PrecipitationSlot: Equatable, Sendable {
        public let date: Date
        public let percent: String

        public init(date: Date, percent: String) {
            self.date = date
            self.percent = percent
        }
    }

    public enum ParseError: Error, Equatable {
        case invalidJSON
        case missingForecast
        case missingArea
        case malformedSeries
    }

    public let publishingOffice: String
    public let reportDatetime: Date
    public let areaName: String
    public let areaCode: String
    public let days: [DayForecast]
    public let pops: [PrecipitationSlot]

    public var todayWeather: String? { days.first?.weather }
    public var todayWind: String? { days.first?.wind }
    public var todayWave: String? {
        guard let wave = days.first?.wave, !wave.isEmpty else { return nil }
        return wave
    }

    public func isStale(at now: Date) -> Bool {
        now > reportDatetime.addingTimeInterval(24 * 3600)
    }

    public static func targetDateLabel(_ date: Date, comparedToTideDay tideDay: String) -> String {
        let targetDay = PaidPredictions.day(date)
        let format = Date.FormatStyle(locale: Locale(identifier: "ja_JP"),
                                      timeZone: PaidPredictions.calendar.timeZone)
            .month(.wide).day()
        let suffix = targetDay == tideDay ? "" : "（別の日の予報）"
        return date.formatted(format) + suffix
    }

    public static func parse(_ data: Data, areaCode: String) throws -> JMAWeatherForecast {
        let entries: [ForecastEntry]
        do {
            entries = try JSONDecoder().decode([ForecastEntry].self, from: data)
        } catch {
            throw ParseError.invalidJSON
        }
        guard let shortTerm = entries.first,
              let reportDate = parseISO8601(shortTerm.reportDatetime),
              let weatherSeries = shortTerm.timeSeries.first else {
            throw ParseError.missingForecast
        }
        guard let areaEntry = weatherSeries.areas.first(where: { $0.area.code == areaCode }) else {
            throw ParseError.missingArea
        }
        let dates = weatherSeries.timeDefines.compactMap(parseISO8601)
        guard !dates.isEmpty,
              dates.count == weatherSeries.timeDefines.count,
              let weathers = areaEntry.weathers,
              let winds = areaEntry.winds,
              weathers.count == dates.count,
              winds.count == dates.count else {
            throw ParseError.malformedSeries
        }
        if let waves = areaEntry.waves, waves.count != dates.count {
            throw ParseError.malformedSeries
        }
        let days = dates.indices.map { index in
            DayForecast(
                date: dates[index],
                weather: weathers[index],
                wind: winds[index],
                wave: areaEntry.waves?[index]
            )
        }

        var pops: [PrecipitationSlot] = []
        if shortTerm.timeSeries.count > 1 {
            let popSeries = shortTerm.timeSeries[1]
            let popDates = popSeries.timeDefines.compactMap(parseISO8601)
            if popDates.count != popSeries.timeDefines.count {
                throw ParseError.malformedSeries
            }
            if let popArea = popSeries.areas.first(where: { $0.area.code == areaCode }),
               let values = popArea.pops {
                guard values.count == popDates.count else { throw ParseError.malformedSeries }
                pops = popDates.indices.map { index in
                    PrecipitationSlot(date: popDates[index], percent: values[index])
                }
            }
        }

        return JMAWeatherForecast(
            publishingOffice: shortTerm.publishingOffice,
            reportDatetime: reportDate,
            areaName: areaEntry.area.name,
            areaCode: areaEntry.area.code,
            days: days,
            pops: pops
        )
    }

    static func parseISO8601(_ value: String) -> Date? {
        let withFractional = ISO8601DateFormatter()
        withFractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = withFractional.date(from: value) { return date }
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        return plain.date(from: value)
    }

    private struct ForecastEntry: Decodable {
        struct TimeSeries: Decodable {
            struct AreaEntry: Decodable {
                struct AreaInfo: Decodable {
                    let name: String
                    let code: String
                }
                let area: AreaInfo
                let weathers: [String]?
                let winds: [String]?
                let waves: [String]?
                let pops: [String]?
            }
            let timeDefines: [String]
            let areas: [AreaEntry]
        }
        let publishingOffice: String
        let reportDatetime: String
        let timeSeries: [TimeSeries]
    }
}

public struct JMAWarning: Equatable, Sendable {
    public struct ActiveWarning: Equatable, Sendable {
        public let code: String
        public let name: String
        public let status: String

        public init(code: String, name: String, status: String) {
            self.code = code
            self.name = name
            self.status = status
        }
    }

    public let reportDatetime: Date
    public let activeWarnings: [ActiveWarning]

    public func isStale(at now: Date) -> Bool {
        now > reportDatetime.addingTimeInterval(24 * 3600)
    }

    public static func parse(_ data: Data, areaCode: String) throws -> JMAWarning {
        let response = try JSONDecoder().decode(WarningResponse.self, from: data)
        guard let reportDate = JMAWeatherForecast.parseISO8601(response.reportDatetime) else {
            throw JMAWeatherForecast.ParseError.invalidJSON
        }
        let area = response.areaTypes
            .flatMap(\.areas)
            .first { $0.code == areaCode }
        let active: [ActiveWarning] = (area?.warnings ?? []).compactMap { item in
            guard item.status != "発表警報・注意報はなし",
                  item.status != "解除",
                  let code = item.code else {
                return nil
            }
            return ActiveWarning(code: code, name: warningName(for: code), status: item.status)
        }
        return JMAWarning(reportDatetime: reportDate, activeWarnings: active)
    }

    public static func warningName(for code: String) -> String {
        switch code {
        case "02": "暴風雪警報"
        case "03": "大雨警報"
        case "04": "洪水警報"
        case "05": "暴風警報"
        case "06": "大雪警報"
        case "07": "波浪警報"
        case "08": "高潮警報"
        case "10": "大雨注意報"
        case "12": "大雪注意報"
        case "13": "風雪注意報"
        case "14": "雷注意報"
        case "15": "強風注意報"
        case "16": "波浪注意報"
        case "17": "融雪注意報"
        case "18": "洪水注意報"
        case "19": "高潮注意報"
        case "20": "濃霧注意報"
        case "21": "乾燥注意報"
        case "22": "なだれ注意報"
        case "23": "低温注意報"
        case "24": "霜注意報"
        case "25": "着氷注意報"
        case "26": "着雪注意報"
        case "32": "暴風雪特別警報"
        case "33": "大雨特別警報"
        case "35": "暴風特別警報"
        case "36": "大雪特別警報"
        case "37": "波浪特別警報"
        case "38": "高潮特別警報"
        default: "警報・注意報(\(code))"
        }
    }

    private struct WarningResponse: Decodable {
        struct AreaType: Decodable {
            struct Area: Decodable {
                struct WarningItem: Decodable {
                    let code: String?
                    let status: String
                }
                let code: String
                let warnings: [WarningItem]
            }
            let areas: [Area]
        }
        let reportDatetime: String
        let areaTypes: [AreaType]
    }
}

public final class JMAWeatherClient: @unchecked Sendable {
    public static let forecastPageURL = URL(string: "https://www.jma.go.jp/bosai/forecast/")!
    public static let attributionLine = "出典：気象庁ホームページ（https://www.jma.go.jp/bosai/forecast/）"
    public static let termsName = "公共データ利用規約（第1.0版）"
    public static let failureMessage = "気象庁の予報を取得できませんでした"
    public static let cacheTTL: TimeInterval = 3600

    public struct Snapshot: Equatable, Sendable {
        public let forecast: JMAWeatherForecast
        public let warnings: [JMAWarning.ActiveWarning]
        public let savedAt: Date

        public init(forecast: JMAWeatherForecast, warnings: [JMAWarning.ActiveWarning], savedAt: Date) {
            self.forecast = forecast
            self.warnings = warnings
            self.savedAt = savedAt
        }
    }

    private let session: URLSession
    private let cacheDirectory: URL?

    public init(session: URLSession = .shared, cacheDirectory: URL? = nil) {
        self.session = session
        self.cacheDirectory = cacheDirectory ?? FileManager.default
            .urls(for: .cachesDirectory, in: .userDomainMask)
            .first?
            .appendingPathComponent("jma-weather", isDirectory: true)
    }

    public static func forecastURL(officeCode: String) -> URL {
        URL(string: "https://www.jma.go.jp/bosai/forecast/data/forecast/\(officeCode).json")!
    }

    public static func warningURL(officeCode: String) -> URL {
        URL(string: "https://www.jma.go.jp/bosai/warning/data/warning/\(officeCode).json")!
    }

    public func cachedSnapshot(for area: JMAWeatherArea, now: Date = .now) -> Snapshot? {
        guard let forecastEnvelope = readCache(kind: "forecast", officeCode: area.officeCode),
              let forecast = try? JMAWeatherForecast.parse(forecastEnvelope.payload, areaCode: area.areaCode),
              !forecast.isStale(at: now) else {
            return nil
        }
        let warnings: [JMAWarning.ActiveWarning] = {
            guard let warningEnvelope = readCache(kind: "warning", officeCode: area.officeCode),
                  let parsed = try? JMAWarning.parse(warningEnvelope.payload, areaCode: area.areaCode),
                  !parsed.isStale(at: now) else {
                return []
            }
            return parsed.activeWarnings
        }()
        return Snapshot(forecast: forecast, warnings: warnings, savedAt: forecastEnvelope.savedAt)
    }

    public func fetch(for area: JMAWeatherArea, now: Date = .now) async throws -> Snapshot {
        if let cached = cachedSnapshot(for: area, now: now),
           cached.savedAt.addingTimeInterval(Self.cacheTTL) > now {
            return cached
        }

        do {
            async let forecastData = download(Self.forecastURL(officeCode: area.officeCode))
            async let warningData = try? download(Self.warningURL(officeCode: area.officeCode))

            let rawForecast = try await forecastData
            let forecast = try JMAWeatherForecast.parse(rawForecast, areaCode: area.areaCode)
            guard !forecast.isStale(at: now) else {
                throw JMAWeatherForecast.ParseError.missingForecast
            }
            writeCache(rawForecast, kind: "forecast", officeCode: area.officeCode, savedAt: now)

            var activeWarnings: [JMAWarning.ActiveWarning] = []
            if let rawWarning = await warningData,
               let parsedWarning = try? JMAWarning.parse(rawWarning, areaCode: area.areaCode),
               !parsedWarning.isStale(at: now) {
                activeWarnings = parsedWarning.activeWarnings
                writeCache(rawWarning, kind: "warning", officeCode: area.officeCode, savedAt: now)
            }

            return Snapshot(forecast: forecast, warnings: activeWarnings, savedAt: now)
        } catch {
            if let cached = cachedSnapshot(for: area, now: now) {
                return cached
            }
            throw error
        }
    }

    private func download(_ url: URL) async throws -> Data {
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return data
    }

    private struct CacheEnvelope: Codable {
        let savedAt: Date
        let payload: Data
    }

    private func cacheFile(kind: String, officeCode: String) -> URL? {
        cacheDirectory?.appendingPathComponent("\(kind)-\(officeCode).json")
    }

    private func readCache(kind: String, officeCode: String) -> CacheEnvelope? {
        guard let url = cacheFile(kind: kind, officeCode: officeCode),
              let data = try? Data(contentsOf: url) else {
            return nil
        }
        return try? JSONDecoder().decode(CacheEnvelope.self, from: data)
    }

    private func writeCache(_ payload: Data, kind: String, officeCode: String, savedAt: Date) {
        guard let directory = cacheDirectory,
              let url = cacheFile(kind: kind, officeCode: officeCode) else {
            return
        }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        if let encoded = try? JSONEncoder().encode(CacheEnvelope(savedAt: savedAt, payload: payload)) {
            try? encoded.write(to: url, options: .atomic)
        }
    }
}
