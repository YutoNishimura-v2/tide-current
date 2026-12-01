import Foundation
import SwiftUI
import TideDomain
import WidgetKit

private struct TideEntry: TimelineEntry {
    let date: Date
    let data: PaidPredictions.WidgetData?

    var activeData: PaidPredictions.WidgetData? { data.flatMap { $0.expires > date ? $0 : nil } }
}

private struct TideProvider: TimelineProvider {
    func placeholder(in context: Context) -> TideEntry { TideEntry(date: .now, data: nil) }

    func getSnapshot(in context: Context, completion: @escaping (TideEntry) -> Void) {
        completion(TideEntry(date: .now, data: load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TideEntry>) -> Void) {
        let now = Date.now
        let data = load()
        let dates = data?.timeline(from: now) ?? [now]
        let entries = dates.map { TideEntry(date: $0, data: data) }
        let policy: TimelineReloadPolicy = if let data, let last = dates.last, last < data.expires {
            .atEnd
        } else {
            .never
        }
        completion(Timeline(entries: entries, policy: policy))
    }

    private func load() -> PaidPredictions.WidgetData? {
        guard let url = PaidPredictions.WidgetData.file,
              let payload = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(PaidPredictions.WidgetData?.self, from: payload)
    }
}

private struct TideWidgetView: View {
    let entry: TideEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let data = entry.activeData {
                let tides = data.today(at: entry.date) ?? []
                let turn = data.nextTurn(at: entry.date)
                let countdown = data.nextCountdown(at: entry.date)
                Text(data.spotName).font(.headline).lineLimit(1)
                HStack(alignment: .top, spacing: 12) {
                    nextTurn(countdown, data: data)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("今日の潮汐").font(.caption).foregroundStyle(.secondary)
                        if !tides.isEmpty {
                            tideRow("満潮", tides: tides.filter(\.high))
                            tideRow("干潮", tides: tides.filter { !$0.high })
                        } else {
                            Text("予測なし").font(.caption)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                if let wind = data.todayWind, !wind.isEmpty {
                    Text("風：\(wind)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                predictionCredit(tides: tides, hasTurn: turn != nil, hasWind: data.todayWind.map { !$0.isEmpty } ?? false)
                if turn == nil, countdown != nil, !tides.contains(where: { $0.isJMA == false }) {
                    Text("海上保安庁・海しるAPI（表示の保証なし）")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            } else {
                Text("潮見表").font(.headline)
                Text("アプリを開いてウィジェットを設定").font(.subheadline)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .containerBackground(.background, for: .widget)
    }

    @ViewBuilder
    private func predictionCredit(tides: [PaidPredictions.WidgetData.Tide], hasTurn: Bool, hasWind: Bool) -> some View {
        let hasMSIL = hasTurn || tides.contains { $0.isJMA == false }
        let hasJMA = tides.contains { $0.isJMA == true }
        let hasLegacyTides = tides.contains { $0.isJMA == nil }
        if hasMSIL || hasJMA || hasLegacyTides || hasWind {
            let sources = [
                hasMSIL ? "海上保安庁・海しるAPI" : nil,
                hasJMA ? "気象庁（加工）" : nil,
                hasWind ? "気象庁" : nil,
                hasLegacyTides ? "潮汐の出典はアプリ参照" : nil
            ].compactMap { $0 }.joined(separator: "、")
            Text("\(sources)（表示の保証なし）")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    private func nextTurn(_ countdown: PaidPredictions.CurrentCountdown?, data: PaidPredictions.WidgetData) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("次の転流・潮止まり").font(.caption).foregroundStyle(.secondary)
            if data.currentSupported == false {
                Text("東京湾の釣り場のみ").font(.caption)
            } else if let countdown {
                Text(countdown.text)
                    .font(.headline.monospacedDigit())
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                let time = clock(countdown.event.date)
                Text(PaidPredictions.day(countdown.event.date) == PaidPredictions.day(entry.date) ? "\(time)ごろ" : "明日 \(time)ごろ")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            } else {
                Text("予測なし").font(.caption)
            }
        }
    }

    private func tideRow(_ label: String, tides: [PaidPredictions.WidgetData.Tide]) -> some View {
        let times = tides.map { clock($0.date) }.joined(separator: "  ")
        return HStack(spacing: 4) {
            Text(label).foregroundStyle(.secondary)
            Text(times.isEmpty ? "—" : times).monospacedDigit()
        }
        .font(.caption)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }

    private func clock(_ date: Date) -> String {
        let parts = PaidPredictions.calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
    }
}

@main
struct TideTodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: PaidPredictions.WidgetData.kind, provider: TideProvider()) { entry in
            TideWidgetView(entry: entry)
        }
        .configurationDisplayName("今日の潮汐と転流")
        .description("釣り場の満潮・干潮と次の転流を日本時間で表示します。")
        .supportedFamilies([.systemMedium])
    }
}
