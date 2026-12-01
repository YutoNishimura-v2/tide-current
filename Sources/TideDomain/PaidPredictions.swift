import Foundation

public enum PaidPredictions {
    public static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 9 * 3600)!
        return calendar
    }()

    public static func day(_ date: Date) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    public static func currentHourSlot(at date: Date) -> String {
        let parts = calendar.dateComponents([.year, .month, .day, .hour], from: date)
        return String(format: "%04d%02d%02d%02d00",
                      parts.year ?? 0, parts.month ?? 0, parts.day ?? 0, parts.hour ?? 0)
    }

    public static func currentHeadlineReading(in rows: [MSILCurrent.Reading], at date: Date) -> MSILCurrent.Reading? {
        let sorted = rows.sorted { $0.time < $1.time }
        let slot = currentHourSlot(at: date)
        return sorted.first { $0.time >= slot } ?? sorted.last
    }

    public enum CurrentEventKind: String, Codable, Sendable, Equatable {
        case turn
        case slack

        public var label: String {
            switch self {
            case .turn: "転流"
            case .slack: "潮止まり"
            }
        }
    }

    public struct CurrentCountdown: Equatable, Sendable {
        public let event: CurrentEvent
        public let kind: CurrentEventKind
        public let remainingMinutes: Int

        public init(event: CurrentEvent, kind: CurrentEventKind, remainingMinutes: Int) {
            self.event = event
            self.kind = kind
            self.remainingMinutes = remainingMinutes
        }

        public var text: String {
            PaidPredictions.countdownText(kind: kind, remainingMinutes: remainingMinutes)
        }
    }

    public struct CurrentEvent: Codable, Sendable, Equatable {
        public let date: Date
        public let spotID: String
        public let spotName: String
        public let turn: Bool
        public let slack: Bool

        public init(date: Date, spotID: String, spotName: String, turn: Bool, slack: Bool) {
            self.date = date
            self.spotID = spotID
            self.spotName = spotName
            self.turn = turn
            self.slack = slack
        }

        public var id: String { "\(PaidPredictions.notificationPrefix)\(spotID).\(Int(date.timeIntervalSince1970))" }
        public var title: String { turn && slack ? "転流・潮止まり" : (turn ? "転流" : "潮止まり") }
        public var primaryKind: CurrentEventKind { turn ? .turn : .slack }
        public var notificationDate: Date { date.addingTimeInterval(-30 * 60) }
    }

    public static let notificationPrefix = "current-alert."
    public static let pendingLimit = 64

    public static func events(for spot: MSILTide.Spot, predictions: [MSILCurrent.Prediction]) -> [CurrentEvent] {
        events(for: spot.location, spotID: spot.id, spotName: spot.name, predictions: predictions)
    }

    public static func events(
        for location: MSILCurrent.Location,
        spotID: String = "",
        spotName: String = "",
        predictions: [MSILCurrent.Prediction]
    ) -> [CurrentEvent] {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "yyyyMMddHHmm"

        // A gap breaks the series. Its edges lack the neighbours needed to confirm slack.
        var runs: [[MSILCurrent.Prediction]] = []
        var previous: Date?
        for prediction in predictions.sorted(by: { $0.time < $1.time }) {
            guard let date = formatter.date(from: prediction.time) else { continue }
            if previous == date { continue }
            if previous.map({ date.timeIntervalSince($0) == 3600 }) == true {
                runs[runs.count - 1].append(prediction)
            } else {
                runs.append([prediction])
            }
            previous = date
        }

        return runs.flatMap { run -> [CurrentEvent] in
            guard run.count > 1,
                  let rows = try? MSILCurrent.timeStrip(for: location, predictions: run) else { return [] }
            return rows.enumerated().compactMap { index, row in
                let hasFollowingSpeed = rows[index...].contains { $0.point.speedKt != row.point.speedKt }
                let slack = row.isTurn || (row.isSlack && index > 0 && hasFollowingSpeed)
                guard row.isTurn || slack, let date = formatter.date(from: row.time) else { return nil }
                return CurrentEvent(date: date, spotID: spotID, spotName: spotName, turn: row.isTurn, slack: slack)
            }
        }
    }

    public static func countdownText(kind: CurrentEventKind, remainingMinutes: Int) -> String {
        let clamped = max(0, remainingMinutes)
        let hours = clamped / 60
        let minutes = clamped % 60
        let duration: String
        if hours > 0 && minutes > 0 {
            duration = "\(hours)時間\(minutes)分"
        } else if hours > 0 {
            duration = "\(hours)時間"
        } else {
            duration = "\(minutes)分"
        }
        return "次の\(kind.label)まで \(duration)"
    }

    public static func nextCurrentCountdown(
        for spot: MSILTide.Spot,
        predictions: [MSILCurrent.Prediction],
        at now: Date,
        before limit: Date? = nil
    ) -> CurrentCountdown? {
        nextCurrentCountdown(from: events(for: spot, predictions: predictions), at: now, before: limit)
    }

    public static func nextCurrentCountdown(
        for location: MSILCurrent.Location,
        spotID: String = "",
        spotName: String = "",
        predictions: [MSILCurrent.Prediction],
        at now: Date,
        before limit: Date? = nil
    ) -> CurrentCountdown? {
        nextCurrentCountdown(from: events(for: location, spotID: spotID, spotName: spotName, predictions: predictions),
                             at: now, before: limit)
    }

    public static func nextCurrentCountdown(
        from events: [CurrentEvent],
        at now: Date,
        before limit: Date? = nil
    ) -> CurrentCountdown? {
        let sorted = events.sorted { $0.date < $1.date }
        guard let next = sorted.first(where: { event in
            (event.turn || event.slack) && event.date > now && (limit.map { event.date < $0 } ?? true)
        }) else {
            return nil
        }
        let remainingMinutes = max(1, Int(ceil(next.date.timeIntervalSince(now) / 60)))
        return CurrentCountdown(event: next, kind: next.primaryKind, remainingMinutes: remainingMinutes)
    }

    public static func notificationPlan(
        _ events: [CurrentEvent], now: Date, expires: Date, otherPending: Int
    ) -> [CurrentEvent] {
        var seen: Set<String> = []
        return Array(events
            .filter { $0.notificationDate > now && $0.date < expires }
            .sorted { $0.date == $1.date ? $0.id < $1.id : $0.date < $1.date }
            .lazy.filter { seen.insert($0.id).inserted }
            .prefix(max(0, pendingLimit - max(0, otherPending))))
    }

    public struct WidgetData: Codable, Sendable {
        public struct Tide: Codable, Sendable {
            public let date: Date
            public let high: Bool
            // Earlier widget snapshots did not record the source.
            public let isJMA: Bool?
        }

        public static let group = "group.io.github.yutonishimura-v2.tidecurrent"
        public static let kind = "TideCurrentToday"

        public let spotName: String
        public let currentSupported: Bool?
        public let expires: Date
        public let tides: [Tide]
        public let tideDays: [String]
        public let turns: [Date]
        public let currentEvents: [CurrentEvent]?
        public let todayWind: String?

        public init(spotName: String, expires: Date, tables: [TideTable], events: [CurrentEvent],
                    currentSupported: Bool? = nil, todayWind: String? = nil) {
            self.spotName = spotName
            self.currentSupported = currentSupported
            self.expires = expires
            self.tideDays = tables.map(\.day)
            self.tides = tables.flatMap { table -> [Tide] in
                let formatter = DateFormatter()
                formatter.locale = Locale(identifier: "en_US_POSIX")
                formatter.calendar = PaidPredictions.calendar
                formatter.timeZone = PaidPredictions.calendar.timeZone
                formatter.dateFormat = "yyyy-MM-dd"
                guard let start = formatter.date(from: table.day) else { return [] }
                return table.dailyHighLow(on: table.day).map {
                    Tide(date: start.addingTimeInterval(Double($0.minute) * 60), high: $0.kind == .high,
                         isJMA: table.attribution != nil)
                }
            }
            self.turns = events.filter(\.turn).map(\.date).sorted()
            self.currentEvents = events.filter { $0.turn || $0.slack }.sorted { $0.date < $1.date }
            self.todayWind = todayWind
        }

        public static var file: URL? {
            FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?
                .appendingPathComponent("widget-predictions.json")
        }

        public func today(at date: Date) -> [Tide]? {
            let day = PaidPredictions.day(date)
            guard tideDays.contains(day) else { return nil }
            return tides.filter { PaidPredictions.day($0.date) == day }
        }

        public func nextTurn(at date: Date) -> Date? { turns.first { $0 > date && $0 < expires } }

        public func nextCountdown(at date: Date) -> CurrentCountdown? {
            let source = currentEvents ?? turns.map {
                CurrentEvent(date: $0, spotID: "", spotName: spotName, turn: true, slack: true)
            }
            return PaidPredictions.nextCurrentCountdown(from: source, at: date, before: expires)
        }

        public func timeline(from now: Date, minuteUpdates: Int = 60) -> [Date] {
            guard expires > now else { return [now] }
            let midnight = PaidPredictions.calendar.startOfDay(for: now).addingTimeInterval(86_400)
            let eventDates = currentEvents?.map(\.date) ?? turns
            let nextMinute = Date(timeIntervalSince1970: (floor(now.timeIntervalSince1970 / 60) + 1) * 60)
            let minuteTicks = (0..<max(0, minuteUpdates)).map { offset in
                nextMinute.addingTimeInterval(Double(offset) * 60)
            }
            return Set([now, midnight, midnight.addingTimeInterval(86_400), expires] + eventDates + minuteTicks)
                .filter { $0 >= now && $0 <= expires }
                .sorted()
        }
    }
}
