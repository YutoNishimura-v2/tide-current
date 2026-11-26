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
