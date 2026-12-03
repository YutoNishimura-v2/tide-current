import Foundation
import StoreKit
import SwiftUI
import TideDomain

enum Plan: Equatable {
    case free, pro

    func opensPaywall(from trigger: PaywallTrigger) -> Bool {
        self == .free && trigger.requestsAccess
    }
}

enum PaywallTrigger {
    case lockedMap, notificationToggle(Bool), hourlyWind

    var requestsAccess: Bool {
        switch self {
        case .lockedMap, .hourlyWind: return true
        case .notificationToggle(let enabled): return enabled
        }
    }
}

enum SubscriptionOption: String, CaseIterable, Identifiable {
    case yearly, monthly

    var id: String {
        switch self {
        case .monthly: return "io.github.yutonishimura-v2.tidecurrent.pro.monthly"
        case .yearly: return "io.github.yutonishimura-v2.tidecurrent.pro.yearly"
        }
    }

    var title: String { self == .yearly ? "年額" : "月額" }
    var previewPrice: Decimal { self == .yearly ? 3500 : 350 }
}

@MainActor
final class Subscriptions: ObservableObject {
    @Published private(set) var accessUntil: Date?
    @Published private(set) var loaded = false
    private var updates: Task<Void, Never>?
    private var expiration: Task<Void, Never>?
    private var revision = 0

    init() {
        if ScreenshotDemo.enabled {
            loaded = true
            return
        }
        updates = Task { [weak self] in
            for await update in Transaction.updates {
                guard let self, !Task.isCancelled else { return }
                guard case .verified(let transaction) = update,
                      Self.productIDs.contains(transaction.productID) else { continue }
                await self.refresh()
                await transaction.finish()
            }
        }
    }

    deinit {
        updates?.cancel()
        expiration?.cancel()
    }

    var plan: Plan { validUntil == nil ? .free : .pro }
    var validUntil: Date? {
        if ScreenshotDemo.enabled { return ScreenshotDemo.paywall ? nil : .distantFuture }
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-pro-preview") { return .distantFuture }
        #endif
        return accessUntil.flatMap { $0 > .now ? $0 : nil }
    }

    private static let productIDs = Set(SubscriptionOption.allCases.map(\.id))

    func refresh() async {
        guard !ScreenshotDemo.enabled else { return }
        revision += 1
        let request = revision
        var latest: Date?
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result,
                  Self.productIDs.contains(transaction.productID),
                  transaction.revocationDate == nil, !transaction.isUpgraded,
                  let expiry = transaction.expirationDate, expiry > .now else { continue }
            latest = max(latest ?? .distantPast, expiry)
        }
        guard request == revision, !Task.isCancelled else { return }
        accessUntil = latest
        loaded = true
        expiration?.cancel()
        expiration = nil
        if let latest {
            expiration = Task { [weak self] in
                do {
                    try await Task.sleep(for: .seconds(max(0, latest.timeIntervalSinceNow)))
                } catch {
                    return
                }
                await self?.refresh()
            }
        }
    }

    func buy(_ product: Product) async throws -> Product.PurchaseResult {
        let result = try await product.purchase()
        if case .success(let verification) = result {
            let transaction = try verification.payloadValue
            await refresh()
            await transaction.finish()
        }
        return result
    }

    func restore() async throws {
        try await AppStore.sync()
        await refresh()
    }
}

struct Paywall: View {
    @ObservedObject var subscriptions: Subscriptions
    let spot: MSILTide.Spot?
    @Environment(\.dismiss) private var dismiss
    @State private var referenceDate = ScreenshotDemo.referenceTime
    @State private var loadedWindow: BestFishingWindow?
    @State private var selection = SubscriptionOption.yearly
    @State private var products: [Product] = []
    @State private var annualTrial = false
    @State private var loading = !ScreenshotDemo.enabled
    @State private var busy = false
    @State private var message: String?

    private var selectedProduct: Product? { products.first { $0.id == selection.id } }
    private var tripSpot: MSILTide.Spot? { spot ?? PaidUpdates.spotGroups.first?.spots.first }
    private var tripDate: Date {
        let calendar = PaidPredictions.calendar
        let start = calendar.startOfDay(for: referenceDate)
        let weekday = calendar.component(.weekday, from: start)
        // The first Saturday at least two weeks out is inside the 30-day paid range.
        return start.addingTimeInterval(Double(14 + (7 - weekday) % 7) * 86_400)
    }
    private var trialShown: Bool {
        selection == .yearly && (ScreenshotDemo.enabled || (selectedProduct != nil && annualTrial))
    }

    private var purchaseDisabled: Bool {
        (!ScreenshotDemo.enabled && selectedProduct == nil) || busy || loading || subscriptions.plan == .pro
    }

    private var purchaseButtonTitle: String {
        switch selection {
        case .yearly:
            if trialShown { return "14日間無料で試す" }
            guard selectedProduct != nil || ScreenshotDemo.enabled else { return "年額プランで始める" }
            return "年額\(price(.yearly))で始める"
        case .monthly:
            guard selectedProduct != nil || ScreenshotDemo.enabled else { return "月額プランで始める" }
            return "月額\(price(.monthly))で始める"
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if let tripSpot, let example = loadedWindow {
                        let dateFormat = Date.FormatStyle(locale: Locale(identifier: "ja_JP"),
                                                          timeZone: PaidPredictions.calendar.timeZone)
                            .month(.wide).day().weekday(.abbreviated)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("釣行例　\(tripSpot.name)").font(.headline)
                            Text("\(tripDate.formatted(dateFormat))の狙い目 \(example.timeRangeText)")
                                .font(.subheadline.monospacedDigit())
                            Text(example.shortReason)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("paywall-trip-example")
                    } else {
                        Text("風と潮が合う釣れる時間帯を1画面で")
                            .font(.headline)
                            .accessibilityAddTraits(.isHeader)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("潮見表は30日先まで")
                            .accessibilityIdentifier("paywall-tide-benefit")
                        Text("釣り場ごとの毎時の風")
                            .accessibilityIdentifier("paywall-wind-benefit")
                    }
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
                }
                Section("契約期間と料金") {
                    Picker("契約期間", selection: $selection) {
                        ForEach(SubscriptionOption.allCases) { option in
                            Text(option.title + " " + price(option))
                                .accessibilityIdentifier("plan-\(option.rawValue)")
                                .tag(option)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                    if let annualSavings {
                        Text(annualSavings).font(.footnote).foregroundStyle(.secondary)
                    }
                    if selectedProduct != nil || ScreenshotDemo.enabled {
                        Text(trialShown
                             ? "対象の方は14日間無料。その後は\(price(selection))で毎年自動更新。"
                             : "\(price(selection))で\(selection == .yearly ? "毎年" : "毎月")自動更新されます。")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    if let message { Text(message).foregroundStyle(.secondary) }
                    if !ScreenshotDemo.enabled && !loading && products.count < SubscriptionOption.allCases.count {
                        Button("料金を再読み込み") { Task { await load() } }
                            .frame(minHeight: 44)
                            .disabled(busy)
                    }
                }
                Section {
                    Text("無料：東京湾20地点の7日先までの潮見表・今日の潮流（1時間ごと）・釣果記録")
                    Label("東京湾の毎時潮流は30日先まで", systemImage: "calendar")
                    Label("風の予報は Apple Weather", systemImage: "wind")
                    Label("東京湾20地点限定の潮流マップと転流・潮止まり通知", systemImage: "map")
                    Label("伊勢湾・瀬戸内海・九州・沖縄の追加40地点の潮汐", systemImage: "water.waves")
                    Label("釣果の集計とCSV書き出し", systemImage: "chart.bar")
                } header: {
                    Text("無料と有料でできること")
                }
                Section {
                    CurrentMapPreview()
                }
                Section {
                    Button("購入を復元") { Task { await restore() } }
                        .frame(minHeight: 44)
                        .disabled(busy || ScreenshotDemo.enabled)
                    Link("利用規約", destination: LegalLinks.terms)
                    Link("Apple標準使用許諾契約", destination: LegalLinks.appleEULA)
                    Link("プライバシーポリシー", destination: LegalLinks.privacy)
                }
            }
            .safeAreaInset(edge: .bottom) {
                purchaseButton
            }
            .navigationTitle("有料プラン")
            .toolbar { Button("閉じる") { dismiss() } }
            .task { if !ScreenshotDemo.enabled { await load() } }
            .task(id: "\(tripSpot?.id ?? "")-\(PaidPredictions.day(tripDate))") { await loadTripExample() }
        }
    }

    private func loadTripExample() async {
        loadedWindow = nil
        guard let spot = tripSpot else { return }
        let day = PaidPredictions.day(tripDate)
        let tables = try? await MSILTideClient().predictions(for: spot, day: day, includeFollowingDay: false)
        guard !Task.isCancelled else { return }
        loadedWindow = BestFishingWindow.evaluate(day: day, tideTable: tables?.first,
                                                  currentRows: [], windBatch: nil, isPro: false)
    }

    private var purchaseButton: some View {
        Button {
            Task { await purchase() }
        } label: {
            HStack(spacing: 8) {
                if loading || busy {
                    ProgressView()
                        .tint(.white)
                    Text(loading ? "料金を読み込み中" : "処理中")
                } else {
                    Text(purchaseButtonTitle)
                }
            }
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(
                Color.accentColor.opacity(selectedProduct == nil && !ScreenshotDemo.enabled && !loading ? 0.45 : 1),
                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
            )
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("purchase-plan")
        .disabled(purchaseDisabled)
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(.bar)
    }

    private func price(_ option: SubscriptionOption) -> String {
        guard let product = products.first(where: { $0.id == option.id }) else {
            if ScreenshotDemo.enabled {
                return option.previewPrice.formatted(.currency(code: "JPY").locale(Locale(identifier: "ja_JP")))
            }
            return loading ? "取得中" : "取得できません"
        }
        return product.displayPrice
    }

    private var annualSavings: String? {
        if ScreenshotDemo.enabled {
            let equivalent = (SubscriptionOption.yearly.previewPrice / 12)
                .formatted(.currency(code: "JPY").locale(Locale(identifier: "ja_JP")))
            return savingsSummary(
                yearlyPrice: SubscriptionOption.yearly.previewPrice,
                monthlyPrice: SubscriptionOption.monthly.previewPrice,
                equivalent: equivalent
            )
        }
        guard let yearly = products.first(where: { $0.id == SubscriptionOption.yearly.id }),
              let monthly = products.first(where: { $0.id == SubscriptionOption.monthly.id }),
              yearly.price < monthly.price * 12 else { return nil }
        let equivalent = (yearly.price / 12).formatted(yearly.priceFormatStyle)
        return savingsSummary(yearlyPrice: yearly.price, monthlyPrice: monthly.price, equivalent: equivalent)
    }

    private func savingsSummary(yearlyPrice: Decimal, monthlyPrice: Decimal, equivalent: String) -> String {
        let fullYear = monthlyPrice * 12
        let rate = fullYear > 0 ? NSDecimalNumber(decimal: (fullYear - yearlyPrice) * 100 / fullYear).doubleValue : 0
        let percent = Int(rate.rounded())
        if percent > 0 {
            return "年額は月あたり約\(equivalent)（月額12回分より約\(percent)%お得）"
        }
        return "年額は月あたり約\(equivalent)（月額プランよりお得）"
    }

    @MainActor
    private func load() async {
        loading = true
        defer { loading = false }
        message = nil
        do {
            let fetched = try await Product.products(for: SubscriptionOption.allCases.map(\.id))
            if let subscription = fetched.first(where: { $0.id == SubscriptionOption.yearly.id })?.subscription,
               let offer = subscription.introductoryOffer, offer.paymentMode == .freeTrial {
                let period = offer.period
                let total = period.value * offer.periodCount
                annualTrial = ((period.unit == .day && total == 14) || (period.unit == .week && total == 2))
                    ? await subscription.isEligibleForIntroOffer : false
            } else {
                annualTrial = false
            }
            products = fetched
            if fetched.isEmpty { message = "料金を取得できませんでした" }
        } catch {
            if !Task.isCancelled { message = "料金を取得できませんでした" }
        }
    }

    @MainActor
    private func purchase() async {
        guard let product = selectedProduct, !busy else { return }
        busy = true
        message = nil
        defer { busy = false }
        do {
            switch try await subscriptions.buy(product) {
            case .success:
                if subscriptions.plan == .pro { dismiss() }
                else { message = "購入を確認できませんでした" }
            case .pending: message = "購入の承認を待っています"
            case .userCancelled: break
            @unknown default: message = "購入結果を確認できませんでした"
            }
        } catch {
            message = "購入を完了できませんでした"
        }
    }

    @MainActor
    private func restore() async {
        guard !busy else { return }
        busy = true
        message = nil
        defer { busy = false }
        do {
            try await subscriptions.restore()
            if subscriptions.plan == .pro { dismiss() }
            else { message = "有効な購入が見つかりませんでした" }
        } catch {
            message = "購入を復元できませんでした"
        }
    }
}
