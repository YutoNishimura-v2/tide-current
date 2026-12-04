import Foundation
import CoreGraphics
import MapKit
import SwiftUI
import TideDomain

struct CurrentMapScreen: View {
    @ObservedObject var subscriptions: Subscriptions
    let referenceSpot: MSILCurrent.Location?
    let fishingSpot: MSILTide.Spot?
    let sampleTide: TideTable?
    @Binding var isOffline: Bool
    private var plan: Plan { subscriptions.plan }

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme
    @State private var date = ScreenshotDemo.referenceTime
    @State private var hour = PaidPredictions.calendar.component(.hour, from: ScreenshotDemo.referenceTime)
    @State private var isPlaying = false
    @State private var showsUpgrade = false
    @State private var result: DayResult?
    @State private var retry = 0
    @State private var tideResult: TideResult?
    @State private var windResult: (key: String, batch: HourlyWindBatch?)?
    @State private var infoPanelHeight: CGFloat = 0
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var area: MSILCurrentArea? {
        fishingSpot.flatMap { PaidUpdates.currentArea(for: $0) }
    }

    private var currentReference: MSILCurrent.Location? { referenceSpot ?? fishingSpot?.location }
    private var loadKey: String { "\(PaidPredictions.day(date))-\(fishingSpot?.id ?? "")-\(retry)" }

    private struct DayResult {
        let day: String
        let batch: MSILCurrentClient.Batch?
        var issue: PredictionIssue? = nil
    }

    private struct TideResult {
        let day: String
        let spotID: String
        let tables: [TideTable]
        var issue: PredictionIssue?
        let savedAt: Date?

        var table: TideTable? { tables.first { $0.day == day && !$0.isEmpty } }
        var followingDay: TideTable? { tables.first { $0.day > day && !$0.isEmpty } }
    }

    private var selectedTide: TideResult? {
        guard let tideResult, tideResult.day == PaidPredictions.day(date),
              tideResult.spotID == fishingSpot?.id else { return nil }
        return tideResult
    }

    private static let client = MSILCurrentClient()

    static let region = MKCoordinateRegion(
        center: .init(latitude: CurrentMapDay.tokyoBayCenter.latitude,
                      longitude: CurrentMapDay.tokyoBayCenter.longitude),
        span: .init(latitudeDelta: CurrentMapDay.tokyoBayLatitudeDelta,
                    longitudeDelta: CurrentMapDay.tokyoBayLongitudeDelta)
    )
    private static let calendar = PaidPredictions.calendar
    private static let sectionSpacing: CGFloat = 4
    private static let mapSectionSpacing: CGFloat = 4
    private static let topPadding: CGFloat = 4
    private static let creditBottomPadding: CGFloat = 24
    private static let mapMinimumHeight: CGFloat = 540
    private static let tideColumnWidth: CGFloat = 150
    fileprivate static let landmarkClearance = CurrentMapPin.size + 30
    private var captionColor: Color { colorScheme == .dark ? Color("DarkMapCaption") : .secondary }
    private let captionBackground = Color(uiColor: .systemBackground)

    var body: some View {
        let day = PaidPredictions.day(date)
        GeometryReader { viewport in
            let day = PaidPredictions.day(date)
            let current = result.flatMap { $0.day == day ? $0 : nil }
            let slot = day.replacingOccurrences(of: "-", with: "") + String(format: "%02d00", hour)
            let prediction = current?.batch?.predictions.first { $0.time == slot }
            let reference = prediction.flatMap { prediction in
                currentReference.flatMap { MSILCurrent.nearestPoint(to: $0, in: prediction.points) }
                    ?? prediction.points.first
            }
            let issue = isOffline ? PredictionIssue.offline : current?.issue
            let hourMarks = current?.batch.map { marks(for: $0) }
            let hasMap = area != nil && plan != .free && prediction?.points.isEmpty == false
            let showsHourControlsOnMap = hasMap && !dynamicTypeSize.isAccessibilitySize
            ScrollView {
                VStack(alignment: .leading, spacing: Self.sectionSpacing) {
                    let header = VStack(alignment: .leading, spacing: Self.sectionSpacing) {
                        if plan == .pro {
                            forecastControls(showsPlayback: hourMarks != nil, isSample: current?.batch?.isSample == true)
                        }
                        if area != nil && plan != .free {
                            if let issue {
                                PredictionNotice(issue: issue, topic: "潮流マップ", savedAt: current?.batch?.savedAt) { retry += 1 }
                            }
                            if let hourMarks, !showsHourControlsOnMap { hourControls(marks: hourMarks) }
                            if hasMap && dynamicTypeSize.isAccessibilitySize { speedLegend }
                        }
                    }

                    if hasMap, let prediction {
                        let landmarkMinimum = infoPanelHeight + 2 * Self.landmarkClearance + 24
                        BayMapLayout(
                            availableHeight: viewport.size.height - Self.topPadding - Self.creditBottomPadding,
                            minimumMapHeight: max(Self.mapMinimumHeight, landmarkMinimum),
                            spacing: Self.mapSectionSpacing
                        ) {
                            header
                            mapReading(prediction, reference: reference, overlayMarks: showsHourControlsOnMap ? hourMarks : nil)
                            timeControls(hourMarks: hourMarks, reference: reference)
                            mapFooter
                        }
                    } else {
                        header
                        if area == nil {
                            UnsupportedCurrentNotice()
                        } else if plan == .free {
                            CurrentMapPreview()
                            Button("有料プランで見る") {
                                showsUpgrade = plan.opensPaywall(from: .lockedMap)
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.large)
                            .accessibilityIdentifier("map-upgrade")
                        } else {
                            VStack(alignment: .leading, spacing: Self.mapSectionSpacing) {
                                timeControls(hourMarks: hourMarks, reference: nil)
                                mapWindCredit
                                if issue != nil {
                                    if current?.batch != nil {
                                        Text("選択時刻の保存データなし").font(.footnote)
                                    }
                                    CurrentMapPreview()
                                } else if current != nil {
                                    Text("この時刻の潮流がありません。別の時刻を選んでください")
                                } else {
                                    ProgressView("潮流を読み込み中")
                                }
                            }
                        }
                    }
                    if area != nil, plan != .free, issue == nil, let savedAt = current?.batch?.savedAt {
                        SavedPredictionAge(savedAt: savedAt)
                    }
                    if plan == .pro, let fishingSpot {
                        if area == nil { selectedTimeReading(spot: fishingSpot, reference: nil) }
                        tideStatus
                        if !hasMap, selectedTide?.table != nil { MSILPredictionCredit() }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, Self.topPadding)
                .padding(.bottom, Self.creditBottomPadding)
            }
            .background(captionBackground)
            .accessibilityIdentifier("current-map-scroll")
        }
        .navigationTitle(plan == .pro ? "潮汐・潮流" : "東京湾の潮流マップ")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: plan == .pro ? loadKey : nil) {
            isPlaying = false
            if plan == .pro, let area { await load(day: day, area: area) }
        }
        .task(id: plan == .pro ? loadKey : nil) {
            guard plan == .pro, let fishingSpot else {
                windResult = nil
                return
            }
            let key = loadKey
            let batch = await WeatherKitWindClient.shared.hourlyWind(for: fishingSpot, day: day, now: ScreenshotDemo.referenceTime)
            guard !Task.isCancelled else { return }
            windResult = (key, batch)
        }
        .task(id: plan == .pro ? loadKey : nil) {
            guard plan == .pro, let fishingSpot else { return }
            let client = MSILTideClient()
            do {
                let forecast = try await client.forecast(for: fishingSpot, day: day, includeFollowingDay: true,
                                                         allowCached: false)
                try Task.checkCancellation()
                let hasTable = forecast.tables.contains { $0.day == day && !$0.isEmpty }
                tideResult = TideResult(day: day, spotID: fishingSpot.id, tables: forecast.tables,
                                        issue: hasTable ? nil : .empty, savedAt: hasTable ? forecast.savedAt : nil)
            } catch {
                guard !Task.isCancelled else { return }
                let issue = PredictionIssue(error)
                if ScreenshotDemo.enabled {
                    tideResult = TideResult(day: day, spotID: fishingSpot.id, tables: [], issue: issue, savedAt: nil)
                } else if var retained = selectedTide, retained.table != nil {
                    retained.issue = issue
                    tideResult = retained
                } else {
                    let cached = client.cachedForecast(for: fishingSpot, day: day)
                    tideResult = TideResult(day: day, spotID: fishingSpot.id, tables: cached.tables,
                                            issue: issue, savedAt: cached.savedAt)
                }
            }
        }
        .task(id: isPlaying) {
            guard isPlaying else { return }
            while !Task.isCancelled {
                do {
                    try await Task.sleep(for: .milliseconds(850))
                } catch {
                    return
                }
                guard !Task.isCancelled, isPlaying else { return }
                hour = (hour + 1) % CurrentMapDay.hours.count
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { isPlaying = false }
        }
        .onChange(of: day) { _, _ in
            let now = ScreenshotDemo.referenceTime
            hour = day == PaidPredictions.day(now) ? Self.calendar.component(.hour, from: now) : 0
        }
        .onDisappear { isPlaying = false }
        .sheet(isPresented: $showsUpgrade) {
            Paywall(subscriptions: subscriptions, spot: fishingSpot)
        }
    }

    @MainActor
    private func load(day: String, area: MSILCurrentArea) async {
        isPlaying = false
        if result?.day != day {
            result = nil
        }
        do {
            let batch = try await Self.client.hourly(in: area, day: day)
            try Task.checkCancellation()
            result = DayResult(day: day, batch: batch)
        } catch {
            guard !Task.isCancelled else { return }
            if ScreenshotDemo.enabled {
                result = DayResult(day: day, batch: nil, issue: PredictionIssue(error))
                return
            }
            let cached = await Self.client.cachedMap(in: area, day: day)
            guard !Task.isCancelled else { return }
            if result?.batch != nil {
                result?.issue = PredictionIssue(error)
            } else if let cached {
                let availableHours = cached.predictions.compactMap { Int($0.time.dropFirst(8).prefix(2)) }
                if !availableHours.contains(hour), let first = availableHours.first { hour = first }
                let batch = MSILCurrentClient.Batch(predictions: cached.predictions, isSample: false,
                                                    savedAt: cached.savedAt)
                result = DayResult(day: day, batch: batch, issue: PredictionIssue(error))
            } else {
                result = DayResult(day: day, batch: nil, issue: PredictionIssue(error))
            }
        }
    }

    @ViewBuilder
    private var tideStatus: some View {
        if let tideResult = selectedTide, let issue = isOffline ? PredictionIssue.offline : tideResult.issue {
            PredictionNotice(issue: issue, topic: "潮見表", savedAt: tideResult.savedAt) { retry += 1 }
        }
    }

    private func spotTideReading(for spot: MSILTide.Spot) -> some View {
        let reading = selectedTide?.table.flatMap {
            CurrentMapDay.spotTide(hour: hour, table: $0, followingDay: selectedTide?.followingDay)
        }
        let text: String
        if let reading {
            let trend = reading.trend.map { $0 == .rising ? " 上げ" : " 下げ" } ?? ""
            let level = "\(Int(reading.heightCm.rounded())) cm\(trend)"
            if let turn = reading.nextTurn {
                let kind = turn.kind == .high ? "満潮" : "干潮"
                let prefix = reading.nextTurnIsFollowingDay ? "翌日の" : "次の"
                let time = String(format: "%02d:%02d", turn.minute / 60, turn.minute % 60)
                text = "\(level)・\(prefix)\(kind) \(time)"
            } else {
                text = "\(level)・次の満干データなし"
            }
        } else {
            text = selectedTide == nil ? "釣り場の潮位を読み込み中" : "選択時刻の潮位データなし"
        }
        return Text("\(spot.name) \(text)")
            .font(.caption.weight(.semibold).monospacedDigit())
            .accessibilityIdentifier("map-spot-tide")
    }

    private func selectedTimeReading(spot: MSILTide.Spot?, reference: MSILCurrent.Point?) -> some View {
        let time = String(format: "%02d:00", hour)
        return VStack(alignment: .leading, spacing: 2) {
            Text("\(time) 日本時間")
                .font(.headline.monospacedDigit())
                .accessibilityIdentifier("map-hour")
            if let spot { spotTideReading(for: spot) }
            if let reference {
                let current = reference.speedKt == 0 ? "潮止まり・0 ノット" : currentArrowLabel(reference)
                let station = "\(area?.name ?? "潮流")基準点"
                Text("\(station)\n\(current.replacingOccurrences(of: " ノット", with: "\u{00A0}ノット"))")
                    .font(.caption.monospacedDigit())
                    .accessibilityLabel("\(station) \(current)")
                    .accessibilityIdentifier("map-selected-current")
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func timeControls(hourMarks: [CurrentMapDay.Mark]?, reference: MSILCurrent.Point?) -> some View {
        let controlsLayout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Self.mapSectionSpacing))
            : AnyLayout(HStackLayout(alignment: .center, spacing: Self.mapSectionSpacing))
        return controlsLayout {
            if plan == .pro {
                selectedTimeReading(spot: fishingSpot, reference: reference)
                    .frame(width: dynamicTypeSize.isAccessibilitySize || hourMarks == nil
                           ? nil : Self.tideColumnWidth, alignment: .leading)
            }
            if let hourMarks {
                CurrentHourSlider(hour: $hour, marks: hourMarks, captionColor: captionColor) { isPlaying = false }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private func mapReading(_ prediction: MSILCurrent.Prediction, reference: MSILCurrent.Point?,
                            overlayMarks: [CurrentMapDay.Mark]?) -> some View {
        liveMap(points: prediction.points, reference: reference)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: 2) {
                    if let overlayMarks {
                        hourControls(marks: overlayMarks)
                    }
                    if !dynamicTypeSize.isAccessibilitySize { speedLegend }
                }
                .padding(8)
                .background(.background.opacity(0.88), in: RoundedRectangle(cornerRadius: 8))
                .padding(8)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { infoPanelHeight = $0 }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("map-info-panel")
            }
    }

    private var mapFooter: some View {
        VStack(alignment: .leading, spacing: 0) {
            mapWindCredit
            MSILPredictionCredit(spacing: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private var mapWindCredit: some View {
        let day = PaidPredictions.day(date)
        if windResult?.key == loadKey, let batch = windResult?.batch,
           batch.wind(for: day, hour: hour) != nil {
            WindForecastInfo(batch: batch, day: day, foreground: captionColor,
                             identifier: "map-wind-source") {
                isPlaying = false
            }
        }
    }

    private func marks(for batch: MSILCurrentClient.Batch) -> [CurrentMapDay.Mark] {
        guard let reference = currentReference ?? batch.predictions.first?.points.first?.location else { return [] }
        return (try? CurrentMapDay.marks(for: reference, predictions: batch.predictions)) ?? []
    }

    private func liveMap(points: [MSILCurrent.Point], reference: MSILCurrent.Point?) -> some View {
        TokyoBayCurrentMap(
            points: points,
            fishingSpot: fishingSpot,
            currentReference: reference?.location,
            referenceReading: reference.map { "\(area?.name ?? "潮流")基準点 \(currentArrowLabel($0))" },
            topInset: infoPanelHeight
        )
    }

    private func forecastControls(showsPlayback: Bool, isSample: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) {
                    forecastDatePicker
                    Spacer(minLength: 0)
                    if showsPlayback { playbackButtons }
                }
                VStack(alignment: .leading, spacing: 4) {
                    forecastDatePicker
                    if showsPlayback { playbackButtons }
                }
            }
            if isSample {
                Text("仮のデータ").font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    private var forecastDatePicker: some View {
        HStack(spacing: 6) {
            Text("予測日").accessibilityHidden(true)
            DatePicker("予測日", selection: $date, displayedComponents: .date)
                .labelsHidden()
                .datePickerStyle(.compact)
                .environment(\.calendar, Self.calendar)
                .environment(\.timeZone, Self.calendar.timeZone)
                .environment(\.locale, Locale(identifier: "ja_JP"))
                .fixedSize(horizontal: true, vertical: false)
                .frame(minHeight: 44)
                .accessibilityIdentifier("map-date")
        }
    }

    private var playbackButtons: some View {
        HStack(spacing: 6) {
            let now = ScreenshotDemo.referenceTime
            let isToday = Self.calendar.isDate(date, inSameDayAs: now)
            let target = PaidPredictions.hourlyStart(isToday: isToday, currentHour: Self.calendar.component(.hour, from: now))
            Button {
                isPlaying = false
                let now = ScreenshotDemo.referenceTime
                hour = PaidPredictions.hourlyStart(isToday: Self.calendar.isDate(date, inSameDayAs: now),
                                                   currentHour: Self.calendar.component(.hour, from: now))
            } label: {
                Text(isToday ? "現在" : "\(target)時へ")
                    .padding(.horizontal, 10)
                    .frame(minWidth: 44, minHeight: 44)
                    .background(.quaternary, in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.primary)
            .accessibilityIdentifier("map-reset-hour")

            Button {
                isPlaying = false
                hour = min(CurrentMapDay.hours.upperBound, hour + 1)
            } label: {
                Text("＋1時間")
                    .padding(.horizontal, 12)
                    .frame(minWidth: 44, minHeight: 44)
                    .background(.quaternary, in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.primary)
            .accessibilityLabel("1時間進める")
            .accessibilityIdentifier("map-next-hour")
            .disabled(hour == CurrentMapDay.hours.upperBound)
            Button {
                isPlaying.toggle()
            } label: {
                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                    .frame(minWidth: 44, minHeight: 44)
                    .background(.quaternary, in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.primary)
            .accessibilityLabel(isPlaying ? "一時停止" : "再生")
        }
        .font(.caption)
    }

    private func hourControls(marks: [CurrentMapDay.Mark]) -> some View {
        let dayString = PaidPredictions.day(date)
        let windLoaded = windResult?.key == loadKey
        let windBatch = windLoaded ? windResult?.batch : nil
        let wind = windBatch?.wind(for: dayString, hour: hour)
        return VStack(alignment: .leading, spacing: 4) {
            if let wind {
                Text("風：\(HourlyWind.directionLabel(degrees: wind.directionDegrees)) \(String(format: "%.1f", wind.speedMs))m/s")
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("map-wind-reading")
            }
            if wind != nil, let fishingSpot, let windBatch {
                Text("\(fishingSpot.name) \(hour)時の予報・\(windBatch.sourceName)")
                    .foregroundStyle(captionColor)
            }
            if wind == nil, windLoaded {
                Text(HourlyWindBatch.failureMessage)
                    .foregroundStyle(.secondary)
            }
            if !marks.isEmpty {
                let selectedMark = marks.first { $0.hour == hour }
                WrappingRow(spacing: 12) {
                    markerLabel("潮止まり", symbol: .slack,
                                selected: selectedMark?.isSlack == true)
                        .accessibilityIdentifier("map-slack-marker")
                    markerLabel("転流", symbol: .turn,
                                selected: selectedMark?.isTurn == true)
                        .accessibilityIdentifier("map-turn-marker")
                }
            }
        }
        .font(.caption)
    }

    private func markerLabel(_ name: String, symbol: MapTimeSymbol, selected: Bool) -> some View {
        let time = String(format: "%02d:00", hour)
        return Label {
            Text(selected ? "\(name) \(time)" : name)
                .fontWeight(selected ? .semibold : .regular)
        } icon: {
            symbol.icon
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
    }

    private var speedLegend: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) {
                speedLegendTitle
                speedLegendItems
            }
            VStack(alignment: .leading, spacing: 4) {
                speedLegendTitle
                WrappingRow(spacing: 8) { speedLegendItems }
            }
        }
        .font(.caption2)
    }

    private var speedLegendTitle: some View {
        Text("流速（ノット）").foregroundStyle(.secondary)
            .accessibilityIdentifier("map-speed-legend-title")
    }

    @ViewBuilder private var speedLegendItems: some View {
        ForEach(CurrentMapDay.SpeedStep.allCases, id: \.self) { step in
            HStack(spacing: 3) {
                arrow(step).accessibilityHidden(true)
                Text(step.label)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .accessibilityIdentifier("map-speed-class-\(step.rawValue)")
            }
        }
    }

    private func arrow(_ step: CurrentMapDay.SpeedStep) -> some View {
        Image(systemName: "arrow.up")
            .font(.system(size: 8 + CGFloat(step.rawValue) * 2, weight: .bold))
            .foregroundStyle(step.color)
            .padding(2)
            .background(.background, in: Circle())
    }
}

/// Measures the header, controls and credits at the final width. The map and
/// slider are placed in consecutive rows even when the content must scroll.
private struct BayMapLayout: Layout {
    let availableHeight: CGFloat
    let minimumMapHeight: CGFloat
    let spacing: CGFloat
    private let mapIndex = 1

    private func rowHeights(width: CGFloat?, subviews: Subviews) -> [CGFloat] {
        let intrinsic = ProposedViewSize(width: width, height: nil)
        var heights = subviews.indices.map { index in
            index == mapIndex ? 0 : subviews[index].sizeThatFits(intrinsic).height
        }
        let gaps = CGFloat(heights.count - 1) * spacing
        let remaining = availableHeight - heights.reduce(0, +) - gaps
        heights[mapIndex] = max(minimumMapHeight, remaining)
        return heights
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions().width
        let heights = rowHeights(width: width, subviews: subviews)
        return CGSize(width: width, height: heights.reduce(0, +) + CGFloat(heights.count - 1) * spacing)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let heights = rowHeights(width: bounds.width, subviews: subviews)
        var y = bounds.minY
        for (view, height) in zip(subviews, heights) {
            view.place(at: CGPoint(x: bounds.minX, y: y), anchor: .topLeading,
                       proposal: ProposedViewSize(width: bounds.width, height: height))
            y += height + spacing
        }
    }
}

extension CurrentMapDay.SpeedStep {
    fileprivate var length: CGFloat { 10 + CGFloat(rawValue) * 4 }

    var color: Color {
        switch self {
        case .underHalf: .blue
        case .halfToOne: .teal
        case .oneToTwo: .purple
        case .twoOrMore: .red
        }
    }

    var label: String {
        switch self {
        case .underHalf: "0.5未満"
        case .halfToOne: "0.5-1"
        case .oneToTwo: "1-2"
        case .twoOrMore: "2以上"
        }
    }
}

private enum MapTimeSymbol {
    case slack
    case turn

    var icon: some View {
        Image(systemName: self == .slack ? "minus" : "diamond.fill")
            .foregroundStyle(self == .slack ? Color.blue : Color.orange)
    }
}

private struct CurrentHourSlider: View {
    @Binding var hour: Int
    let marks: [CurrentMapDay.Mark]
    let captionColor: Color
    let onEdit: () -> Void

    private let inset: CGFloat = 16
    private let lastHour = CurrentMapDay.hours.upperBound
    private let ticks = [6, 12, 18]
    private var selectedMark: CurrentMapDay.Mark? { marks.first { $0.hour == hour } }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            adjustableTrack
            if !marks.isEmpty { timeBarLegend }
        }
    }

    private var timeBarLegend: some View {
        WrappingRow(spacing: 8) {
            Label { Text("潮止まり") } icon: { MapTimeSymbol.slack.icon }
            Label { Text("転流") } icon: { MapTimeSymbol.turn.icon }
        }
        .font(.caption2)
        .foregroundStyle(captionColor)
    }

    private var slackRuns: [ClosedRange<Int>] {
        let slackHours = Set(marks.filter(\.isSlack).map(\.hour))
        return slackHours.sorted().compactMap { start in
            guard !slackHours.contains(start - 1) else { return nil }
            var end = start
            while slackHours.contains(end + 1) { end += 1 }
            return start...end
        }
    }

    private var adjustableTrack: some View {
        VStack(spacing: 0) {
            track
            tickLabels
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("予測時刻")
        .accessibilityIdentifier("map-time-slider")
        .accessibilityValue("\(hour)時、日本時間"
                            + (selectedMark?.isSlack == true ? "、潮止まり" : "")
                            + (selectedMark?.isTurn == true ? "、転流" : ""))
        .accessibilityHint("上下にスワイプすると1時間ずつ変更できます")
        .accessibilityAdjustableAction { direction in
            onEdit()
            switch direction {
            case .increment: hour = min(lastHour, hour + 1)
            case .decrement: hour = max(0, hour - 1)
            @unknown default: break
            }
        }
    }

    private var track: some View {
        GeometryReader { geometry in
            let width = max(1, geometry.size.width - inset * 2)
            let thumb = inset + width * CGFloat(hour) / CGFloat(lastHour)
            ZStack(alignment: .topLeading) {
                Capsule().fill(.quaternary).frame(width: width, height: 4).offset(x: inset, y: 20)
                Capsule().fill(Color.accentColor).frame(width: thumb - inset, height: 4).offset(x: inset, y: 20)
                ForEach(ticks, id: \.self) { tick in
                    Capsule().fill(.secondary).frame(width: 1, height: 10)
                        .position(x: tickPosition(tick, width: width), y: 22)
                }
                ForEach(slackRuns, id: \.lowerBound) { run in
                    let start = tickPosition(run.lowerBound, width: width)
                    let end = tickPosition(run.upperBound, width: width)
                    Capsule().fill(Color.blue)
                        .frame(width: end - start + 6, height: 1.5)
                        .position(x: (start + end) / 2, y: 6)
                }
                ForEach(marks.filter(\.isTurn)) { mark in
                    let x = inset + width * CGFloat(mark.position)
                    MapTimeSymbol.turn.icon.font(.system(size: 7)).position(x: x, y: 38)
                }
                Circle().fill(Color.accentColor).frame(width: 18, height: 18).position(x: thumb, y: 22)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                onEdit()
                let fraction = min(1, max(0, (value.location.x - inset) / width))
                hour = Int((fraction * CGFloat(lastHour)).rounded())
            })
        }
        .frame(height: 44)
    }

    private var tickLabels: some View {
        HStack {
            Text("0時")
            Spacer()
            Text("23時")
        }
        .overlay {
            GeometryReader { geometry in
                let width = max(1, geometry.size.width - inset * 2)
                ForEach(ticks, id: \.self) { tick in
                    Text("\(tick)時")
                        .position(x: tickPosition(tick, width: width), y: geometry.size.height / 2)
                }
            }
        }
        .font(.caption.monospacedDigit())
        .foregroundStyle(captionColor)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func tickPosition(_ tick: Int, width: CGFloat) -> CGFloat {
        inset + width * CGFloat(tick) / CGFloat(lastHour)
    }
}

/// Bundled Tokyo Bay sample shown before any paid prompt and when no saved forecast exists.
struct CurrentMapPreview: View {
    private static let sample = try? MSILCurrentClient().tokyoBaySample().predictions.first

    var body: some View {
        let prediction = ScreenshotDemo.enabled
            ? ScreenshotDemo.currents.dropFirst(ScreenshotDemo.hour).first : Self.sample
        VStack(alignment: .leading, spacing: 4) {
            if let prediction {
                let hour = prediction.time.dropFirst(8).prefix(2)
                Text("表示例・東京湾 \(hour)時の潮流").font(.headline)
                TokyoBayCurrentMap(points: prediction.points)
                    .frame(height: 170)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                MSILPredictionCredit()
            } else {
                Text("潮流マップの見本を表示できません").font(.footnote)
            }
        }
    }
}

/// Background-only MapKit Tokyo Bay base map with current arrows, spot pin, and reference marker.
private struct TokyoBayCurrentMap: View {
    let points: [MSILCurrent.Point]
    var fishingSpot: MSILTide.Spot? = nil
    var currentReference: MSILCurrent.Location? = nil
    var referenceReading: String? = nil
    var topInset: CGFloat = 0
    @State private var position: MapCameraPosition = .region(CurrentMapScreen.region)
    @State private var projection: (proxy: MapProxy, revision: Int)?

    var body: some View {
        GeometryReader { geometry in
            let rect = fittedRect(in: geometry.size)
            ZStack {
                MapReader { proxy in
                    map
                        .onAppear { updateProjection(using: proxy) }
                        .onMapCameraChange(frequency: .continuous) { _ in updateProjection(using: proxy) }
                }
                // Render the selected forecast in SwiftUI, independently of MapReader's content.
                if let projection {
                    mapSymbols(using: projection.proxy, size: geometry.size)
                }
            }
            .onChange(of: rect, initial: true) { _, rect in
                guard let rect else { return }
                position = .rect(MKMapRect(x: Double(rect.minX), y: Double(rect.minY),
                                           width: Double(rect.width), height: Double(rect.height)))
            }
        }
        .clipped()
        .accessibilityElement(children: .contain)
        .contentShape(.accessibility, Rectangle())
        .accessibilityIdentifier("current-map-view")
    }

    private func updateProjection(using proxy: MapProxy) {
        // The proxy may be the same value even though its camera has moved.
        projection = (proxy, (projection?.revision ?? 0) &+ 1)
    }

    private var map: some View {
        Map(position: $position, interactionModes: [.pan, .zoom]) {
            if let fishingSpot {
                Annotation("", coordinate: mapCoordinate(fishingSpot.location),
                           anchor: CurrentMapLandmark.fishingSpot.anchor(fishingSpot: fishingSpot, reference: currentReference)) {
                    landmarkLabel(fishingSpot.name, landmark: .fishingSpot,
                                  pinID: "map-spot-pin", labelID: "map-fishing-spot")
                }
            }
        }
        .mapStyle(.standard(emphasis: .muted, pointsOfInterest: .excludingAll))
    }

    private func mapSymbols(using proxy: MapProxy, size: CGSize) -> some View {
        let reference = currentReference.flatMap { proxy.convert(mapCoordinate($0), to: .local) }
        let above = CurrentMapLandmark.reference.anchor(fishingSpot: fishingSpot, reference: currentReference) == .bottom
        let labelBounds = reference.map { CurrentMapSymbolLayout.referenceLabel(at: $0, above: above, width: size.width) }
        let viewport = CGRect(origin: .zero, size: size)
        let title = referenceReading ?? "潮流の基準点"

        return ZStack(alignment: .topLeading) {
            ForEach(Array(points.enumerated()), id: \.offset) { entry in
                let point = entry.element
                if let center = proxy.convert(mapCoordinate(point.location), to: .local),
                   CurrentMapSymbolLayout.showsArrow(at: center, in: viewport, avoiding: labelBounds) {
                    mapArrow(point).position(center)
                }
            }
            if let reference, let labelBounds {
                CurrentMapPin(title: title, landmark: .reference)
                    .noninteractiveMapSymbol()
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(title)
                    .accessibilityIdentifier("map-reference-pin")
                    .position(x: reference.x, y: reference.y + (above ? -1 : 1) * CurrentMapPin.size / 2)
                Text(title)
                    .font(.caption2.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .padding(.horizontal, 6)
                    .frame(width: labelBounds.width, height: labelBounds.height)
                    .background(.background, in: Capsule())
                    .dynamicTypeSize(...DynamicTypeSize.large)
                    .noninteractiveMapSymbol()
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(title)
                    .accessibilityIdentifier("map-reference-reading")
                    .position(x: labelBounds.midX, y: labelBounds.midY)
            }
        }
        .frame(width: size.width, height: size.height)
    }

    private func landmarkLabel(_ name: String, landmark: CurrentMapLandmark, pinID: String,
                               labelID: String) -> some View {
        let above = landmark.anchor(fishingSpot: fishingSpot, reference: currentReference) == .bottom
        let label = Text(name)
            .font(.caption2.weight(.semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .padding(.horizontal, 6)
            .frame(height: 20)
            .background(.background, in: Capsule())
            .frame(maxWidth: 200)
            .dynamicTypeSize(...DynamicTypeSize.large)
            .accessibilityIdentifier(labelID)
        return VStack(spacing: 2) {
            if above { label }
            CurrentMapPin(title: name, landmark: landmark)
                .accessibilityIdentifier(pinID)
            if !above { label }
        }
    }

    private func fittedRect(in size: CGSize) -> CGRect? {
        let landmarks = [fishingSpot?.location, currentReference].compactMap { $0 }.map {
            let point = MKMapPoint(mapCoordinate($0))
            return CGPoint(x: point.x, y: point.y)
        }
        guard !landmarks.isEmpty else { return nil }
        let region = CurrentMapScreen.region
        let northWest = MKMapPoint(CLLocationCoordinate2D(
            latitude: region.center.latitude + region.span.latitudeDelta / 2,
            longitude: region.center.longitude - region.span.longitudeDelta / 2))
        let southEast = MKMapPoint(CLLocationCoordinate2D(
            latitude: region.center.latitude - region.span.latitudeDelta / 2,
            longitude: region.center.longitude + region.span.longitudeDelta / 2))
        let base = CGRect(x: northWest.x, y: northWest.y,
                          width: southEast.x - northWest.x, height: southEast.y - northWest.y)
        let side = min(106, size.width * 0.45)
        let top = topInset + CurrentMapScreen.landmarkClearance
        let bottom = CurrentMapScreen.landmarkClearance
        let visible = CGRect(x: side, y: top, width: size.width - 2 * side, height: size.height - top - bottom)
        return CurrentMapDay.fittedMapRect(base: base, landmarks: landmarks, viewport: size, visible: visible)
    }
}

private extension View {
    func noninteractiveMapSymbol() -> some View {
        // Let pan and zoom reach the map while keeping the symbol's accessibility frame.
        contentShape(.interaction, Path())
            .contentShape(.accessibility, Rectangle())
    }
}

private enum CurrentMapSymbolLayout {
    // The arrow is clipped to this frame after rotation, including its background.
    static let arrowSize: CGFloat = 30
    static let labelHeight: CGFloat = 20

    static func referenceLabel(at pin: CGPoint, above: Bool, width: CGFloat) -> CGRect {
        let labelWidth = min(220, max(0, width - 12))
        let x = min(max(6, pin.x - labelWidth / 2), width - labelWidth - 6)
        let offset = CurrentMapPin.size + 2
        let y = above ? pin.y - offset - labelHeight : pin.y + offset
        return CGRect(x: x, y: y, width: labelWidth, height: labelHeight)
    }

    static func showsArrow(at center: CGPoint, in viewport: CGRect, avoiding label: CGRect?) -> Bool {
        let glyph = CGRect(x: center.x - arrowSize / 2, y: center.y - arrowSize / 2,
                           width: arrowSize, height: arrowSize)
        return viewport.intersects(glyph) && !(label?.intersects(glyph) ?? false)
    }
}

func mapCoordinate(_ location: MSILCurrent.Location) -> CLLocationCoordinate2D {
    .init(latitude: location.latitude, longitude: location.longitude)
}

private func mapArrow(_ point: MSILCurrent.Point) -> some View {
    let step = CurrentMapDay.SpeedStep(knots: point.speedKt)
    return Image(systemName: point.speedKt == 0 ? "minus" : "arrow.up")
        .font(.system(size: step.length, weight: .bold))
        .foregroundStyle(step.color)
        .padding(2)
        .background(.background, in: Circle())
        .rotationEffect(.degrees(point.speedKt == 0 ? 0 : point.direction))
        .frame(width: CurrentMapSymbolLayout.arrowSize, height: CurrentMapSymbolLayout.arrowSize)
        .clipped()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(currentArrowLabel(point))
        .accessibilityIdentifier("map-current-arrow")
        .noninteractiveMapSymbol()
}
