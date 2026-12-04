import Foundation

public struct TideTable: Sendable {
    public struct Attribution: Sendable {
        public let text: String
        public let url: URL
    }

    public struct Height: Decodable, Sendable {
        public let minute: Int
        public let heightCm: Double
    }

    public struct Event: Decodable, Sendable {
        public enum Kind: String, Decodable, Sendable {
            case high, low
        }

        public let minute: Int
        public let heightCm: Double
        public let kind: Kind
    }

    public let spotName: String
    public let day: String
    public let hourly: [Height]
    public let events: [Event]
    public private(set) var attribution: Attribution? = nil
    public var isEmpty: Bool { events.isEmpty && hourly.isEmpty }

    public enum ValidationError: Error {
        case invalidTable
    }

    public static func parse(_ data: Data) throws -> TideTable {
        let input = try JSONDecoder().decode(Input.self, from: data)
        return try validated(input)
    }

    static func validated(_ input: Input, attribution: Attribution? = nil) throws -> TideTable {
        guard input.spotName.unicodeScalars.contains(where: { !$0.properties.isWhitespace }),
              validDay(input.day),
              input.hourly.allSatisfy({
                  (0..<1440).contains($0.minute) && $0.minute % 60 == 0 && $0.heightCm.isFinite
              }),
              input.events.allSatisfy({ (0..<1440).contains($0.minute) && $0.heightCm.isFinite }),
              Set(input.hourly.map(\.minute)).count == input.hourly.count,
              Set(input.events.map(\.minute)).count == input.events.count else {
            throw ValidationError.invalidTable
        }
        return TideTable(
            spotName: input.spotName,
            day: input.day,
            hourly: input.hourly.sorted { $0.minute < $1.minute },
            events: input.events.sorted { $0.minute < $1.minute },
            attribution: attribution
        )
    }

    static func prediction(stationName: String, day: String, heights: [Int]) -> TideTable {
        let hourly = stride(from: 0, to: heights.count, by: 60).map {
            Height(minute: $0, heightCm: Double(heights[$0]))
        }
        var events: [Event] = []
        var start = 0
        for end in heights.indices {
            let next = end + 1
            if next < heights.count, heights[end] == heights[next] { continue }
            if start > 0, next < heights.count {
                let height = heights[end]
                let before = heights[start - 1]
                let after = heights[next]
                let minute = start + (end - start) / 2
                if height > before, height > after {
                    events.append(Event(minute: minute, heightCm: Double(height), kind: .high))
                } else if height < before, height < after {
                    events.append(Event(minute: minute, heightCm: Double(height), kind: .low))
                }
            }
            start = next
        }
        return TideTable(spotName: stationName, day: day, hourly: hourly, events: events)
    }

    public func dailyHighLow(on day: String) -> [Event] {
        day == self.day ? events : []
    }

    public func hourlyReading(at hour: Int) -> Height? {
        guard (0..<24).contains(hour) else { return nil }
        return hourly.first { $0.minute == hour * 60 }
    }

    public func heightCm(at minute: Int) -> Double? {
        guard (0..<1440).contains(minute), !hourly.isEmpty else { return nil }
        if let exactHour = hourly.first(where: { $0.minute == minute }) {
            return exactHour.heightCm
        }
        let points = (hourly.map { ($0.minute, $0.heightCm) } + events.map { ($0.minute, $0.heightCm) })
            .sorted { $0.0 < $1.0 }
        if let exact = points.first(where: { $0.0 == minute }) {
            return exact.1
        }
        guard let afterIndex = points.firstIndex(where: { $0.0 > minute }) else {
            return points.last?.1
        }
        if afterIndex == 0 {
            return points.first?.1
        }
        let before = points[afterIndex - 1]
        let after = points[afterIndex]
        let span = after.0 - before.0
        guard span > 0 else { return before.1 }
        let ratio = Double(minute - before.0) / Double(span)
        return before.1 + (after.1 - before.1) * ratio
    }

    public func nextTurn(on day: String, after minute: Int) -> Event? {
        guard (0..<1440).contains(minute) else { return nil }
        return dailyHighLow(on: day).first { $0.minute > minute }
    }

    public func nextTideCountdown(followingDay: TideTable?, nowMinute: Int) -> String? {
        guard (0..<1440).contains(nowMinute) else { return nil }
        let event: Event
        let remaining: Int
        if let today = nextTurn(on: day, after: nowMinute) {
            event = today
            remaining = event.minute - nowMinute
        } else {
            let dayFormatter = DateFormatter()
            dayFormatter.locale = Locale(identifier: "en_US_POSIX")
            dayFormatter.calendar = PaidPredictions.calendar
            dayFormatter.timeZone = PaidPredictions.calendar.timeZone
            dayFormatter.dateFormat = "yyyy-MM-dd"
            guard let followingDay, let date = dayFormatter.date(from: day),
                  followingDay.day == PaidPredictions.day(date.addingTimeInterval(86_400)),
                  let tomorrow = followingDay.events.first else { return nil }
            event = tomorrow
            remaining = 1440 + event.minute - nowMinute
        }
        let hours = remaining / 60
        let minutes = remaining % 60
        let duration = hours > 0 ? "\(hours)時間\(minutes)分" : "\(minutes)分"
        let clock = String(format: "%02d:%02d", event.minute / 60, event.minute % 60)
        let time = remaining + nowMinute >= 1440 ? "明日 \(clock)" : clock
        return "次の\(event.kind == .high ? "満潮" : "干潮") \(time)（あと\(duration)）"
    }

    struct Input: Decodable {
        let spotName: String
        let day: String
        let hourly: [Height]
        let events: [Event]
    }

    static func validDay(_ day: String) -> Bool {
        let bytes = Array(day.utf8)
        guard bytes.count == 10, bytes[4] == 45, bytes[7] == 45,
              bytes.enumerated().allSatisfy({ index, byte in
                  index == 4 || index == 7 || (48...57).contains(byte)
              }),
              let year = Int(String(decoding: bytes[0..<4], as: UTF8.self)), year > 0,
              let month = Int(String(decoding: bytes[5..<7], as: UTF8.self)),
              (1...12).contains(month),
              let dayOfMonth = Int(String(decoding: bytes[8..<10], as: UTF8.self)) else {
            return false
        }
        let leapYear = year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)
        let monthLengths = [31, leapYear ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
        return (1...monthLengths[month - 1]).contains(dayOfMonth)
    }
}
