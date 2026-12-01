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
    }

    public struct CatchPatternSummary: Equatable, Sendable {
        public let tidePhase: TidePhase?
        public let tideName: String?
        public let timeBand: TimeBand
        public let total: Int
        public let topCount: Int

        public var headline: String {
            [tideName, tidePhase?.label, timeBand.label]
                .compactMap { $0 }
                .joined(separator: "・")
        }

        public var countText: String {
            "\(total)件中\(topCount)件"
        }
    }

    public static func summarize(_ catches: [CatchPatternInput]) -> CatchPatternSummary? {
        guard catches.count >= 2 else { return nil }
        var phaseCounts: [TidePhase: Int] = [:]
        var tideNameCounts: [String: Int] = [:]
        var bandCounts: [TimeBand: Int] = [:]

        for item in catches {
            let components = PaidPredictions.calendar.dateComponents([.hour, .minute], from: item.date)
            let hour = components.hour ?? 0
            let minuteOfDay = hour * 60 + (components.minute ?? 0)
            bandCounts[TimeBand(hour: hour), default: 0] += 1

            if item.location.isValid {
                let name = DaylightTide(date: item.date, location: item.location).tideName
                tideNameCounts[name, default: 0] += 1
            }

            let phase: TidePhase?
            if let speed = item.currentSpeed, speed.isFinite, speed >= 0, speed < 0.3 {
                phase = .slack
            } else if let turnMinute = item.nextTurnMinute, abs(turnMinute - minuteOfDay) <= 30 {
                phase = .slack
            } else if item.tideTrend == CatchConditions.Trend.rising.rawValue {
                phase = .rising
            } else if item.tideTrend == CatchConditions.Trend.falling.rawValue {
                phase = .falling
            } else {
                phase = nil
            }
            if let phase {
                phaseCounts[phase, default: 0] += 1
            }
        }

        let maxPhaseCount = phaseCounts.values.max()
        let topPhase = maxPhaseCount.flatMap { max in
            TidePhase.allCases.first { phaseCounts[$0] == max }
        }
        let tideNameOrder = ["大潮", "中潮", "小潮", "長潮", "若潮"]
        let maxNameCount = tideNameCounts.values.max()
        let topTideName = maxNameCount.flatMap { max in
            tideNameOrder.first { tideNameCounts[$0] == max }
        }
        let maxBandCount = bandCounts.values.max() ?? 0
        let topBand = TimeBand.allCases.first { bandCounts[$0] == maxBandCount } ?? .h0to3
        let topCount = topPhase.flatMap { phaseCounts[$0] } ?? maxBandCount

        return CatchPatternSummary(
            tidePhase: topPhase,
            tideName: topTideName,
            timeBand: topBand,
            total: catches.count,
            topCount: topCount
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
