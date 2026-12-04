import Charts
import CoreLocation
import Foundation
import Network
import OSLog
import SwiftData
import SwiftUI
import TideDomain

@main
@MainActor
struct TideCurrentApp: App {
    @UIApplicationDelegateAdaptor(PaidAppDelegate.self) private var paid
    private let catchContainer = try? CatchRecord.makeContainer()
    private let table: TideTable? = {
        guard let url = Bundle.main.url(forResource: "tide-sample-tokyo-bay", withExtension: "json"),
              let data = try? Data(contentsOf: url) else {
            return nil
        }
        return try? TideTable.parse(data)
    }()
    var body: some Scene {
        WindowGroup {
            TideScreen(table: table, catchContainer: catchContainer, spotGroups: PaidUpdates.spotGroups,
                       subscriptions: paid.subscriptions, paidUpdates: paid.paidUpdates)
                .preferredColorScheme(ScreenshotDemo.colorScheme)
        }
    }
}

private struct TideScreen: View {
    let table: TideTable?
    let catchContainer: ModelContainer?
    let spotGroups: [MSILTide.SpotGroup]
    @ObservedObject var subscriptions: Subscriptions
    @ObservedObject var paidUpdates: PaidUpdates

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme
    @State private var currentTime = Date.now
    @State private var selectedDate: Date?
    @State private var selectedCurrent: (key: String, batch: MSILCurrentClient.Batch?, issue: PredictionIssue?)?
    @State private var selectedCurrentRequestID = UUID()
    @State private var isScreenVisible = false
    @State private var nowBatch: MSILCurrentClient.Batch? = nil
    @State private var batch: MSILCurrentClient.Batch? = nil
    @State private var nextDayPredictions: [MSILCurrent.Prediction] = []
    @State private var currentIssue: PredictionIssue?
    @State private var currentRetry = 0
    @State private var tideRetry = 0
    @State private var tideStatus: (key: String, issue: PredictionIssue?, savedAt: Date?)?
    @State private var recoveredCatchContainer: ModelContainer?
    @State private var locationReason: String?
    @State private var isOffline = false
    @State private var requestID = UUID()
    @AppStorage(PaidUpdates.selectedSpotKey) private var spotID = ""
    @AppStorage("favoriteFishingSpots") private var favoriteSpotIDs = ""
    @State private var demoSpotID = ""
    @State private var demoFavoriteIDs: Set<String> = []
    @State private var chosenSpot: MSILCurrent.Location? = nil
    @State private var currentSpotID: String?
    @State private var tideTables: [TideTable] = []
    @State private var loadedSpotID: String?
    @State private var tideRequestID = UUID()
    @State private var showsPaywall = false
    @State private var showsSpotPicker = false
    @State private var changingAlerts = false
    @State private var weatherState: (spotID: String, snapshot: JMAWeatherClient.Snapshot?, failed: Bool)?
    @State private var weatherRequestID = UUID()
    @State private var weatherRetry = 0
    @State private var windState: (key: String, batch: HourlyWindBatch?, failed: Bool)?
    @State private var windRequestID = UUID()

    private var now: Date { ScreenshotDemo.enabled ? ScreenshotDemo.now : currentTime }
    private var updatesCountdown: Bool { !ScreenshotDemo.enabled && isScreenVisible && scenePhase == .active }

    private struct PaidRefreshKey: Equatable {
        let day: String
        let spot: String
        let expiry: Date?
    }

    private var paidRefreshKey: PaidRefreshKey? {
        guard !ScreenshotDemo.enabled, scenePhase == .active, subscriptions.loaded else { return nil }
        return PaidRefreshKey(day: day, spot: spot?.id ?? "", expiry: subscriptions.validUntil)
    }

    private var day: String { PaidPredictions.day(now) }
    private var today: Date { PaidPredictions.calendar.startOfDay(for: now) }
    // Stay within the relay's 31-day hourly limit through the last slot of the selected day.
    private var forecastRange: ClosedRange<Date> {
        let days = subscriptions.plan == .pro ? 30 : 7
        return today...today.addingTimeInterval(Double(days) * 86_400)
    }
    private var forecastDate: Date {
        min(max(today, selectedDate ?? today), forecastRange.upperBound)
    }
    private var selectedDay: String { PaidPredictions.day(forecastDate) }
    private var isToday: Bool { selectedDay == day }

    private var minute: Int {
        let calendar = PaidPredictions.calendar
        return calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now)
    }

    private var availableGroups: [MSILTide.SpotGroup] {
        spotGroups + (subscriptions.plan == .pro && !ScreenshotDemo.enabled ? PaidUpdates.proSpotGroups : [])
    }

    private var favoriteIDs: Set<String> {
        ScreenshotDemo.enabled ? demoFavoriteIDs : Set(favoriteSpotIDs.split(separator: ",").map(String.init))
    }

    private var allSpots: [MSILTide.Spot] {
        availableGroups.flatMap(\.spots)
    }

    private var spot: MSILTide.Spot? {
        let spots = allSpots
        if ScreenshotDemo.enabled {
            return spots.first { $0.id == demoSpotID } ?? spots.first
        }
        return spots.first { $0.id == spotID }
    }

    private var activeTideTable: TideTable? {
        if loadedSpotID == spot?.id, let current = tideTables.first(where: { $0.day == selectedDay }) {
            return current
        }
        if ScreenshotDemo.enabled, tideStatus?.issue != nil { return nil }
        return ScreenshotDemo.enabled && table?.day == selectedDay ? table : nil
    }

    private var followingTideTable: TideTable? {
        guard let current = activeTideTable else { return nil }
        if ScreenshotDemo.enabled && loadedSpotID != spot?.id { return nil }
        return tideTables.first { $0.day > current.day }
    }

    private var activeTideMinute: Int {
        isToday ? minute : 0
    }

    private var tideSections: TideSections? {
        if let current = activeTideTable {
            let isSample = ScreenshotDemo.enabled && loadedSpotID != spot?.id
            return TideSections(table: current, referenceMinute: activeTideMinute, isSample: isSample,
                                followingDay: followingTideTable, includeHourlyGraph: false)
        }
        return nil
    }

    private var tideKey: String { "\(spot?.id ?? "")-\(selectedDay)" }

    private var forecastCurrent: MSILCurrentClient.Batch? {
        if isToday { return visibleCurrent }
        guard subscriptions.plan == .pro else { return nil }
        return selectedCurrent?.key == tideKey ? selectedCurrent?.batch : nil
    }

    private var supportedCurrentArea: MSILCurrentArea? {
        spot.flatMap { PaidUpdates.currentArea(for: $0) }
    }

    private var visibleCurrent: MSILCurrentClient.Batch? {
        guard supportedCurrentArea != nil else { return nil }
        if currentSpotID == spot?.id, let batch { return batch }
        return nil
    }

    private var visibleNowCurrent: MSILCurrentClient.Batch? {
        guard supportedCurrentArea != nil else { return nil }
        if currentSpotID == spot?.id {
            let slot = PaidPredictions.currentHourSlot(at: now)
            if let batch, batch.predictions.contains(where: { $0.time == slot }) {
                let known = Set(batch.predictions.map(\.time))
                let additional = nowBatch?.predictions.filter { !known.contains($0.time) } ?? []
                return MSILCurrentClient.Batch(predictions: batch.predictions + additional,
                                               isSample: batch.isSample, savedAt: batch.savedAt)
            }
            if let nowBatch, nowBatch.predictions.contains(where: { $0.time >= slot }) {
                return nowBatch
            }
            if let fallback = nowBatch ?? batch {
                return fallback
            }
        }
        return nil
    }

    private func currentReferenceLocation(for spot: MSILTide.Spot, batch: MSILCurrentClient.Batch?) -> MSILCurrent.Location {
        currentReferencePoint(chosenSpot, near: spot.location, points: batch?.predictions.first?.points ?? [])
            ?? spot.location
    }

    private func currentRows(for spot: MSILTide.Spot, batch: MSILCurrentClient.Batch?) -> [MSILCurrent.Reading] {
        guard let batch else { return [] }
        let reference = currentReferenceLocation(for: spot, batch: batch)
        return (try? MSILCurrent.timeStrip(for: reference, predictions: batch.predictions)) ?? []
    }

    private func homeCurrentLine(for spot: MSILTide.Spot, nextSlack: Date?) -> HomeCurrentLine? {
        guard isToday, supportedCurrentArea != nil else { return nil }
        let rows = currentRows(for: spot, batch: visibleNowCurrent)
        let slot = PaidPredictions.currentHourSlot(at: now)
        guard let current = rows.first(where: { $0.time == slot }) else { return nil }
        return HomeCurrentLine(point: current.point, nextSlack: nextSlack)
    }

    private func currentEvents(for spot: MSILTide.Spot) -> [PaidPredictions.CurrentEvent] {
        guard let visibleCurrent = visibleNowCurrent else { return [] }
        let series = visibleCurrent.isSample
            ? visibleCurrent.predictions
            : visibleCurrent.predictions + nextDayPredictions
        let reference = currentReferenceLocation(for: spot, batch: visibleCurrent)
        return PaidPredictions.events(for: reference, spotID: spot.id, spotName: spot.name, predictions: series)
    }

    var body: some View {
        NavigationStack {
            List {
                if allSpots.isEmpty {
                    Text("釣り場一覧がありません。アプリを開き直してください")
                } else if let spot {
                    let events = currentEvents(for: spot)
                    let nextSlack = events.filter { $0.slack && $0.date > now }.map(\.date).min()
                    let currentLine = homeCurrentLine(for: spot, nextSlack: nextSlack)
                    Section {
                        countdownCard()
                        if let bestWindow = bestWindow(for: spot) {
                            BestFishingWindowLine(window: bestWindow, isToday: isToday)
                        }
                        if let locationReason { Text(locationReason).foregroundStyle(.secondary) }
                        homeHeader(for: spot)
                        if let tideTable = activeTideTable, !tideTable.hourly.isEmpty {
                            TideDayChart(
                                table: tideTable,
                                isToday: isToday,
                                referenceMinute: activeTideMinute,
                                currentRows: currentRows(for: spot, batch: forecastCurrent),
                                currentLine: currentLine,
                                windBatch: activeWindBatch,
                                isPro: subscriptions.plan == .pro
                            )
                            .listRowBackground(TideCardColors.card)
                        } else if let currentLine {
                            currentLine
                                .listRowBackground(TideCardColors.card)
                        }
                        forecastUpgradeButton
                    }

                    UnifiedTideCurrentSection(
                        spot: spot,
                        day: selectedDay,
                        isToday: isToday,
                        referenceMinute: activeTideMinute,
                        tideTable: activeTideTable,
                        currentRows: currentRows(for: spot, batch: forecastCurrent),
                        currentSupported: supportedCurrentArea != nil,
                        isPro: subscriptions.plan == .pro,
                        windBatch: activeWindBatch,
                        windFailed: isWindFailed,
                        onOpenPaywall: {
                            if subscriptions.plan.opensPaywall(from: .hourlyWind) {
                                showsPaywall = true
                            }
                        }
                    )
                    if !isToday, subscriptions.plan == .pro, supportedCurrentArea != nil {
                        if selectedCurrent?.key != tideKey {
                            ProgressView("選択日の潮流を読み込み中")
                        } else if let issue = isOffline ? PredictionIssue.offline : selectedCurrent?.issue {
                            PredictionNotice(issue: issue, topic: "選択日の潮流", savedAt: forecastCurrent?.savedAt) {
                                tideRetry += 1
                            }
                        }
                    }

                    WeatherSection(
                        area: JMAWeatherArea.area(for: spot.id),
                        spotName: spot.name,
                        snapshot: activeWeatherSnapshot,
                        failed: weatherFailed,
                        now: now,
                        tideDay: selectedDay,
                        isPro: subscriptions.plan == .pro,
                        windBatch: activeWindBatch
                    ) {
                        weatherRetry += 1
                    }

                    CurrentSection(batch: visibleNowCurrent, issue: currentSpotID == spot.id ? currentIssue : nil,
                                   now: now,
                                   subscriptions: subscriptions, fishingSpot: spot,
                                   area: supportedCurrentArea,
                                   sampleTide: table,
                                   chosenSpot: $chosenSpot,
                                   isOffline: $isOffline,
                                   countdown: PaidPredictions.nextCurrentCountdown(from: events, at: now)) {
                        currentRetry += 1
                    }
                    .id(spot.id)
                    if let tideStatus, tideStatus.key == tideKey {
                        if let issue = isOffline ? PredictionIssue.offline : tideStatus.issue {
                            PredictionNotice(issue: issue, topic: "潮見表", savedAt: tideStatus.savedAt) { tideRetry += 1 }
                        }
                    } else if tideSections == nil {
                        ProgressView("潮見表を読み込み中")
                    }
                    tideSections?.details
                } else {
                    Section {
                        if let locationReason { Text(locationReason).foregroundStyle(.secondary) }
                        VStack(alignment: .leading, spacing: 4) {
                            Text("釣り場を選んでください").font(.headline)
                            Text("選んだ釣り場の潮汐・潮流と次の転流・潮止まりを表示します。")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                    FishingSpotSections(groups: availableGroups, selectedID: "",
                                        favoriteIDs: subscriptions.plan == .pro ? favoriteIDs : []) { selectedID in
                        spotID = selectedID
                    }
                }
                if let spot, supportedCurrentArea != nil {
                    Section("釣り場の通知") {
                        Toggle("この釣り場の転流・潮止まり", isOn: Binding(
                            get: { !ScreenshotDemo.enabled && subscriptions.plan == .pro && paidUpdates.savedIDs.contains(spot.id) },
                            set: { enabled in
                                if subscriptions.plan.opensPaywall(from: .notificationToggle(enabled)) {
                                    showsPaywall = true
                                } else {
                                    guard !ScreenshotDemo.enabled else { return }
                                    changingAlerts = true
                                    Task {
                                        await paidUpdates.setAlerts(enabled, for: spot, subscriptions: subscriptions)
                                        changingAlerts = false
                                    }
                                }
                            }
                        ))
                        .frame(minHeight: 44)
                        .disabled(changingAlerts || !subscriptions.loaded || ScreenshotDemo.enabled && subscriptions.plan == .pro)
                        if let message = paidUpdates.notificationMessage, subscriptions.plan == .pro {
                            Text(message).foregroundStyle(.secondary)
                        }
                    }
                }
                NavigationLink {
                    SettingsView()
                } label: {
                    Label("設定", systemImage: "gearshape")
                        .frame(minHeight: 44)
                }
                if spot != nil {
                    let currentBatch = forecastCurrent ?? visibleNowCurrent
                    let tideSources = [activeTideTable, followingTideTable].compactMap { $0 }
                    let hasWeather = activeWeatherSnapshot != nil
                    let hasAppleWind = activeWindBatch != nil
                    if !tideSources.isEmpty || currentBatch != nil || hasWeather || hasAppleWind {
                        Section {
                            DisclosureGroup("予測データの出典") {
                                let usesMSILTides = !(ScreenshotDemo.enabled && loadedSpotID != spot?.id)
                                    && !tideSources.isEmpty
                                if currentBatch != nil || usesMSILTides {
                                    MSILPredictionCredit()
                                }
                                if hasWeather {
                                    jmaWeatherCredit()
                                }
                                if let windBatch = activeWindBatch {
                                    windCredit(for: windBatch, day: selectedDay)
                                }
                            }
                        }
                    }
                }
            }
            .onAppear {
                isScreenVisible = true
                currentTime = .now
            }
            .onDisappear {
                isScreenVisible = false
            }
            .onChange(of: spot?.id) { _, _ in
                chosenSpot = nil
                nextDayPredictions = []
            }
            .navigationDestination(isPresented: $showsSpotPicker) {
                FishingSpotPicker(groups: availableGroups, selectedID: spot?.id ?? "",
                                  favoriteIDs: subscriptions.plan == .pro ? favoriteIDs : []) { selectedID in
                    if ScreenshotDemo.enabled { demoSpotID = selectedID }
                    else { spotID = selectedID }
                }
            }
            .navigationTitle("潮見表")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    NavigationLink("釣果記録") {
                        if let catchContainer = recoveredCatchContainer ?? catchContainer {
                            CatchLogView(table: table, subscriptions: subscriptions, preferredSpot: spot,
                                         preferredSpotTables: loadedSpotID == spot?.id ? tideTables : [])
                                .modelContainer(catchContainer)
                        } else {
                            ContentUnavailableView {
                                Label("釣果記録", systemImage: "exclamationmark.circle")
                            } description: {
                                Text("記録を開けません。もう一度開いてください")
                            } actions: {
                                Button("もう一度開く") { recoveredCatchContainer = try? CatchRecord.makeContainer() }
                            }
                            .navigationTitle("釣果記録")
                        }
                    }
                    .accessibilityIdentifier("catch-log")
                }
            }
            .refreshable {
                guard !ScreenshotDemo.enabled, let spot else { return }
                async let currents: Void = loadCurrent(for: spot)
                async let tides: Void = loadTides(for: spot, day: selectedDay)
                async let forecast: Void = loadSelectedCurrent(for: spot, day: selectedDay)
                async let weather: Void = loadWeather(for: spot)
                async let wind: Void = loadWind(for: spot, day: selectedDay)
                _ = await (currents, tides, forecast, weather, wind)
                _ = await paidUpdates.refresh(subscriptions: subscriptions)
            }
        }
        .sheet(isPresented: $showsPaywall) {
            Paywall(subscriptions: subscriptions, spot: spot)
        }
        .task(id: updatesCountdown) {
            guard updatesCountdown else { return }
            currentTime = .now
            while !Task.isCancelled {
                let second = PaidPredictions.calendar.component(.second, from: Date.now)
                let delay = max(1, 60 - second)
                do {
                    try await Task.sleep(for: .seconds(delay))
                } catch {
                    return
                }
                guard !Task.isCancelled, updatesCountdown else { return }
                currentTime = .now
            }
        }
        .task {
            guard !ScreenshotDemo.enabled else { return }
            let monitor = NWPathMonitor()
            defer { monitor.cancel() }
            let updates = AsyncStream<Bool>(bufferingPolicy: .bufferingNewest(1)) { continuation in
                monitor.pathUpdateHandler = { path in
                    _ = continuation.yield(path.status == .unsatisfied)
                }
                monitor.start(queue: DispatchQueue(label: "tide-connection"))
            }
            for await offline in updates { isOffline = offline }
        }
        .task(id: scenePhase == .active ? "\(spot?.id ?? "")-\(day)-\(minute / 60)-\(currentRetry)" : nil) {
            if scenePhase == .active { await loadCurrent(for: spot) }
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            if !ScreenshotDemo.enabled {
                switch CLLocationManager().authorizationStatus {
                case .denied: locationReason = "位置情報がオフです。釣り場を選んでください"
                case .restricted: locationReason = "位置情報が制限されています。釣り場を選んでください"
                default: locationReason = nil
                }
            }
            await subscriptions.refresh()
        }
        .task(id: paidRefreshKey) {
            guard paidRefreshKey != nil else { return }
            if subscriptions.plan == .pro { paidUpdates.scheduleBackgroundRefresh() }
            if subscriptions.plan == .pro, !paidUpdates.savedIDs.isEmpty {
                _ = await paidUpdates.refresh(subscriptions: subscriptions)
            } else {
                _ = await paidUpdates.reconcile(subscriptions: subscriptions)
            }
        }
        .task(id: scenePhase == .active ? "\(tideKey)-\(tideRetry)" : nil) {
            if scenePhase == .active {
                async let tides: Void = loadTides(for: spot, day: selectedDay)
                async let forecast: Void = loadSelectedCurrent(for: spot, day: selectedDay)
                _ = await (tides, forecast)
            }
        }
        .task(id: scenePhase == .active ? "\(spot?.id ?? "")-\(weatherRetry)" : nil) {
            if scenePhase == .active {
                await loadWeather(for: spot)
            }
        }
        .task(id: scenePhase == .active ? "\(tideKey)-\(subscriptions.plan == .pro)" : nil) {
            if scenePhase == .active {
                await loadWind(for: spot, day: selectedDay)
            }
        }
    }

    private var previousForecastDay: Date? {
        guard let prev = PaidPredictions.calendar.date(byAdding: .day, value: -1, to: forecastDate),
              prev >= forecastRange.lowerBound else { return nil }
        return prev
    }

    private var nextForecastDay: Date? {
        guard let next = PaidPredictions.calendar.date(byAdding: .day, value: 1, to: forecastDate),
              next <= forecastRange.upperBound else { return nil }
        return next
    }

    private var forecastDayPicker: some View {
        HStack(spacing: 4) {
            Button {
                if let prev = previousForecastDay { selectedDate = prev }
            } label: {
                Image(systemName: "chevron.left")
                    .frame(minWidth: 32, minHeight: 44)
            }
            .buttonStyle(.borderless)
            .disabled(ScreenshotDemo.enabled || previousForecastDay == nil)
            .accessibilityLabel("前日")
            .accessibilityIdentifier("forecast-prev-day")

            DatePicker("予測日（日本時間）", selection: Binding(
                get: { forecastDate },
                set: { selectedDate = $0 }
            ), in: forecastRange, displayedComponents: .date)
            .labelsHidden()
            .environment(\.calendar, PaidPredictions.calendar)
            .environment(\.timeZone, PaidPredictions.calendar.timeZone)
            .environment(\.locale, Locale(identifier: "ja_JP"))
            .frame(minHeight: 44)
            .disabled(ScreenshotDemo.enabled)

            Button {
                if let next = nextForecastDay {
                    selectedDate = next
                } else if subscriptions.plan == .free {
                    showsPaywall = true
                }
            } label: {
                Image(systemName: "chevron.right")
                    .frame(minWidth: 32, minHeight: 44)
            }
            .buttonStyle(.borderless)
            .disabled(ScreenshotDemo.enabled || (nextForecastDay == nil && subscriptions.plan == .pro))
            .accessibilityLabel("翌日")
            .accessibilityIdentifier("forecast-next-day")
        }
    }

    @ViewBuilder
    private var forecastUpgradeButton: some View {
        if subscriptions.plan == .free {
            Button("8日先以降の潮見表を有料プランで見る") { showsPaywall = true }
                .font(.footnote)
                .frame(minHeight: 44)
        }
    }

    private var activeWeatherSnapshot: JMAWeatherClient.Snapshot? {
        guard let spot, let state = weatherState, state.spotID == spot.id,
              let snapshot = state.snapshot, !snapshot.forecast.isStale(at: now) else {
            return nil
        }
        return snapshot
    }

    private var weatherFailed: Bool {
        guard let spot, let state = weatherState, state.spotID == spot.id else { return false }
        if state.failed { return true }
        if let snapshot = state.snapshot, snapshot.forecast.isStale(at: now) { return true }
        return false
    }

    private func bestWindow(for spot: MSILTide.Spot) -> BestFishingWindow? {
        BestFishingWindow.evaluate(day: selectedDay, tideTable: activeTideTable,
                                   currentRows: currentRows(for: spot, batch: forecastCurrent),
                                   windBatch: activeWindBatch, isPro: subscriptions.plan == .pro)
    }

    private var activeWindBatch: HourlyWindBatch? {
        guard let state = windState, state.key == tideKey else { return nil }
        return state.batch
    }

    private var isWindFailed: Bool {
        guard subscriptions.plan == .pro, let state = windState, state.key == tideKey else { return false }
        return state.failed
    }

    /// The one place the home says its numbers are demo data, whichever source is a sample.
    private var showsSampleLabel: Bool {
        (ScreenshotDemo.enabled && loadedSpotID != spot?.id)
            || forecastCurrent?.isSample == true || visibleNowCurrent?.isSample == true
    }

    /// Spot, forecast day, tide name, daylight and the demo-data label in one compact block.
    @ViewBuilder
    private func homeHeader(for spot: MSILTide.Spot) -> some View {
        let daylight = DaylightTide(date: forecastDate, location: spot.location)
        let tideName = Text("\(daylight.tideName)（目安）")
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(.quaternary, in: Capsule())
            .accessibilityLabel("潮名 \(daylight.tideName)（目安）")
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 8) {
                Button { showsSpotPicker = true } label: {
                    HStack(spacing: 4) {
                        Text(spot.name)
                            .font(.headline)
                            .multilineTextAlignment(.leading)
                            .foregroundStyle(colorScheme == .dark ? Color("DarkControlLabel") : Color.accentColor)
                        Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    }
                    .frame(minHeight: 44)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("釣り場を選ぶ。選択中は\(spot.name)")
                Spacer(minLength: 0)
                if subscriptions.plan == .pro {
                    Button {
                        var updated = favoriteIDs
                        if updated.remove(spot.id) == nil { updated.insert(spot.id) }
                        if ScreenshotDemo.enabled { demoFavoriteIDs = updated }
                        else { favoriteSpotIDs = updated.sorted().joined(separator: ",") }
                    } label: {
                        let saved = favoriteIDs.contains(spot.id)
                        Label(saved ? "釣り場の保存を解除" : "釣り場を保存", systemImage: saved ? "star.fill" : "star")
                            .labelStyle(.iconOnly)
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .buttonStyle(.borderless)
                }
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) { forecastDayPicker; tideName }
                VStack(alignment: .leading, spacing: 4) { forecastDayPicker; tideName }
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) { daylightTimes(daylight); sampleDataLabel }
                VStack(alignment: .leading, spacing: 2) { daylightTimes(daylight); sampleDataLabel }
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func daylightTimes(_ daylight: DaylightTide) -> some View {
        Text("日の出 \(daylight.sunriseMinute.map(daylightClock) ?? "—")")
        Text("日の入 \(daylight.sunsetMinute.map(daylightClock) ?? "—")")
    }

    @ViewBuilder
    private var sampleDataLabel: some View {
        if showsSampleLabel {
            Text("仮のデータ").accessibilityIdentifier("sample-data-label")
        }
    }

    private func daylightClock(_ minute: Int) -> String {
        String(format: "%02d:%02d", minute / 60, minute % 60)
    }

    @ViewBuilder
    private func countdownCard() -> some View {
        if let tide = activeTideTable,
           let countdown = tide.nextTideCountdown(followingDay: followingTideTable, nowMinute: activeTideMinute) {
            VStack(alignment: .leading, spacing: 4) {
                Text(countdown)
                    .font(.title2.weight(.bold).monospacedDigit())
                if !isToday {
                    Text("選択日の0時から（日本時間）").font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 2)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("tide-countdown")
        } else if tideStatus?.key != tideKey && !ScreenshotDemo.enabled {
            ProgressView("満潮・干潮を読み込み中")
        } else {
            Text("次の満潮・干潮の予測がありません")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    @MainActor
    private func loadTides(for spot: MSILTide.Spot?, day: String) async {
        guard let spot else { return }
        let id = UUID()
        tideRequestID = id
        let predictionID = "\(spot.id)-\(day)"
        let client = MSILTideClient()
        do {
            let forecast = try await client.forecast(for: spot, day: day, allowCached: false)
            try Task.checkCancellation()
            guard id == tideRequestID, tideKey == predictionID else { return }
            tideTables = forecast.tables.filter { !$0.isEmpty }
            loadedSpotID = spot.id
            let empty = forecast.tables.first?.isEmpty ?? true
            tideStatus = (predictionID, empty ? .empty : nil, empty ? nil : forecast.savedAt)
            if !ScreenshotDemo.enabled, day == self.day, subscriptions.loaded {
                _ = await paidUpdates.reconcile(subscriptions: subscriptions)
            }
        } catch {
            guard !Task.isCancelled, id == tideRequestID, tideKey == predictionID else { return }
            if ScreenshotDemo.enabled {
                tideTables = []
                loadedSpotID = nil
                tideStatus = (predictionID, PredictionIssue(error), nil)
                return
            }
            var savedAt = tideStatus.flatMap { $0.key == predictionID ? $0.savedAt : nil }
            if loadedSpotID != spot.id || !tideTables.contains(where: { $0.day == day }) {
                let cached = client.cachedForecast(for: spot, day: day)
                tideTables = cached.tables
                loadedSpotID = spot.id
                savedAt = cached.savedAt
            }
            tideStatus = (predictionID, PredictionIssue(error), savedAt)
        }
    }

    @MainActor
    private func loadSelectedCurrent(for spot: MSILTide.Spot?, day: String) async {
        guard subscriptions.plan == .pro, day != self.day, !ScreenshotDemo.enabled, let spot,
              let area = PaidUpdates.currentArea(for: spot) else { return }
        let key = "\(spot.id)-\(day)"
        let id = UUID()
        selectedCurrentRequestID = id
        let client = MSILCurrentClient()
        do {
            let result = try await client.hourly(in: area, day: day)
            guard !Task.isCancelled, id == selectedCurrentRequestID, tideKey == key else { return }
            selectedCurrent = (key, result, nil)
        } catch {
            let cached = await client.cachedMap(in: area, day: day)
            guard !Task.isCancelled, id == selectedCurrentRequestID, tideKey == key else { return }
            let batch = cached.map {
                MSILCurrentClient.Batch(predictions: $0.predictions, isSample: false, savedAt: $0.savedAt)
            }
            selectedCurrent = (key, batch, PredictionIssue(error))
        }
    }

    @MainActor
    private func loadCurrent(for spot: MSILTide.Spot?) async {
        guard let spot, let area = PaidUpdates.currentArea(for: spot) else { return }
        let id = UUID()
        requestID = id
        let now = self.now
        let day = PaidPredictions.day(now)
        let tomorrow = PaidPredictions.day(now.addingTimeInterval(86_400))
        let client = MSILCurrentClient()
        let logger = Logger(subsystem: "TideCurrent", category: "LoadCurrent")
        logger.info("loadCurrent start spot=\(spot.id, privacy: .public) area=\(area.id, privacy: .public) slot=\(PaidPredictions.currentHourSlot(at: now), privacy: .public) demo=\(ScreenshotDemo.enabled, privacy: .public)")
        do {
            try Task.checkCancellation()
            let result = try await client.current(in: area, now: now, allowSample: false)
            try Task.checkCancellation()
            guard id == requestID else { return }
            nowBatch = result
            batch = result
            currentSpotID = spot.id
            currentIssue = nil
            logger.info("loadCurrent current ok spot=\(spot.id, privacy: .public) slots=\(result.predictions.count)")

            let fullDay = try await client.hourly(in: area, day: day)
            guard !Task.isCancelled, id == requestID else { return }
            batch = fullDay
            logger.info("loadCurrent hourly ok spot=\(spot.id, privacy: .public) slots=\(fullDay.predictions.count)")
            if !ScreenshotDemo.enabled, subscriptions.loaded {
                _ = await paidUpdates.reconcile(subscriptions: subscriptions)
            }
            guard !Task.isCancelled, id == requestID else { return }
            let cachedTomorrow = await client.cachedHourly(in: area, day: tomorrow)
            let reference = currentReferenceLocation(for: spot, batch: batch)
            let tomorrowSeries = if !cachedTomorrow.isEmpty {
                cachedTomorrow
            } else if PaidPredictions.nextCurrentCountdown(for: reference, spotID: spot.id, spotName: spot.name,
                                                         predictions: batch?.predictions ?? [], at: now) == nil {
                try await client.earlyHours(in: area, day: tomorrow, reusing: result)
            } else {
                [MSILCurrent.Prediction]()
            }
            guard !Task.isCancelled, id == requestID else { return }
            nextDayPredictions = tomorrowSeries
        } catch {
            guard !Task.isCancelled, id == requestID else { return }
            logger.error("loadCurrent failed spot=\(spot.id, privacy: .public) error=\(String(describing: error), privacy: .public)")
            if ScreenshotDemo.enabled {
                nowBatch = nil
                batch = nil
                nextDayPredictions = []
                currentSpotID = spot.id
                currentIssue = PredictionIssue(error)
                return
            }
            let cached = await client.cachedCurrent(in: area)
            let cachedTomorrow = await client.cachedHourly(in: area, day: tomorrow)
            guard !Task.isCancelled, id == requestID else { return }
            if currentSpotID != spot.id || batch == nil {
                batch = cached
            }
            if currentSpotID != spot.id || nowBatch == nil {
                nowBatch = cached
            }
            if (batch?.predictions.count ?? 0) <= 3, let dailyCached = await client.cachedMap(in: area, day: day) {
                guard !Task.isCancelled, id == requestID else { return }
                batch = MSILCurrentClient.Batch(predictions: dailyCached.predictions, isSample: false,
                                                savedAt: dailyCached.savedAt)
            }
            if currentSpotID != spot.id || nextDayPredictions.isEmpty {
                nextDayPredictions = cachedTomorrow
            }
            currentSpotID = spot.id
            currentIssue = PredictionIssue(error)
        }
    }

    @MainActor
    private func loadWeather(for spot: MSILTide.Spot?) async {
        guard let spot, let area = JMAWeatherArea.area(for: spot.id) else { return }
        if ScreenshotDemo.enabled {
            let snapshot = ScreenshotDemo.jmaWeather(for: area)
            weatherState = (spot.id, snapshot, snapshot == nil)
            return
        }
        let id = UUID()
        weatherRequestID = id
        do {
            let snapshot = try await JMAWeatherClient().fetch(for: area, now: now)
            guard !Task.isCancelled, id == weatherRequestID else { return }
            weatherState = (spot.id, snapshot, false)
        } catch {
            guard !Task.isCancelled, id == weatherRequestID else { return }
            weatherState = (spot.id, nil, true)
        }
    }

    @MainActor
    private func loadWind(for spot: MSILTide.Spot?, day: String) async {
        guard let spot else {
            windState = nil
            return
        }
        let key = "\(spot.id)-\(day)"
        let id = UUID()
        windRequestID = id
        let batch = await WeatherKitWindClient.shared.hourlyWind(for: spot, day: day, now: now)
        guard !Task.isCancelled, id == windRequestID, tideKey == key else { return }
        windState = (key, batch, batch == nil)
    }
}

enum TideCardColors {
    static let card = adaptive(light: 0xFFFFFF, dark: 0x1C1C1E)
    static let blueText = adaptive(light: 0x005BB8, dark: 0x71B6FF)
    static let grayText = adaptive(light: 0x595959, dark: 0xB3B3B8)
    static let selectedHour = adaptive(light: 0xEBF3FB, dark: 0x233247)

    private static func adaptive(light: UInt32, dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            let rgb = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat((rgb >> 16) & 255) / 255,
                           green: CGFloat((rgb >> 8) & 255) / 255,
                           blue: CGFloat(rgb & 255) / 255, alpha: 1)
        })
    }
}

private struct UnifiedTideCurrentSection: View {
    let spot: MSILTide.Spot
    let day: String
    let isToday: Bool
    let referenceMinute: Int
    let tideTable: TideTable?
    let currentRows: [MSILCurrent.Reading]
    let currentSupported: Bool
    let isPro: Bool
    let windBatch: HourlyWindBatch?
    let windFailed: Bool
    let onOpenPaywall: () -> Void

    @ScaledMetric(relativeTo: .caption2) private var slotWidth: CGFloat = 56
    @ScaledMetric(relativeTo: .caption2) private var windSlotWidth: CGFloat = 52
    @ScaledMetric(relativeTo: .caption2) private var textRowHeight: CGFloat = 16
    private let rowSpacing: CGFloat = 4
    private let columnPadding: CGFloat = 6
    private let stripPadding: CGFloat = 4
    private var showsWindRows: Bool { isPro && windBatch != nil }
    private var tideRowsHeight: CGFloat { 4 * (textRowHeight + rowSpacing) + directionRowHeight }
    @State private var expanded = ScreenshotDemo.pro || ScreenshotDemo.paywall
    @State private var leadingHour: Int?
    @State private var anchoredSelection: String?
    private var currentHour: Int { max(0, min(23, referenceMinute / 60)) }
    private var startHour: Int { PaidPredictions.hourlyStart(isToday: isToday, currentHour: currentHour) }
    private var windDirectionHeight: CGFloat { 2 * textRowHeight + rowSpacing }
    private var directionRowHeight: CGFloat { currentRows.isEmpty ? textRowHeight : windDirectionHeight }
    private var stripSelection: String { "\(spot.id)-\(day)" }

    private func reading(for hour: Int) -> MSILCurrent.Reading? {
        let target = day.replacingOccurrences(of: "-", with: "") + String(format: "%02d00", hour)
        return currentRows.first { $0.time == target }
    }

    private func wind(for hour: Int) -> HourlyWind? {
        windBatch?.wind(for: day, hour: hour)
    }

    private func tideHeight(for hour: Int) -> Double? {
        tideTable?.hourlyReading(at: hour)?.heightCm
    }

    var body: some View {
        let hasTideCurve = tideTable.map { !$0.hourly.isEmpty } ?? false
        let hasAnyData = hasTideCurve || !currentRows.isEmpty
        if hasAnyData {
            Section {
                DisclosureGroup("1時間ごとの潮位・潮流", isExpanded: $expanded) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .top, spacing: 6) {
                            hourlyRowLabels
                            ScrollViewReader { proxy in
                                ScrollView(.horizontal) {
                                    hourlyStrip
                                        .padding(.vertical, stripPadding)
                                }
                                .scrollTargetBehavior(.viewAligned)
                                .scrollPosition(id: $leadingHour, anchor: .leading)
                                .contentMargins(.horizontal, 0, for: .scrollContent)
                                .clipped()
                                .contentShape(Rectangle())
                                .accessibilityIdentifier("hourly-strip")
                                .onAppear { [hour = anchoredSelection == stripSelection ? leadingHour ?? startHour : startHour] in
                                    anchoredSelection = stripSelection
                                    leadingHour = hour
                                    proxy.scrollTo(hour, anchor: .leading)
                                }
                                // Reapply the retained hour when wind changes the viewport and slot widths.
                                .id(showsWindRows)
                                .onChange(of: stripSelection) { _, selection in
                                    anchoredSelection = selection
                                    leadingHour = startHour
                                    proxy.scrollTo(startHour, anchor: .leading)
                                }
                            }
                        }
                        Label("横にスクロール", systemImage: "arrow.left.and.right")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .accessibilityElement(children: .combine)
                            .accessibilityIdentifier("hourly-scroll-cue")
                    }
                    if isPro, windFailed {
                        Text(HourlyWindBatch.failureMessage)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("wind-failed-note")
                    }
                    if isPro, let windBatch {
                        WindForecastInfo(batch: windBatch, day: day, identifier: "hourly-wind-source")
                    } else if !isPro {
                        Button {
                            onOpenPaywall()
                        } label: {
                            HStack(spacing: 4) {
                                Text("風：Proで1時間ごとに表示")
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .accessibilityHidden(true)
                            }
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .font(.footnote)
                        .foregroundStyle(Color.accentColor)
                        .accessibilityIdentifier("hourly-wind-pro-offer")
                    }
                }
                .listRowBackground(TideCardColors.card)
            }
        }
    }

    private var hourlyRowLabels: some View {
        VStack(alignment: .trailing, spacing: rowSpacing) {
            Color.clear.frame(width: 0, height: textRowHeight)
                .accessibilityHidden(true)
            Text(currentRows.isEmpty ? "流向" : "潮流の向き\n（流れる先）")
                .multilineTextAlignment(.trailing)
                .lineLimit(2)
                .frame(height: directionRowHeight)
                .accessibilityLabel(currentRows.isEmpty ? "流向" : "潮流の向き（流れる先）")
                .accessibilityIdentifier("hourly-current-direction-label")
            Text("流速（kt）").frame(height: textRowHeight)
            Color.clear.frame(width: 0, height: textRowHeight)
                .accessibilityHidden(true)
            Text("潮位（cm）").frame(height: textRowHeight)
            if showsWindRows {
                Text("風向（来る方角）\n矢印は進む先")
                    .multilineTextAlignment(.trailing)
                    .lineLimit(2)
                    .frame(height: windDirectionHeight)
                    .accessibilityLabel("風向（来る方角）、矢印は進む先")
                    .accessibilityIdentifier("hourly-wind-direction-label")
                Text("風速（m/s）")
                    .frame(height: textRowHeight)
                    .accessibilityIdentifier("hourly-wind-speed-label")
            }
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .fixedSize(horizontal: true, vertical: false)
        .padding(.top, columnPadding + stripPadding)
    }

    @ViewBuilder
    private var hourlyStrip: some View {
        let columnHeight = tideRowsHeight + (showsWindRows ? windDirectionHeight + textRowHeight + 2 * rowSpacing : 0)
        HStack(alignment: .top, spacing: 0) {
            ForEach(0..<24, id: \.self) { hour in
                let isNow = isToday && hour == currentHour
                let row = currentSupported ? reading(for: hour) : nil
                let windRow = isPro ? wind(for: hour) : nil
                let height = tideHeight(for: hour)
                let tideTrend = tideTable.flatMap {
                    CatchConditions.tideState(in: $0, day: day, minute: hour * 60)
                }.map { $0.trend == .rising ? "上げ" : "下げ" }
                let speed = row.map { currentArrowLabel($0.point) } ?? "潮流データなし"
                let tide = height.map { "潮位 \(Int($0.rounded()))センチ \(tideTrend ?? "")" } ?? "潮位データなし"
                let windDirection = windRow.map { HourlyWind.directionLabel(degrees: $0.directionDegrees) }
                let windVoice = windRow.flatMap { wind in
                    windDirection.map { "、風 \($0) \(String(format: "%.1f", wind.speedMs))メートル毎秒" }
                } ?? ""
                let turn = row?.isTurn == true ? "、転流" : ""
                let slack = row?.isSlack == true && row?.point.speedKt != 0 ? "、潮止まり" : ""
                VStack(spacing: rowSpacing) {
                    Text(String(format: "%02d時", hour))
                        .font(.caption2.monospacedDigit())
                        .fontWeight(isNow ? .bold : .regular)
                        .foregroundStyle(isNow ? TideCardColors.blueText : .secondary)
                        .frame(height: textRowHeight)
                    Group {
                        if let row {
                            currentDirectionIcon(row.point)
                                .foregroundStyle(CurrentMapDay.SpeedStep(knots: row.point.speedKt).color)
                        } else {
                            Text("—").foregroundStyle(.secondary)
                        }
                    }
                    .font(.caption)
                    .frame(height: directionRowHeight)
                    Text(row.map { "\(currentSpeedText($0.point.speedKt))kt" } ?? "—")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(row == nil ? .secondary : .primary)
                        .frame(height: textRowHeight)
                    // Size the event row independently of the label, including empty hours.
                    Color.clear.frame(height: textRowHeight)
                        .overlay {
                            if let row, row.isTurn || row.isSlack {
                                Text(row.isSlack ? "潮止まり" : "転流")
                                    .font(.caption2)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                                    .foregroundStyle(row.isSlack ? TideCardColors.blueText : Color.orange)
                            }
                        }
                    Text(height.map { "\(Int($0.rounded())) \(tideTrend ?? "")" } ?? "—")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(height == nil ? .secondary : .primary)
                        .frame(height: textRowHeight)
                    if showsWindRows {
                        VStack(spacing: rowSpacing) {
                            if let windRow, let windDirection {
                                Text(windDirection)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .frame(height: textRowHeight)
                                Image(systemName: "arrow.down")
                                    .rotationEffect(.degrees(windRow.directionDegrees))
                                    .font(.caption2)
                                    .foregroundStyle(.teal)
                                    .accessibilityHidden(true)
                                    .frame(height: textRowHeight)
                                Text(String(format: "%.1fm/s", windRow.speedMs))
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 2)
                                    .frame(height: textRowHeight)
                            } else {
                                Color.clear.frame(height: windDirectionHeight)
                                Text("—").font(.caption2).foregroundStyle(.secondary)
                                    .frame(height: textRowHeight)
                            }
                        }
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 2)
                .containerRelativeFrame(.horizontal) { width, _ in
                    hourSlotWidth(in: width)
                }
                .frame(height: columnHeight, alignment: .top)
                .padding(.vertical, columnPadding)
                .background(isNow ? TideCardColors.selectedHour : Color.clear, in: RoundedRectangle(cornerRadius: 6))
                .contentShape(Rectangle())
                .id(hour)
                .accessibilityElement(children: .combine)
                .contentShape(.accessibility, Rectangle())
                .accessibilityIdentifier("hourly-slot-\(hour)")
                .accessibilityLabel("\(hour)時、\(speed)、\(tide)\(windVoice)\(turn)\(slack)")
            }
            if isToday {
                // Leave enough scroll range to lead with the current hour even at 23:00.
                Color.clear
                    .containerRelativeFrame(.horizontal) { width, _ in width - hourSlotWidth(in: width) }
                    .frame(height: 0)
                    .accessibilityHidden(true)
            }
        }
        .scrollTargetLayout()
    }

    private func hourSlotWidth(in width: CGFloat) -> CGFloat {
        let minimumWidth = showsWindRows ? windSlotWidth : slotWidth
        let visibleCount = max(1, floor(width / minimumWidth))
        return width / visibleCount
    }
}

private struct WeatherSection: View {
    let area: JMAWeatherArea?
    let spotName: String
    let snapshot: JMAWeatherClient.Snapshot?
    let failed: Bool
    let now: Date
    let tideDay: String
    let isPro: Bool
    let windBatch: HourlyWindBatch?
    let retry: () -> Void

    var body: some View {
        if let area {
            Section {
                if let snapshot, !snapshot.forecast.isStale(at: now) {
                    let forecast = snapshot.forecast
                    let selectedForecast = forecast.days.first { PaidPredictions.day($0.date) == tideDay }
                    let selectedWave = selectedForecast?.wave.flatMap { $0.isEmpty ? nil : $0 }
                    DisclosureGroup {
                        if snapshot.warnings.isEmpty {
                            Text("発表中の警報・注意報はありません")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        } else {
                            ForEach(snapshot.warnings, id: \.code) { warning in
                                Text("\(warning.name)（\(warning.status)）")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.orange)
                            }
                        }
                        ForEach(forecast.days, id: \.date) { day in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(targetDate(day.date))
                                    .font(.subheadline.weight(.semibold))
                                Text("天気：\(day.weather)")
                                Text("風：\(day.wind)")
                                Text("\(area.areaName)の予報・気象庁")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                if let wave = day.wave {
                                    Text("波：\(displayWave(wave))")
                                }
                            }
                            .font(.footnote)
                            .padding(.vertical, 2)
                        }
                        if !forecast.pops.isEmpty {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("降水確率")
                                    .font(.subheadline.weight(.semibold))
                                ForEach(forecast.pops, id: \.date) { slot in
                                    Text("\(popLabel(slot.date))：\(slot.percent)%")
                                }
                            }
                            .font(.footnote)
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("天気・風・波").font(.headline)
                                if let firstWarning = snapshot.warnings.first {
                                    Text(firstWarning.name)
                                        .font(.caption.weight(.semibold))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.orange.opacity(0.18), in: Capsule())
                                }
                            }
                            if selectedWave == nil {
                                Text("選択日の波予報はありません")
                                    .font(.subheadline)
                            }
                            let hour = PaidPredictions.calendar.component(.hour, from: now)
                            let spotWind = PaidPredictions.day(now) == tideDay
                                ? windBatch?.wind(for: tideDay, hour: hour) : nil
                            if let windBatch, let wind = spotWind {
                                Text("\(targetDate(now)) \(hour)時の予報・\(windBatch.sourceName)")
                                    .font(.caption.weight(.semibold))
                                    .accessibilityAddTraits(.isHeader)
                                Text("\(spotName)の風：\(HourlyWind.directionLabel(degrees: wind.directionDegrees)) \(String(format: "%.1f", wind.speedMs))m/s")
                                    .font(.subheadline)
                            }
                            if let day = selectedForecast ?? forecast.days.first {
                                let forecastDay = PaidPredictions.day(day.date)
                                let date = JMAWeatherForecast.targetDateLabel(day.date, comparedToTideDay: tideDay)
                                Text("\(date) \(area.areaName)・気象庁")
                                    .font(.caption.weight(.semibold))
                                    .accessibilityAddTraits(.isHeader)
                                    .padding(.top, spotWind == nil ? 0 : 4)
                                if let wave = day.wave, !wave.isEmpty {
                                    Text("波 \(displayWave(wave))")
                                        .font(forecastDay == tideDay ? .subheadline.weight(.semibold) : .subheadline)
                                } else if let waveDay = forecast.days.first(where: { $0.wave?.isEmpty == false }),
                                          let wave = waveDay.wave {
                                    Text("\(targetDate(waveDay.date)) 波 \(displayWave(wave))")
                                        .font(.subheadline)
                                }
                                if !day.weather.isEmpty {
                                    Text(day.weather)
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                                if let pop = forecast.pops.first(where: {
                                    PaidPredictions.day($0.date) == forecastDay && !$0.percent.isEmpty
                                }) {
                                    let popHour = PaidPredictions.calendar.component(.hour, from: pop.date)
                                    Text("降水確率 \(pop.percent)%（\(popHour)時〜）")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Text(day.wind)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                            }
                            if !isPro {
                                Text("1時間ごとの風予報はPro")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 4)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("weather-card")
                    }
                    Link(JMAWeatherClient.attributionLine, destination: JMAWeatherClient.forecastPageURL)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("jma-weather-credit")
                } else if failed {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(JMAWeatherClient.failureMessage)
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("weather-error")
                        Button("もう一度読み込む", action: retry)
                            .buttonStyle(.borderless)
                            .frame(minHeight: 44)
                    }
                } else {
                    ProgressView("気象庁の予報を読み込み中")
                }
            } header: {
                Text(area.areaName)
            }
        }
    }

    private func displayWave(_ wave: String) -> String {
        let ascii = wave.unicodeScalars.map { scalar -> String in
            switch scalar.value {
            case 0xFF10...0xFF19: return String(scalar.value - 0xFF10)
            case 0xFF0E: return "."
            default: return String(scalar)
            }
        }.joined()
        return ascii.replacingOccurrences(of: #"([0-9])\s*メートル"#, with: "$1\u{00A0}m",
                                          options: .regularExpression)
    }

    private func targetDate(_ date: Date) -> String {
        JMAWeatherForecast.targetDateLabel(date, comparedToTideDay: PaidPredictions.day(date))
    }

    private func popLabel(_ date: Date) -> String {
        let hour = PaidPredictions.calendar.component(.hour, from: date)
        return "\(targetDate(date)) \(hour)時〜"
    }
}

/// Best fishing window summary with tap-to-open details.
private struct BestFishingWindowLine: View {
    let window: BestFishingWindow
    let isToday: Bool

    @Environment(\.colorScheme) private var colorScheme
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Button {
                expanded.toggle()
            } label: {
                HStack(spacing: 6) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(window.headline(isToday: isToday))
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                            .foregroundStyle(colorScheme == .dark ? Color("DarkControlLabel") : Color.accentColor)
                        Text(window.shortReason)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(nil)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: expanded ? "chevron.down" : "chevron.right")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("best-fishing-window")

            if expanded {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(window.reasonLines, id: \.self) { line in
                        Text(line)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .accessibilityIdentifier("best-fishing-window-reason")
            }
        }
        .padding(.vertical, 2)
    }
}

/// The selected day's tide curve with high and low times, today's 現在 line, and separate current and wind summaries.
private struct TideDayChart: View {
    let table: TideTable
    let isToday: Bool
    let referenceMinute: Int
    var currentRows: [MSILCurrent.Reading] = []
    var currentLine: HomeCurrentLine? = nil
    var windBatch: HourlyWindBatch? = nil
    var isPro: Bool = false

    @ScaledMetric(relativeTo: .caption2) private var chartHeight: CGFloat = 190
    @State private var plotLeadingInset: CGFloat = 0
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private var nowHour: Double { Double(max(0, min(1439, referenceMinute))) / 60.0 }

    private var windSnapshots: [(hour: Int, wind: HourlyWind)] {
        guard isPro, let windBatch, !windBatch.isSample else { return [] }
        return [0, 6, 12, 18].compactMap { hour in
            windBatch.wind(for: table.day, hour: hour).map { (hour: hour, wind: $0) }
        }
    }

    var body: some View {
        let events = table.dailyHighLow(on: table.day)
        let nextTurn = isToday ? PaidPredictions.nextTurnToday(in: currentRows, day: table.day,
                                                              after: referenceMinute) : nil
        let winds = windSnapshots
        VStack(alignment: .leading, spacing: 4) {
            if isToday, let currentHeight = table.heightCm(at: referenceMinute) {
                let state = CatchConditions.tideState(in: table, day: table.day, minute: referenceMinute)
                let trendLabel = state.map { $0.trend == .rising ? "↑上げ" : "↓下げ" } ?? ""
                let displayText = trendLabel.isEmpty
                    ? "現在 \(Int(currentHeight.rounded()))cm"
                    : "現在 \(Int(currentHeight.rounded()))cm \(trendLabel)"
                Text(displayText)
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(TideCardColors.blueText)
                    .accessibilityLabel(displayText)
                    .accessibilityIdentifier("current-tide-level")
            }
            if let currentLine {
                currentLine
            }
            chart(events: events, winds: winds)
            if let nextTurn {
                HStack(spacing: 4) {
                    Image(systemName: "diamond.fill")
                        .foregroundStyle(Color.orange)
                        .accessibilityHidden(true)
                    Text("次の転流 \(displayHourMinute(nextTurn.time))")
                        .foregroundStyle(.primary)
                }
                .font(.caption2)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("chart-slack-legend")
            }
            if !winds.isEmpty {
                WrappingRow(spacing: 8) {
                    Text("風速（m/s）")
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("chart-wind-change")
                    ForEach(winds.indices, id: \.self) { index in
                        let snapshot = winds[index]
                        let speed = String(format: "%.1f", snapshot.wind.speedMs)
                        VStack(spacing: 1) {
                            Text("\(snapshot.hour)時")
                            Text(speed).foregroundStyle(.primary)
                        }
                        .foregroundStyle(.secondary)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(snapshot.hour)時、秒速 \(speed)メートル")
                    }
                }
                .font(.caption2.monospacedDigit())
                .padding(.top, nextTurn == nil ? 0 : 4)
            }
            if dynamicTypeSize.isAccessibilitySize {
                ForEach(events, id: \.minute) { event in
                    Text("\(event.kind == .high ? "満潮" : "干潮") \(clock(event.minute)) \(Int(event.heightCm.rounded()))cm")
                        .font(.subheadline.monospacedDigit())
                }
            }
        }
    }

    private func chart(events: [TideTable.Event], winds: [(hour: Int, wind: HourlyWind)]) -> some View {
        let readings = table.hourly.map { (minute: $0.minute, height: $0.heightCm) }
            + events.map { (minute: $0.minute, height: $0.heightCm) }
        let heights = readings.map { $0.height }
        let minValue = heights.min() ?? 0
        let maxValue = heights.max() ?? 100
        let span = max(20, maxValue - minValue)
        let yMin = minValue - span * 0.08
        let yMax = maxValue + span * 0.08
        let highest = readings.max { $0.height < $1.height }
        let lowest = readings.min { $0.height < $1.height }
        let extremes = [
            highest.map { "最高 \(spokenTide($0.minute, $0.height))" },
            lowest.map { "最低 \(spokenTide($0.minute, $0.height))" }
        ].compactMap { $0 }
        let turns = events.map { "\($0.kind == .high ? "満潮" : "干潮") \(spokenTide($0.minute, $0.heightCm))" }
            + winds.map { "風速 \($0.hour)時、秒速 \(String(format: "%.1f", $0.wind.speedMs))メートル" }
        let showsEventLabels = !dynamicTypeSize.isAccessibilitySize
        let highs = showsEventLabels ? events.filter { $0.kind == .high } : []
        let lows = showsEventLabels ? events.filter { $0.kind == .low } : []

        return VStack(spacing: 2) {
            if isToday || !highs.isEmpty {
                TideChartLabelBand(minutes: (isToday ? [Int(nowHour * 60)] : []) + highs.map(\.minute),
                                   nearestPlotAtBottom: true) {
                    if isToday {
                        Text("現在")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.white)
                            .fixedSize()
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.accentColor, in: Capsule())
                    }
                    eventLabels(highs)
                }
                .padding(.leading, plotLeadingInset)
            }
            tidePlot(events: events, yMin: yMin, yMax: yMax)
            if !lows.isEmpty {
                TideChartLabelBand(minutes: lows.map(\.minute), nearestPlotAtBottom: false) {
                    eventLabels(lows)
                }
                .padding(.leading, plotLeadingInset)
            }
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity)
        // Expose a single summary with the frame of the entire plot and its label bands.
        .accessibilityRepresentation {
            Text("1時間ごとの潮位曲線")
                .accessibilityValue((extremes + turns).joined(separator: "、"))
                .accessibilityIdentifier("tide-chart")
        }
    }

    private func tidePlot(events: [TideTable.Event], yMin: Double, yMax: Double) -> some View {
        Chart {
            ForEach(table.hourly, id: \.minute) { reading in
                AreaMark(x: .value("時刻", Double(reading.minute) / 60),
                         yStart: .value("基準", yMin),
                         yEnd: .value("潮位", reading.heightCm))
                    .foregroundStyle(Color.accentColor.opacity(0.12))
                    .interpolationMethod(.catmullRom)
                LineMark(x: .value("時刻", Double(reading.minute) / 60),
                         y: .value("潮位", reading.heightCm))
                    .foregroundStyle(Color.accentColor)
                    .interpolationMethod(.catmullRom)
            }
            ForEach(events, id: \.minute) { event in
                PointMark(x: .value("時刻", Double(event.minute) / 60),
                          y: .value("潮位", event.heightCm))
                    .foregroundStyle(event.kind == .high ? Color.blue : Color.teal)
            }
            if isToday {
                RuleMark(x: .value("現在", nowHour))
                    .foregroundStyle(Color.accentColor)
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 2]))
            }
        }
        .chartXScale(domain: 0...24, range: .plotDimension(padding: 0))
        .chartYScale(domain: yMin...yMax)
        .chartXAxis {
            AxisMarks(values: [0.0, 6, 12, 18, 24]) { value in
                AxisGridLine()
                AxisTick()
                AxisValueLabel {
                    if let hour = value.as(Double.self) {
                        Text("\(Int(hour))時").font(.caption2.monospacedDigit())
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { value in
                AxisGridLine()
                AxisTick()
                AxisValueLabel {
                    if let height = value.as(Double.self) {
                        Text("\(height.formatted(.number.precision(.fractionLength(0)))) cm")
                            .font(.caption2.monospacedDigit())
                    }
                }
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geometry in
                let leading = proxy.plotFrame.map { geometry[$0].minX } ?? 0
                Color.clear.onChange(of: leading, initial: true) { _, inset in
                    plotLeadingInset = inset
                }
            }
            .allowsHitTesting(false)
        }
        .frame(height: min(chartHeight - 32, 288))
    }

    private func eventLabels(_ events: [TideTable.Event]) -> some View {
        ForEach(events, id: \.minute) { event in
            let kind = event.kind == .high ? "満潮" : "干潮"
            Text("\(kind) \(clock(event.minute)) \(Int(event.heightCm.rounded()))cm")
                .font(.caption2.monospacedDigit())
                .foregroundStyle(event.kind == .high ? TideCardColors.blueText : Color.teal)
        }
    }

    private func clock(_ minute: Int) -> String {
        String(format: "%02d:%02d", minute / 60, minute % 60)
    }

    private func spokenTide(_ minute: Int, _ height: Double) -> String {
        "\(minute / 60)時\(minute % 60)分、\(Int(height.rounded()))センチ"
    }
}

private struct TideChartLabelBand: Layout {
    let minutes: [Int]
    let nearestPlotAtBottom: Bool

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? subviews.reduce(0) { $0 + $1.sizeThatFits(.unspecified).width }
        let height = frames(width: width, subviews: subviews).map(\.maxY).max() ?? 0
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, rect) in zip(subviews, frames(width: bounds.width, subviews: subviews)) {
            let y = nearestPlotAtBottom ? bounds.maxY - rect.maxY : bounds.minY + rect.minY
            view.place(at: CGPoint(x: bounds.minX + rect.minX, y: y), anchor: .topLeading,
                       proposal: ProposedViewSize(rect.size))
        }
    }

    private func frames(width: CGFloat, subviews: Subviews) -> [CGRect] {
        let sizes = subviews.map { $0.sizeThatFits(ProposedViewSize(width: width, height: nil)) }
        return TideChartLabelPlacement.frames(minutes: minutes, sizes: sizes, width: width)
    }
}

private struct CurrentSection: View {
    let batch: MSILCurrentClient.Batch?
    let issue: PredictionIssue?
    let now: Date
    @ObservedObject var subscriptions: Subscriptions
    let fishingSpot: MSILTide.Spot?
    let area: MSILCurrentArea?
    let sampleTide: TideTable?

    @Binding var chosenSpot: MSILCurrent.Location?
    @Binding var isOffline: Bool
    let countdown: PaidPredictions.CurrentCountdown?
    let retry: () -> Void

    var body: some View {
        let liveSpots = batch?.predictions.first?.points.map(\.location) ?? []
        let spots = liveSpots
        let spot = currentReferencePoint(chosenSpot, near: fishingSpot?.location,
                                         points: batch?.predictions.first?.points ?? [])
        let rows = spot.flatMap { location in
            batch.flatMap { try? MSILCurrent.timeStrip(for: location, predictions: $0.predictions) }
        } ?? []
        Section {
            if let spot, let batch, let current = PaidPredictions.currentHeadlineReading(in: rows, at: now) {
                DisclosureGroup {
                    if let countdown {
                        Text(countdown.text).accessibilityIdentifier("current-countdown")
                    }
                    ForEach(Array(rows.filter { $0.time >= current.time }.prefix(4)), id: \.time) { row in
                        HStack(spacing: 8) {
                        Text(displayHourMinute(row.time)).font(.subheadline.monospacedDigit())
                            Spacer()
                            currentReading(row.point)
                            if row.isSlack {
                                Text("潮止まり").font(.caption).foregroundStyle(.secondary)
                                    .accessibilityHidden(row.point.speedKt == 0)
                            }
                            if row.isTurn {
                                Text("転流").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 4)
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("current-reading")
                    }
                    Picker("基準点（\(area?.name ?? "潮流")）", selection: Binding(get: { spot }, set: { chosenSpot = $0 })) {
                        ForEach(spots, id: \.self) { location in
                            Text(coordinates(location)).tag(location)
                        }
                    }
                    .pickerStyle(.navigationLink)
                    .accessibilityIdentifier("current-reference-point")
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("潮流").font(.headline)
                        currentReading(current.point)
                            .font(.title.weight(.semibold).monospacedDigit())
                    }
                    .padding(.vertical, 8)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("current-detail")
                }
                if batch.isSample || issue != nil || isOffline {
                    Text("\(displayHourMinute(current.time)) 時点").font(.caption).foregroundStyle(.secondary)
                }
            }
            if fishingSpot != nil && area == nil {
                UnsupportedCurrentNotice()
            } else if let shownIssue = isOffline ? PredictionIssue.offline : issue {
                PredictionNotice(issue: shownIssue, topic: "潮流", savedAt: batch?.savedAt, retry: retry)
            } else if batch != nil && rows.isEmpty {
                PredictionNotice(issue: .empty, topic: "潮流", retry: retry)
            } else if (batch == nil || batch?.isSample == true) && fishingSpot != nil {
                ProgressView("潮流を読み込み中")
                    .accessibilityIdentifier("current-loading")
            } else if spot == nil || batch == nil {
                PredictionNotice(issue: .empty, topic: "潮流", retry: retry)
            }
            NavigationLink {
                CurrentMapScreen(subscriptions: subscriptions, referenceSpot: spot, fishingSpot: fishingSpot,
                                 sampleTide: sampleTide, isOffline: $isOffline)
            } label: {
                Label("潮流マップ", systemImage: "map")
                    .frame(minHeight: 44)
            }
            .accessibilityIdentifier("current-map")
        } header: {
            if let firstTime = rows.first?.time {
                Text("\(area?.name ?? "潮流")・\(displayDate(firstTime))（日本時間）")
            } else {
                Text(area?.name ?? "潮流")
            }
        }
    }

    private func currentReading(_ point: MSILCurrent.Point) -> some View {
        let isZero = point.speedKt == 0
        let knots = currentSpeedText(point.speedKt)
        return ViewThatFits(in: .horizontal) {
            HStack {
                if !isZero { currentDirectionIcon(point) }
                Text("\(knots) ノット")
            }
            .fixedSize(horizontal: true, vertical: false)
            VStack(alignment: .leading, spacing: 2) {
                if !isZero { currentDirectionIcon(point) }
                Text(knots).lineLimit(1).minimumScaleFactor(0.6)
                Text("ノット").font(.body)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(currentArrowLabel(point))
    }

    private func coordinates(_ location: MSILCurrent.Location) -> String {
        String(format: "北緯%.4f° 東経%.4f°", location.latitude, location.longitude)
    }

    private func displayDate(_ time: String) -> String {
        "\(time.prefix(4))/\(time.dropFirst(4).prefix(2))/\(time.dropFirst(6).prefix(2))"
    }
}

private func displayHourMinute(_ time: String) -> String {
    "\(time.dropFirst(8).prefix(2)):\(time.suffix(2))"
}

private func currentReferencePoint(_ chosen: MSILCurrent.Location?, near location: MSILCurrent.Location?,
                                   points: [MSILCurrent.Point]) -> MSILCurrent.Location? {
    if let chosen, points.contains(where: { $0.location == chosen }) { return chosen }
    return location.flatMap { MSILCurrent.nearestPoint(to: $0, in: points)?.location }
        ?? points.first?.location
}

private struct HomeCurrentLine: View {
    let point: MSILCurrent.Point
    let nextSlack: Date?

    var body: some View {
        let reading = "東京湾基準点の潮流 \(currentArrowLabel(point))"
        let slack = nextSlack.map { date in
            let hour = PaidPredictions.calendar.component(.hour, from: date)
            let minute = PaidPredictions.calendar.component(.minute, from: date)
            return String(format: "次の潮止まり %02d:%02d", hour, minute)
        }
        VStack(alignment: .leading, spacing: 2) {
            Text(reading)
            if let slack {
                Text(slack.replacingOccurrences(of: " ", with: "\u{00A0}"))
                    .foregroundStyle(TideCardColors.grayText)
            }
        }
        .font(.footnote.monospacedDigit())
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityLabel([reading, slack].compactMap { $0 }.joined(separator: "、"))
        .accessibilityIdentifier("home-current-line")
    }
}

private struct FishingSpotSections: View {
    let groups: [MSILTide.SpotGroup]
    let selectedID: String
    let favoriteIDs: Set<String>
    let select: (String) -> Void

    var body: some View {
        let favorites = groups.flatMap(\.spots).filter { favoriteIDs.contains($0.id) }
        if !favorites.isEmpty {
            Section("保存した釣り場") { ForEach(favorites, content: row) }
        }
        ForEach(groups, id: \.area) { group in
            Section(group.area) { ForEach(group.spots, content: row) }
        }
    }

    private func row(_ spot: MSILTide.Spot) -> some View {
        Button {
            select(spot.id)
        } label: {
            HStack {
                Text(spot.name)
                Spacer()
                if favoriteIDs.contains(spot.id) {
                    Image(systemName: "star.fill").accessibilityLabel("保存済み")
                }
                if spot.id == selectedID { Image(systemName: "checkmark") }
            }
            .frame(minHeight: 44)
        }
        .accessibilityAddTraits(spot.id == selectedID ? .isSelected : [])
    }
}

private struct FishingSpotPicker: View {
    let groups: [MSILTide.SpotGroup]
    let selectedID: String
    let favoriteIDs: Set<String>
    let select: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            FishingSpotSections(groups: groups, selectedID: selectedID, favoriteIDs: favoriteIDs) { id in
                select(id)
                dismiss()
            }
        }
        .navigationTitle("釣り場")
    }
}

private func jmaWeatherCredit() -> some View {
    VStack(alignment: .leading, spacing: 4) {
        Link(JMAWeatherClient.attributionLine, destination: JMAWeatherClient.forecastPageURL)
            .frame(minHeight: 44)
        Text("気象庁の予報・警報・注意報は\(JMAWeatherClient.termsName)に基づき加工せずに表示しています。")
    }
    .font(.footnote)
    .foregroundStyle(.secondary)
}

struct WindForecastInfo: View {
    let batch: HourlyWindBatch
    let day: String
    var foreground: Color = .secondary
    let identifier: String
    var onOpen: () -> Void = {}
    @State private var showsDetails = false

    var body: some View {
        Button {
            onOpen()
            showsDetails = true
        } label: {
            Label("\(batch.sourceName)の予報情報", systemImage: "info.circle")
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .font(.caption2)
        .foregroundStyle(foreground)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier(identifier)
        .sheet(isPresented: $showsDetails) {
            NavigationStack {
                ScrollView {
                    windCredit(for: batch, day: day, foreground: foreground)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                }
                .navigationTitle("予報情報")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    Button("閉じる") { showsDetails = false }
                }
            }
        }
    }
}

func windCredit(for batch: HourlyWindBatch, day: String, foreground: Color = .secondary) -> some View {
    let format = Date.FormatStyle(locale: Locale(identifier: "ja_JP"),
                                  timeZone: PaidPredictions.calendar.timeZone)
        .year().month().day().hour().minute()
    let hours = batch.liveTargetHours.map { " \($0)" } ?? ""
    let replay = batch.isReplay ? "記録した予報を表示中\n" : ""
    let target = "\(replay)\(batch.sourceName)・予報対象 \(day)\(hours)"
    let source = batch.fetchedAt.map { "\(target)\n\($0.formatted(format))取得（日本時間）" } ?? target
    return HStack(spacing: 8) {
        Link(source, destination: batch.sourceURL)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(minHeight: 44)
            .accessibilityIdentifier("wind-source-time")
        Link("法的情報", destination: batch.legalURL)
            .fixedSize(horizontal: true, vertical: false)
            .frame(minHeight: 44)
    }
    .buttonStyle(.borderless)
    .font(.caption2)
    .foregroundStyle(foreground)
}

struct TideSections: View {
    let table: TideTable
    let referenceMinute: Int
    let isSample: Bool
    let followingDay: TideTable?
    var includeHourlyGraph: Bool = true

    var body: some View {
        summary
        details
    }

    @ViewBuilder
    var summary: some View {
        let nextToday = table.nextTurn(on: table.day, after: referenceMinute)
        let nextTomorrow = followingDay.flatMap { $0.dailyHighLow(on: $0.day).first }
        let next = nextToday ?? nextTomorrow
        Section {
            if let turn = next {
                VStack(alignment: .leading, spacing: 8) {
                    Text((nextToday == nil ? "明日の" : "次の") + label(for: turn.kind))
                        .font(.headline)
                    Text(time(turn.minute))
                        .font(.system(.largeTitle, design: .rounded).weight(.bold).monospacedDigit())
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
                .padding(.vertical, 8)
            } else {
                Text("次の満潮・干潮がありません。潮位の推移を確認してください")
            }
        } header: {
            VStack(alignment: .leading, spacing: 4) {
                Text(table.spotName)
                    .font(.headline)
                if isSample { Text("仮のデータ") }
            }
        } footer: {
            tideAttribution(for: nextToday == nil && nextTomorrow != nil ? followingDay ?? table : table)
        }
    }

    @ViewBuilder
    var details: some View {
        Section {
            DisclosureGroup {
                if table.events.isEmpty {
                    Text("満潮・干潮がありません。潮位の推移を確認してください")
                }
                ForEach(table.dailyHighLow(on: table.day), id: \.minute) { event in
                    tideRow(label(for: event.kind) + " " + time(event.minute), height: event.heightCm)
                }
                Text(isSample ? "\(table.day) の \(time(referenceMinute)) 時点（日本時間）" : "\(table.day)（日本時間）")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                if includeHourlyGraph { tideAttribution(for: table) }
            } label: {
                Text("満潮・干潮").frame(minHeight: 44)
            }

            DisclosureGroup {
                if table.hourly.isEmpty {
                    Text("潮位がありません。満潮・干潮を確認してください")
                } else if includeHourlyGraph {
                    tideGraph
                }
                ForEach(table.hourly, id: \.minute) { reading in
                    tideRow(time(reading.minute), height: reading.heightCm)
                }
                if includeHourlyGraph { tideAttribution(for: table) }
            } label: {
                Text("1時間ごとの潮位").frame(minHeight: 44)
            }
        }
    }

    @ViewBuilder
    private func tideAttribution(for table: TideTable) -> some View {
        if !isSample {
            MSILPredictionCredit()
        }
    }

    @ViewBuilder
    private var tideGraph: some View {
        let high = table.hourly.max { $0.heightCm < $1.heightCm }
        let low = table.hourly.min { $0.heightCm < $1.heightCm }
        let summary = if let high, let low {
            "最高 \(high.heightCm.formatted()) センチ、\(time(high.minute))。最低 \(low.heightCm.formatted()) センチ、\(time(low.minute))"
        } else { "潮位のデータがありません" }
        VStack(alignment: .leading) {
            Chart(table.hourly, id: \.minute) { reading in
                LineMark(x: .value("時刻", Double(reading.minute) / 60),
                         y: .value("潮位", reading.heightCm))
                PointMark(x: .value("時刻", Double(reading.minute) / 60),
                          y: .value("潮位", reading.heightCm))
            }
            .frame(height: 145)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("1時間ごとの潮位グラフ")
            .accessibilityValue(summary)
            Text("↗ 上げ潮　↘ 下げ潮").font(.caption)
        }
    }

    private func tideRow(_ title: String, height: Double) -> some View {
        LabeledContent {
            Text(height, format: .number.locale(Locale(identifier: "ja_JP"))) + Text(" センチ")
        } label: {
            Text(title)
        }
        .monospacedDigit()
    }

    private func label(for kind: TideTable.Event.Kind) -> String {
        kind == .high ? "満潮" : "干潮"
    }

    private func time(_ minute: Int) -> String {
        String(format: "%02d:%02d", minute / 60, minute % 60)
    }
}

enum PredictionIssue {
    case offline, empty, upstream, relay, failed

    init(_ error: Error) {
        if case .emptyResponse? = error as? MSILCurrent.ValidationError {
            self = .empty
        } else if case .upstreamUnavailable? = error as? MSILCurrentClient.LoadError {
            self = .upstream
        } else if case .unsuccessfulResponse? = error as? MSILCurrentClient.LoadError {
            self = .relay
        } else if let error = error as? URLError,
           [.notConnectedToInternet, .networkConnectionLost, .dataNotAllowed].contains(error.code) {
            self = .offline
        } else if error is URLError {
            self = .relay
        } else {
            self = .failed
        }
    }

    func message(for topic: String) -> String {
        switch self {
        case .offline: "インターネットに接続できません。"
        case .empty: "\(topic)の予測がありません。"
        case .upstream: "提供元から\(topic)を取得できませんでした。"
        case .relay: "中継サーバーから\(topic)を受け取れませんでした。"
        case .failed: "\(topic)を取得できませんでした。"
        }
    }
}

/// One failure sentence, the age of the data still shown, and a retry.
struct PredictionNotice: View {
    let issue: PredictionIssue
    let topic: String
    var savedAt: Date? = nil
    let retry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if topic == "潮流" {
                Text(issue.message(for: topic))
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("current-error")
            } else {
                Text(issue.message(for: topic))
                    .foregroundStyle(.secondary)
            }
            if let savedAt {
                SavedPredictionAge(savedAt: savedAt)
            } else {
                Text("保存データなし").font(.footnote).foregroundStyle(.secondary)
            }
            Button("もう一度読み込む", action: retry)
                .buttonStyle(.borderless)
                .frame(minHeight: 44)
        }
    }
}

struct SavedPredictionAge: View {
    let savedAt: Date

    var body: some View {
        Text("保存：\(min(savedAt, .now), style: .relative)前")
            .environment(\.locale, Locale(identifier: "ja_JP"))
            .font(.footnote)
            .foregroundStyle(.secondary)
    }
}

struct UnsupportedCurrentNotice: View {
    static let message = "この釣り場は潮流の対象外です（東京湾のみ）。"

    var body: some View {
        Text(Self.message)
            .foregroundStyle(.secondary)
            .accessibilityIdentifier("current-unsupported")
    }
}

struct MSILPredictionCredit: View {
    var spacing: CGFloat = 4

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) {
            Text("出典：海上保安庁 海洋状況表示システム（海しる）API")
            Text("サービスの内容は、海上保安庁が保証したものではありません。")
            Text("航海には使用しないでください。")
        }
        .font(.footnote)
        .foregroundStyle(TideCardColors.grayText)
    }
}

func currentDirectionIcon(_ point: MSILCurrent.Point) -> some View {
    Image(systemName: point.speedKt == 0 ? "minus" : "arrow.up")
        .rotationEffect(.degrees(point.speedKt == 0 ? 0 : point.direction))
        .accessibilityHidden(true)
}

func currentArrowLabel(_ point: MSILCurrent.Point) -> String {
    let directions = ["北", "北北東", "北東", "東北東", "東", "東南東", "南東", "南南東",
                      "南", "南南西", "南西", "西南西", "西", "西北西", "北西", "北北西"]
    let index = Int((point.direction / 22.5).rounded()) % directions.count
    if point.speedKt == 0 { return "潮止まり・0 ノット" }
    let speed = currentSpeedText(point.speedKt)
    return "\(directions[index])へ \(speed) ノット"
}

private func currentSpeedText(_ knots: Double) -> String {
    if knots > 0 && knots < 0.01 { return "<0.01" }
    return knots.formatted(.number.precision(.fractionLength(2)).locale(Locale(identifier: "ja_JP")))
}
