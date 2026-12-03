import Foundation

public enum PersonalCatches {
    public struct Statistics {
        public private(set) var tide: [CatchConditions.Trend: Int] = [:]
        public private(set) var speed: [CurrentMapDay.SpeedStep: Int] = [:]

        public init() {}

        public mutating func add(count: Int, trend: String?, sampleTide: Bool, knots: Double?, sample: Bool) {
            guard count > 0 else { return }
            if !sampleTide, let trend, let stage = CatchConditions.Trend(rawValue: trend) {
                tide[stage, default: 0] += count
            }
            if !sample, let knots, knots.isFinite, knots >= 0 {
                speed[CurrentMapDay.SpeedStep(knots: knots), default: 0] += count
            }
        }

        public var topTides: [CatchConditions.Trend] {
            guard let most = tide.values.max() else { return [] }
            return CatchConditions.Trend.allCases.filter { tide[$0] == most }
        }
    }

    public enum TidePhase: String, CaseIterable, Sendable {
        case rising, falling, slack

        public var label: String {
            switch self {
            case .rising: return "上げ"
            case .falling: return "下げ"
            case .slack: return "潮止まり"
            }
        }
    }

    public enum TimeBand: Int, CaseIterable, Sendable {
        case h0to3, h3to6, h6to9, h9to12, h12to15, h15to18, h18to21, h21to24

        public init(hour: Int) {
            let clamped = ((hour % 24) + 24) % 24
            self = Self(rawValue: clamped / 3) ?? .h0to3
        }

        public var label: String {
            let start = rawValue * 3
            return "\(start)〜\(start + 3)時"
        }
    }

    public struct CatchPatternInput: Sendable {
        public let date: Date
        public let location: MSILCurrent.Location
        public let tideTrend: String?
        public let nextTurnMinute: Int?
        public let currentSpeed: Double?

        public init(date: Date, location: MSILCurrent.Location, tideTrend: String?,
                    nextTurnMinute: Int?, currentSpeed: Double?) {
            self.date = date
            self.location = location
            self.tideTrend = tideTrend
            self.nextTurnMinute = nextTurnMinute
            self.currentSpeed = currentSpeed
        }

        public var tideLabel: String {
            let pattern = Pattern(self)
            return [pattern.tideName ?? "潮回り不明", pattern.tidePhase?.label ?? "潮の向き不明"]
                .joined(separator: "・")
        }
    }

    public struct CatchPatternSummary: Equatable, Sendable {
        public let tidePhase: TidePhase?
        public let tideName: String?
        public let timeBand: TimeBand
        public let total: Int
        public let topCount: Int
        public let matchingIndices: [Int]

        public var headline: String {
            [tideName, tidePhase?.label, timeBand.label]
                .compactMap { $0 }
                .joined(separator: "・")
        }

        public var countText: String {
            "\(total)件中\(topCount)件"
        }
    }

    private struct Pattern: Hashable {
        let tidePhase: TidePhase?
        let tideName: String?
        let timeBand: TimeBand

        init(_ catchInput: CatchPatternInput) {
            let components = PaidPredictions.calendar.dateComponents([.hour, .minute], from: catchInput.date)
            let hour = components.hour ?? 0
            let minuteOfDay = hour * 60 + (components.minute ?? 0)
            timeBand = TimeBand(hour: hour)
            tideName = catchInput.location.isValid
                ? DaylightTide(date: catchInput.date, location: catchInput.location).tideName : nil

            if let speed = catchInput.currentSpeed, speed.isFinite, speed >= 0, speed < 0.3 {
                tidePhase = .slack
            } else if let turnMinute = catchInput.nextTurnMinute, abs(turnMinute - minuteOfDay) <= 30 {
                tidePhase = .slack
            } else {
                tidePhase = catchInput.tideTrend.flatMap { TidePhase(rawValue: $0) }
            }
        }
    }

    public static func summarize(_ catches: [CatchPatternInput]) -> CatchPatternSummary? {
        guard catches.count >= 2 else { return nil }
        let patterns = catches.map(Pattern.init)
        let groups = Dictionary(grouping: patterns.indices, by: { patterns[$0] })
        guard let winner = groups.max(by: { left, right in
            if left.value.count != right.value.count { return left.value.count < right.value.count }
            return left.value[0] > right.value[0]
        }) else { return nil }
        return CatchPatternSummary(
            tidePhase: winner.key.tidePhase,
            tideName: winner.key.tideName,
            timeBand: winner.key.timeBand,
            total: catches.count,
            topCount: winner.value.count,
            matchingIndices: winner.value
        )
    }

    public enum Field {
        case text(String)
        case number(String)

        fileprivate var encoded: String {
            switch self {
            case .number(let value): return value
            case .text(let value):
                let first = value.trimmingCharacters(in: .whitespacesAndNewlines).first
                let prefix = first.map { "=+-@".contains($0) } == true ||
                    value.hasPrefix("\t") || value.hasPrefix("\r") || value.hasPrefix("\n") ? "'" : ""
                return "\"" + prefix + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
            }
        }
    }

    public static let columns = [
        "日時（日本時間）", "釣り場", "緯度", "経度", "魚種", "サイズ（cm）", "匹数", "メモ",
        "潮汐推算地点", "潮汐", "次の満潮・干潮", "次の時刻（日本時間）",
        "潮流予測時刻（日本時間）", "流速（ノット）", "流向（度）", "潮流の種類", "潮汐の種類"
    ]

    public static func csv<Row>(rows: [Row], fields: (Row) -> [Field]) -> Data {
        var data = Data("\u{FEFF}".utf8)
        func append(_ fields: [Field]) {
            data.append(contentsOf: (fields.map(\.encoded).joined(separator: ",") + "\r\n").utf8)
        }
        append(columns.map(Field.text))
        for row in rows { append(fields(row)) }
        return data
    }
}
