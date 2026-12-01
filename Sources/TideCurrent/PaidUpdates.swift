import BackgroundTasks
import OSLog
import SwiftUI
import TideDomain
import UIKit
import UserNotifications
import WidgetKit

@MainActor
final class PaidUpdates: ObservableObject {
    static let refreshID = "io.github.yutonishimura-v2.tidecurrent.predictions"
    static let selectedSpotKey = "tideSpotID"

    static let spotGroups = loadSpots("tokyo-bay-fishing-spots")
    static let proSpotGroups = loadSpots("pro-fishing-spots")
    private static let tokyoBaySpotIDs = Set(spotGroups.flatMap(\.spots).map(\.id))

    static func currentArea(for spot: MSILTide.Spot) -> MSILCurrentArea? {
        // The fishing catalog includes shore locations outside the water forecast grid.
        tokyoBaySpotIDs.contains(spot.id) ? .tokyoBay : nil
    }

    private static func loadSpots(_ resource: String) -> [MSILTide.SpotGroup] {
        guard let url = Bundle.main.url(forResource: resource, withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([MSILTide.SpotGroup].self, from: data)) ?? []
    }

    @Published private(set) var savedIDs = Set(UserDefaults.standard.stringArray(forKey: "currentAlertSpots") ?? [])
    @Published private(set) var notificationMessage: String?

    private let center = UNUserNotificationCenter.current()
    private let logger = Logger(subsystem: "TideCurrent", category: "PaidUpdates")
    private var applyTask: Task<Bool, Never>?
    private var needsApply = false

    private var spots: [MSILTide.Spot] { (Self.spotGroups + Self.proSpotGroups).flatMap(\.spots) }
    private var selectedSpot: MSILTide.Spot? {
        guard let selected = UserDefaults.standard.string(forKey: Self.selectedSpotKey),
              !selected.isEmpty else { return nil }
        return spots.first { $0.id == selected }
    }

    func scheduleBackgroundRefresh() {
        let scheduler = BGTaskScheduler.shared
        Task {
            let identifier = Self.refreshID
            guard !(await scheduler.pendingTaskRequests()).contains(where: { $0.identifier == identifier }) else {
                return
            }
            let request = BGAppRefreshTaskRequest(identifier: identifier)
            request.earliestBeginDate = .now.addingTimeInterval(3600)
            do {
                try scheduler.submit(request)
            } catch {
                logger.error("Background refresh request failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    func setAlerts(_ enabled: Bool, for spot: MSILTide.Spot, subscriptions: Subscriptions) async {
        if enabled {
            guard subscriptions.plan == .pro else { return }
            guard Self.currentArea(for: spot) != nil else {
                notificationMessage = UnsupportedCurrentNotice.message
                return
            }
            do {
                guard try await center.requestAuthorization(options: [.alert, .sound]) else {
                    notificationMessage = "設定で通知を許可してください"
                    return
                }
            } catch {
                notificationMessage = "通知の許可を確認できませんでした"
                return
            }
            guard subscriptions.plan == .pro else { return }
            savedIDs.insert(spot.id)
        } else {
            savedIDs.remove(spot.id)
        }
        UserDefaults.standard.set(savedIDs.sorted(), forKey: "currentAlertSpots")
        _ = await reconcile(subscriptions: subscriptions)
        if enabled { scheduleBackgroundRefresh() }
    }

    func refresh(subscriptions: Subscriptions) async -> Bool {
        guard subscriptions.loaded, !Task.isCancelled else { return false }
        let applied = await reconcile(subscriptions: subscriptions)
        guard !Task.isCancelled, subscriptions.plan == .pro else { return applied }
        let now = Date.now
        let today = PaidPredictions.day(now)
        let tomorrow = PaidPredictions.day(now.addingTimeInterval(86_400))
        let client = MSILCurrentClient()
        let relevant = relevantSpots
        let bySpot = currentAreas(for: relevant)
        async let tides = fetchTides(for: selectedSpot, day: today)
        var currentsLoaded = true
        var fetched: Set<String> = []
        for area in bySpot.values.sorted(by: { $0.id < $1.id }) where fetched.insert(area.id).inserted {
            guard !Task.isCancelled, subscriptions.plan == .pro else { return false }
            async let current = try? client.hourly(in: area, day: today)
            async let next = try? client.hourly(in: area, day: tomorrow)
            let (first, second) = await (current, next)
            currentsLoaded = currentsLoaded && first != nil && second != nil
        }
        let tideLoaded = await tides
        guard !Task.isCancelled else { return false }
        let updated = await reconcile(subscriptions: subscriptions)
        return updated && currentsLoaded && tideLoaded
    }

    private func fetchTides(for spot: MSILTide.Spot?, day: String) async -> Bool {
        guard let spot else { return false }
        return (try? await MSILTideClient().predictions(for: spot, day: day)) != nil
    }

    // Only one writer updates pending requests and the shared widget file.
    func reconcile(subscriptions: Subscriptions) async -> Bool {
        needsApply = true
        if let applyTask { return await applyTask.value }
        let task = Task {
            var success = false
            while needsApply {
                needsApply = false
                success = await applyCachedPredictions(subscriptions: subscriptions)
            }
            applyTask = nil
            return success
        }
        applyTask = task
        return await task.value
    }

    private func applyCachedPredictions(subscriptions: Subscriptions) async -> Bool {
        let now = Date.now
        let today = PaidPredictions.day(now)
        let relevant = subscriptions.plan == .pro ? relevantSpots : []
        let bySpot = currentAreas(for: relevant)
        var byArea: [String: [MSILCurrent.Prediction]] = [:]
        for area in bySpot.values where byArea[area.id] == nil {
            byArea[area.id] = await cachedCurrents(around: now, area: area)
        }
        func events(for spot: MSILTide.Spot) -> [PaidPredictions.CurrentEvent] {
            guard let area = bySpot[spot.id], let predictions = byArea[area.id] else { return [] }
            return PaidPredictions.events(for: spot, predictions: predictions)
        }
        let settings = await center.notificationSettings()
        let allowed = [.authorized, .provisional, .ephemeral].contains(settings.authorizationStatus)
        let pending = await center.pendingNotificationRequests()
        let expiry = subscriptions.validUntil
        let alerts = expiry != nil && allowed
            ? relevant.filter { savedIDs.contains($0.id) }.flatMap { events(for: $0) }
            : []
        let ours = pending.filter { $0.identifier.hasPrefix(PaidPredictions.notificationPrefix) }
        let desired = PaidPredictions.notificationPlan(
            alerts, now: .now, expires: expiry ?? now, otherPending: pending.count - ours.count
        )
        let notificationsSaved = await applyNotifications(desired, existing: ours)
        if !notificationsSaved {
            notificationMessage = "通知を予約できませんでした"
        } else if expiry != nil && !savedIDs.isEmpty {
            notificationMessage = !allowed ? "設定で通知を許可してください" :
                (relevant.contains { spot in
                    savedIDs.contains(spot.id) && bySpot[spot.id].map { byArea[$0.id]?.isEmpty != false } == true
                } ? "潮流予測を取得すると通知を予約します" : nil)
        } else {
            notificationMessage = nil
        }

        let data = subscriptions.validUntil.flatMap { expiry in
            selectedSpot.map { spot in
                let todayWind = JMAWeatherArea.area(for: spot.id).flatMap {
                    JMAWeatherClient().cachedSnapshot(for: $0, now: now)?.forecast.todayWind
                }
                return PaidPredictions.WidgetData(spotName: spot.name, expires: expiry,
                    tables: MSILTideClient().cachedPredictions(for: spot, day: today),
                    events: events(for: spot), currentSupported: Self.currentArea(for: spot) != nil,
                    todayWind: todayWind)
            }
        }
        let widgetSaved = publishWidget(data)
        return notificationsSaved && widgetSaved
    }

    private var relevantSpots: [MSILTide.Spot] {
        let selectedID = selectedSpot?.id
        return spots.filter { $0.id == selectedID || savedIDs.contains($0.id) }
    }

    private func currentAreas(for spots: [MSILTide.Spot]) -> [String: MSILCurrentArea] {
        Dictionary(uniqueKeysWithValues: spots.compactMap { spot in
            Self.currentArea(for: spot).map { (spot.id, $0) }
        })
    }

    private func cachedCurrents(around date: Date, area: MSILCurrentArea) async -> [MSILCurrent.Prediction] {
        let client = MSILCurrentClient()
        async let previous = client.cachedHourly(in: area, day: PaidPredictions.day(date.addingTimeInterval(-86_400)))
        async let today = client.cachedHourly(in: area, day: PaidPredictions.day(date))
        async let tomorrow = client.cachedHourly(in: area, day: PaidPredictions.day(date.addingTimeInterval(86_400)))
        let (earlier, current, following) = await (previous, today, tomorrow)
        return earlier + current + following
    }

    private func applyNotifications(
        _ desired: [PaidPredictions.CurrentEvent], existing: [UNNotificationRequest]
    ) async -> Bool {
        let keep = Set(desired.map(\.id))
        let obsolete = existing.filter { !keep.contains($0.identifier) }
        if !obsolete.isEmpty { center.removePendingNotificationRequests(withIdentifiers: obsolete.map(\.identifier)) }

        let remaining = await center.pendingNotificationRequests()
        let previous = Dictionary(remaining.map { ($0.identifier, $0) }, uniquingKeysWith: { first, _ in first })
        var available = max(0, PaidPredictions.pendingLimit - remaining.count)
        var success = true
        for event in desired where event.notificationDate > .now {
            let existing = previous[event.id]
            if existing?.content.title == event.title,
               (existing?.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate() == event.notificationDate {
                continue
            }
            let isNew = existing == nil
            if isNew && available == 0 {
                success = false
                continue
            }
            let content = UNMutableNotificationContent()
            content.title = event.title
            let time = event.date.formatted(Date.FormatStyle(date: .omitted, time: .shortened,
                locale: Locale(identifier: "ja_JP"), timeZone: PaidPredictions.calendar.timeZone))
            content.body = "\(event.spotName) \(time)ごろ（日本時間）"
            content.sound = .default
            let components = PaidPredictions.calendar.dateComponents(
                [.calendar, .timeZone, .year, .month, .day, .hour, .minute, .second], from: event.notificationDate
            )
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            do {
                try await center.add(UNNotificationRequest(identifier: event.id, content: content, trigger: trigger))
                if isNew { available -= 1 }
            } catch {
                success = false
                logger.error("Local notification scheduling failed: \(error.localizedDescription, privacy: .public)")
            }
        }
        return success
    }

    private func publishWidget(_ data: PaidPredictions.WidgetData?) -> Bool {
        do {
            guard let url = PaidPredictions.WidgetData.file else {
                logger.error("The widget App Group is unavailable")
                return false
            }
            let encoder = JSONEncoder()
            encoder.outputFormatting = .sortedKeys
            let payload = try encoder.encode(data)
            if (try? Data(contentsOf: url)) != payload {
                try payload.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
                WidgetCenter.shared.reloadTimelines(ofKind: PaidPredictions.WidgetData.kind)
            }
            return true
        } catch {
            logger.error("Widget data could not be written: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }
}

@MainActor
final class PaidAppDelegate: NSObject, UIApplicationDelegate {
    let subscriptions = Subscriptions()
    let paidUpdates = PaidUpdates()

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        guard !ScreenshotDemo.enabled else { return true }
        let registered = BGTaskScheduler.shared.register(forTaskWithIdentifier: PaidUpdates.refreshID, using: nil) {
            [weak self] task in
            guard let refreshTask = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            Task { @MainActor [weak self] in
                guard let self else {
                    refreshTask.setTaskCompleted(success: false)
                    return
                }
                self.handle(refreshTask)
            }
        }
        if !registered {
            Logger(subsystem: "TideCurrent", category: "PaidUpdates").error("Background refresh registration failed")
        }
        return true
    }

    private func handle(_ task: BGAppRefreshTask) {
        var finished = false
        func complete(_ success: Bool) {
            guard !finished else { return }
            finished = true
            task.expirationHandler = nil
            task.setTaskCompleted(success: success)
        }

        let work = Task {
            await subscriptions.refresh()
            guard !Task.isCancelled else { return }
            if subscriptions.plan == .pro { paidUpdates.scheduleBackgroundRefresh() }
            let completed = await paidUpdates.refresh(subscriptions: subscriptions)
            complete(completed && !Task.isCancelled)
        }
        task.expirationHandler = {
            work.cancel()
            Task { @MainActor in complete(false) }
        }
    }
}
