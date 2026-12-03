import Foundation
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
    @State private var tideResult: (day: String, spotID: String, table: TideTable?, issue: PredictionIssue?, savedAt: Date?)?
    @State private var windResult: (key: String, batch: HourlyWindBatch?)?
    @State private var mapHeaderHeight: CGFloat = 0
    @State private var sliderHeight: CGFloat = 0
    @State private var mapCreditHeight: CGFloat = 0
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
    private static let creditBottomPadding: CGFloat = 14
    private var captionColor: Color { colorScheme == .dark ? Color("DarkMapCaption") : .secondary }
    private let captionBackground = Color(uiColor: .systemBackground)

    var body: some View {
        let day = PaidPredictions.day(date)
        let current = result.flatMap { $0.day == day ? $0 : nil }
        let slot = day.replacingOccurrences(of: "-", with: "") + String(format: "%02d00", hour)
        let prediction = current?.batch?.predictions.first { $0.time == slot }
        let issue = isOffline ? PredictionIssue.offline : current?.issue
        let hourMarks = current?.batch.map { marks(for: $0) }
        let hasMap = area != nil && plan != .free && prediction?.points.isEmpty == false
        let showsHourControlsOnMap = hasMap && !dynamicTypeSize.isAccessibilitySize

        ScrollView {
            VStack(alignment: .leading, spacing: Self.sectionSpacing) {
                VStack(alignment: .leading, spacing: Self.sectionSpacing) {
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
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                    mapHeaderHeight = height
                }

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
                        if hasMap, let prediction {
                            mapReading(prediction, overlayMarks: showsHourControlsOnMap ? hourMarks : nil)
                        }
                        if let hourMarks {
                            CurrentHourSlider(hour: $hour, marks: hourMarks, captionColor: captionColor) { isPlaying = false }
                                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                                    sliderHeight = height
                                }
                        }
                        if hasMap {
                            MSILPredictionCredit(spacing: 0)
                                .fixedSize(horizontal: false, vertical: true)
                                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                                    mapCreditHeight = height
                                }
                        } else if issue != nil {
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
                    if issue == nil, let savedAt = current?.batch?.savedAt {
                        SavedPredictionAge(savedAt: savedAt)
                    }
                    if !hasMap { mapWindCredit }
                }
                if plan == .pro, let fishingSpot {
                    tidePanel(for: fishingSpot, day: day)
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, Self.topPadding)
            .padding(.bottom, 16)
        }
        .background(captionBackground)
        .accessibilityIdentifier("current-map-scroll")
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
                let forecast = try await client.forecast(for: fishingSpot, day: day, includeFollowingDay: false,
                                                         allowCached: false)
                try Task.checkCancellation()
                let table = forecast.tables.first.flatMap { $0.isEmpty ? nil : $0 }
                tideResult = (day, fishingSpot.id, table, table == nil ? .empty : nil,
                              table == nil ? nil : forecast.savedAt)
            } catch {
                guard !Task.isCancelled else { return }
                if ScreenshotDemo.enabled {
                    tideResult = (day, fishingSpot.id, nil, PredictionIssue(error), nil)
                } else if let retained = tideResult, retained.day == day, retained.spotID == fishingSpot.id,
                   let table = retained.table {
                    tideResult = (day, fishingSpot.id, table, PredictionIssue(error), retained.savedAt)
                } else {
                    let cached = client.cachedForecast(for: fishingSpot, day: day, includeFollowingDay: false)
                    tideResult = (day, fishingSpot.id, cached.tables.first, PredictionIssue(error), cached.savedAt)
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
    private func tidePanel(for spot: MSILTide.Spot, day: String) -> some View {
        if let tideResult, tideResult.day == day, tideResult.spotID == spot.id {
            if let table = tideResult.table {
                DisclosureGroup("\(spot.name)の潮汐") {
                    let now = ScreenshotDemo.referenceTime
                    let parts = Self.calendar.dateComponents([.hour, .minute], from: now)
                    let minute = day == PaidPredictions.day(now) ? (parts.hour ?? 0) * 60 + (parts.minute ?? 0) : 0
                    TideSections(table: table, referenceMinute: minute, isSample: false,
                                 followingDay: nil)
                }
                .frame(minHeight: 44)
            }
            if let issue = isOffline ? PredictionIssue.offline : tideResult.issue {
                PredictionNotice(issue: issue, topic: "潮見表", savedAt: tideResult.savedAt) { retry += 1 }
            }
        } else {
            ProgressView("\(spot.name)の潮汐を読み込み中")
        }
    }

    @ViewBuilder
    private func mapReading(_ prediction: MSILCurrent.Prediction, overlayMarks: [CurrentMapDay.Mark]?) -> some View {
        let point = currentReference.flatMap { MSILCurrent.nearestPoint(to: $0, in: prediction.points) }
            ?? prediction.points.first
        liveMap(points: prediction.points, currentReference: point?.location)
            .containerRelativeFrame(.vertical) { viewportHeight, _ in
                let available = viewportHeight - Self.topPadding - mapHeaderHeight - Self.sectionSpacing
                    - Self.mapSectionSpacing * 2 - sliderHeight - mapCreditHeight - Self.creditBottomPadding
                // Keep a usable map on short screens. The scroll view can reveal any overflow.
                return min(560, max(170, available.rounded(.down)))
            }
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: 2) {
                    if let overlayMarks {
                        hourControls(marks: overlayMarks)
                    }
                    if let point {
                        let reading = "基準点 \(currentArrowLabel(point))"
                        Label(reading, systemImage: CurrentMapLandmark.reference.symbol)
                            .font(.footnote.weight(.semibold))
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(reading)
                            .accessibilityIdentifier("map-reference-reading")
                    }
                    if let fishingSpot {
                        Label("釣り場 \(fishingSpot.name)", systemImage: CurrentMapLandmark.fishingSpot.symbol)
                            .font(.caption)
                            .accessibilityIdentifier("map-fishing-spot")
                    }
                    if !dynamicTypeSize.isAccessibilitySize { speedLegend }
                }
                .padding(8)
                .background(.background.opacity(0.88), in: RoundedRectangle(cornerRadius: 8))
                .padding(8)
            }
            .overlay(alignment: .bottomTrailing) {
                mapWindCredit
                    .padding(.trailing, 8)
                    .padding(.bottom, 30)
            }
    }

    @ViewBuilder
    private var mapWindCredit: some View {
        let day = PaidPredictions.day(date)
        if windResult?.key == loadKey, let batch = windResult?.batch,
           batch.wind(for: day, hour: hour) != nil {
            windCredit(for: batch, day: day, foreground: captionColor)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(captionBackground, in: RoundedRectangle(cornerRadius: 8))
        }
    }

    private func marks(for batch: MSILCurrentClient.Batch) -> [CurrentMapDay.Mark] {
        guard let reference = currentReference ?? batch.predictions.first?.points.first?.location else { return [] }
        return (try? CurrentMapDay.marks(for: reference, predictions: batch.predictions)) ?? []
    }

    private func liveMap(points: [MSILCurrent.Point], currentReference: MSILCurrent.Location?) -> some View {
        TokyoBayCurrentMap(
            points: points,
            fishingSpot: fishingSpot,
            currentReference: currentReference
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
        let time = String(format: "%02d:00", hour)
        return VStack(alignment: .leading, spacing: 4) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { selectedTime(time, wind: wind) }
                VStack(alignment: .leading, spacing: 2) { selectedTime(time, wind: wind) }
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
                    markerLabel("潮止まり", symbol: "minus", color: .blue,
                                selected: selectedMark?.isSlack == true)
                        .accessibilityIdentifier("map-slack-marker")
                    markerLabel("転流", symbol: "diamond.fill", color: .orange,
                                selected: selectedMark?.isTurn == true)
                        .accessibilityIdentifier("map-turn-marker")
                }
            }
        }
        .font(.caption)
    }

    private func markerLabel(_ name: String, symbol: String, color: Color, selected: Bool) -> some View {
        let time = String(format: "%02d:00", hour)
        return Label {
            Text(selected ? "\(name) \(time)" : name)
                .fontWeight(selected ? .semibold : .regular)
        } icon: {
            Image(systemName: symbol).foregroundStyle(color)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func selectedTime(_ time: String, wind: HourlyWind?) -> some View {
        Text("\(time) 日本時間")
            .font(.headline.monospacedDigit())
            .accessibilityIdentifier("map-hour")
        if let wind {
            Text("風：\(HourlyWind.directionLabel(degrees: wind.directionDegrees)) \(String(format: "%.1f", wind.speedMs))m/s")
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("map-wind-reading")
        }
    }

    private var speedLegend: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                speedLegendTitle
                speedLegendItems
            }
            VStack(alignment: .leading, spacing: 4) {
                speedLegendTitle
                WrappingRow(spacing: 8) { speedLegendItems }
            }
        }
        .font(.caption)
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
            .font(.system(size: step.length, weight: .bold))
            .foregroundStyle(step.color)
            .padding(2)
            .background(.background, in: Circle())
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
        adjustableTrack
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
                ForEach(marks) { mark in
                    let x = inset + width * CGFloat(mark.position)
                    if mark.isSlack {
                        Capsule().fill(Color.blue).frame(width: 8, height: 3).position(x: x, y: 6)
                    }
                    if mark.isTurn {
                        Image(systemName: "diamond.fill").font(.system(size: 7))
                            .foregroundStyle(Color.orange).position(x: x, y: 38)
                    }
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

    var body: some View {
        Map(initialPosition: .region(CurrentMapScreen.region), interactionModes: [.pan, .zoom]) {
            ForEach(points.indices, id: \.self) { index in
                let point = points[index]
                Annotation("", coordinate: mapCoordinate(point.location), anchor: .center) {
                    mapArrow(point)
                }
            }
            if let currentReference {
                Annotation("潮流の基準点", coordinate: mapCoordinate(currentReference),
                           anchor: CurrentMapLandmark.reference.anchor(fishingSpot: fishingSpot, reference: currentReference)) {
                    CurrentMapPin(title: "潮流の基準点", landmark: .reference)
                        .offset(x: -30)
                        .accessibilityIdentifier("map-reference-pin")
                }
            }
            if let fishingSpot {
                Annotation(fishingSpot.name, coordinate: mapCoordinate(fishingSpot.location),
                           anchor: CurrentMapLandmark.fishingSpot.anchor(fishingSpot: fishingSpot, reference: currentReference)) {
                    CurrentMapPin(title: fishingSpot.name, landmark: .fishingSpot)
                        .offset(x: 30)
                        .accessibilityIdentifier("map-spot-pin")
                }
            }
        }
        .mapStyle(.standard(emphasis: .muted, pointsOfInterest: .excludingAll))
        .accessibilityIdentifier("current-map-view")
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
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(currentArrowLabel(point))
        .accessibilityIdentifier("map-current-arrow")
}
