import Foundation

/// Deterministic daily fishing window computed from hourly tide level change, current speed, and real wind.
public struct BestFishingWindow: Equatable, Sendable {
    public static let minimumTideChangeCm = 10.0
    public static let minimumCurrentKt = 0.2
    public static let maximumCurrentKt = 2.5
    public static let sweetCurrentRangeKt = 0.4...1.5
    public static let maximumWindMs = 6.0
    public static let calmWindMs = 4.0

    public let startHour: Int
    public let endHour: Int
    public let trend: CatchConditions.Trend
    public let maxTideChangeCm: Double
    public let minCurrentKt: Double?
    public let maxCurrentKt: Double?
    public let maxWindMs: Double?
    public let windExcludedAsSample: Bool
    public let isPro: Bool

    public var timeRangeText: String {
        String(format: "%02d:00〜%02d:00", startHour, endHour)
    }

    public func headline(isToday: Bool = true) -> String {
        "\(isToday ? "今日の狙い目" : "この日の狙い目") \(timeRangeText)"
    }

    public var shortReason: String {
        "\(trend.label)・潮位変化 最大\(Int(maxTideChangeCm.rounded()))cm/時"
    }

    public var reasonLines: [String] {
        var lines = [
            "潮位変化：\(trend.label)（最大 \(Int(maxTideChangeCm.rounded()))cm/時）"
        ]
        if let minCurrentKt, let maxCurrentKt {
            lines.append(
                String(format: "潮流：%.1f〜%.1fkt（適流 0.2〜2.5kt）", minCurrentKt, maxCurrentKt)
            )
        }
        if let maxWindMs {
            lines.append(
                String(format: "風：最大 %.1fm/s（基準 6.0m/s以下）", maxWindMs)
            )
        } else if !isPro {
            lines.append("風：Proプランで予報を加味")
        } else {
            lines.append("風：予報なしのため潮位・潮流で判定")
        }
        return lines
    }

    private struct HourSlot {
        let hour: Int
        let deltaCm: Double
        let trend: CatchConditions.Trend
        let speedKt: Double?
        let windMs: Double?
        let score: Double
    }

    public static func evaluate(
        day: String,
        tideTable: TideTable?,
        currentRows: [MSILCurrent.Reading],
        windBatch: HourlyWindBatch?,
        isPro: Bool
    ) -> BestFishingWindow? {
        guard let tideTable, tideTable.day == day, tideTable.hourly.count >= 2 else {
            return nil
        }

        let heightByHour = Dictionary(
            tideTable.hourly.map { ($0.minute / 60, $0.heightCm) },
            uniquingKeysWith: { first, _ in first }
        )
        let dayPrefix = day.replacingOccurrences(of: "-", with: "")
        let currentByHour: [Int: MSILCurrent.Reading] = Dictionary(
            currentRows.compactMap { reading in
                guard reading.time.hasPrefix(dayPrefix),
                      let hour = Int(reading.time.dropFirst(8).prefix(2)) else { return nil }
                return (hour, reading)
            },
            uniquingKeysWith: { first, _ in first }
        )
        let windExcludedAsSample = isPro && (windBatch?.isSample == true)
        let effectiveWind = (isPro && windBatch?.isSample == false) ? windBatch : nil

        var slots: [HourSlot] = []
        for hour in 0..<24 {
            guard let slot = makeSlot(
                hour: hour,
                day: day,
                heightByHour: heightByHour,
                currentByHour: currentByHour,
                effectiveWind: effectiveWind
            ) else { continue }
            slots.append(slot)
        }

        guard !slots.isEmpty else { return nil }

        var runs: [[HourSlot]] = []
        for slot in slots {
            if let lastRun = runs.last, let lastHour = lastRun.last?.hour, slot.hour == lastHour + 1 {
                runs[runs.count - 1].append(slot)
            } else {
                runs.append([slot])
            }
        }

        guard let bestRun = runs.max(by: { isBetter($1, than: $0) }),
              let first = bestRun.first, let last = bestRun.last else {
            return nil
        }

        let risingCount = bestRun.filter { $0.trend == .rising }.count
        let fallingCount = bestRun.count - risingCount
        let trend: CatchConditions.Trend = risingCount >= fallingCount ? .rising : .falling
        let currentSpeeds = bestRun.compactMap(\.speedKt)
        let windSpeeds = bestRun.compactMap(\.windMs)

        return BestFishingWindow(
            startHour: first.hour,
            endHour: last.hour + 1,
            trend: trend,
            maxTideChangeCm: bestRun.map(\.deltaCm).max() ?? 0,
            minCurrentKt: currentSpeeds.min(),
            maxCurrentKt: currentSpeeds.max(),
            maxWindMs: windSpeeds.max(),
            windExcludedAsSample: windExcludedAsSample,
            isPro: isPro
        )
    }

    private static func makeSlot(
        hour: Int,
        day: String,
        heightByHour: [Int: Double],
        currentByHour: [Int: MSILCurrent.Reading],
        effectiveWind: HourlyWindBatch?
    ) -> HourSlot? {
        let delta: Double
        let trend: CatchConditions.Trend
        if let h0 = heightByHour[hour], let h1 = heightByHour[hour + 1] {
            delta = abs(h1 - h0)
            trend = h1 >= h0 ? .rising : .falling
        } else if hour == 23, let h22 = heightByHour[22], let h23 = heightByHour[23] {
            delta = abs(h23 - h22)
            trend = h23 >= h22 ? .rising : .falling
        } else {
            return nil
        }

        guard delta >= minimumTideChangeCm else { return nil }

        let speedKt = currentByHour[hour]?.point.speedKt
        if let speedKt, speedKt < minimumCurrentKt || speedKt > maximumCurrentKt {
            return nil
        }

        let windMs = effectiveWind?.wind(for: day, hour: hour)?.speedMs
        if let windMs, windMs > maximumWindMs {
            return nil
        }

        var score = min(delta, 40.0)
        if let speedKt, sweetCurrentRangeKt.contains(speedKt) {
            score += 10.0
        }
        if let windMs, windMs <= calmWindMs {
            score += 5.0
        }

        return HourSlot(
            hour: hour,
            deltaCm: delta,
            trend: trend,
            speedKt: speedKt,
            windMs: windMs,
            score: score
        )
    }

    private static func isBetter(_ lhs: [HourSlot], than rhs: [HourSlot]) -> Bool {
        let leftScore = lhs.reduce(0) { $0 + $1.score }
        let rightScore = rhs.reduce(0) { $0 + $1.score }
        if leftScore != rightScore { return leftScore > rightScore }
        if lhs.count != rhs.count { return lhs.count > rhs.count }
        return (lhs.first?.hour ?? 24) < (rhs.first?.hour ?? 24)
    }
}
