import CoreTransferable
import SwiftData
import SwiftUI
import TideDomain
import UniformTypeIdentifiers
import UIKit

struct CatchLogView: View {
    let table: TideTable?
    @ObservedObject var subscriptions: Subscriptions
    let preferredSpot: MSILTide.Spot?
    let preferredSpotTables: [TideTable]

    @Environment(\.colorScheme) private var colorScheme
    @Query(sort: \CatchRecord.date, order: .reverse) private var catches: [CatchRecord]
    @State private var adding = false
    @State private var showsUpgrade = false
    @State private var exporting = false
    @State private var exportDocument: CatchCSVDocument?
    @State private var exportFailed = false
    @State private var savedCatchID: PersistentIdentifier?

    private var visibleSavedCatchID: PersistentIdentifier? {
        guard !adding, let savedCatchID,
              catches.contains(where: { $0.persistentModelID == savedCatchID }) else { return nil }
        return savedCatchID
    }

    var body: some View {
        ScrollViewReader { proxy in
            catchList(proxy)
        }
    }

    private func catchList(_ proxy: ScrollViewProxy) -> some View {
        let highlightedID = visibleSavedCatchID
        return List {
            catchPatternSection
            if subscriptions.plan == .pro {
                statisticsSection
                Button {
                    guard subscriptions.plan == .pro else { return }
                    let formatter = ISO8601DateFormatter()
                    formatter.timeZone = PaidPredictions.calendar.timeZone
                    exportDocument = CatchCSVDocument(data: PersonalCatches.csv(rows: catches) {
                        csvFields($0, dateFormatter: formatter)
                    })
                    exporting = true
                } label: {
                    Label("CSVを書き出す", systemImage: "square.and.arrow.up").frame(minHeight: 44)
                        .foregroundStyle(colorScheme == .dark ? Color("DarkControlLabel") : Color.accentColor)
                }
            } else if subscriptions.loaded {
                Section("釣果統計") {
                    Text("表示例：上げ潮で 6 匹").font(.headline)
                    Button("有料プランで釣果統計・CSVを見る") { showsUpgrade = true }
                        .frame(minHeight: 44)
                }
            }
            if catches.isEmpty {
                Text("釣果はまだありません。最初の釣果を記録してください")
                    .foregroundStyle(.secondary)
                Button("最初の釣果を記録する") { adding = true }.frame(minHeight: 44)
            }
            ForEach(catches) { record in
                let isNew = highlightedID == record.persistentModelID
                catchRow(record, isNew: isNew)
                    .listRowBackground(isNew ? Color.accentColor.opacity(0.15) : nil)
                    .id(record.persistentModelID)
            }
        }
        .navigationTitle("釣果記録")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("記録する") { adding = true }
                    .accessibilityIdentifier("catch-entry")
            }
        }
        .sheet(isPresented: $adding) {
            CatchEntryView(table: table, subscriptions: subscriptions, preferredSpot: preferredSpot,
                           preferredSpotTables: preferredSpotTables) { id in
                savedCatchID = id
            }
        }
        .task(id: highlightedID) {
            guard let highlightedID else { return }
            proxy.scrollTo(highlightedID, anchor: .center)
            do {
                try await Task.sleep(for: .seconds(5))
                if !Task.isCancelled, savedCatchID == highlightedID { savedCatchID = nil }
            } catch {
                return
            }
        }
        .sheet(isPresented: $showsUpgrade) {
            Paywall(subscriptions: subscriptions, spot: preferredSpot)
        }
        .fileExporter(isPresented: $exporting, document: exportDocument,
                      contentType: .commaSeparatedText, defaultFilename: "釣果記録") { result in
            exportDocument = nil
            if case .failure = result { exportFailed = true }
        }
        .onChange(of: subscriptions.plan) { _, plan in
            if plan != .pro {
                exporting = false
                exportDocument = nil
            }
        }
        .alert("CSVを書き出せません。もう一度書き出してください", isPresented: $exportFailed) {
            Button("閉じる", role: .cancel) {}
        }
    }

    private func catchRow(_ record: CatchRecord, tideLabel: String? = nil, isNew: Bool = false) -> some View {
        NavigationLink {
            CatchDetailView(record: record)
        } label: {
            LabeledContent {
                Text(record.size, format: .number.precision(.fractionLength(0...1))) + Text(" cm")
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(record.species)
                    if isNew {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Image(systemName: "checkmark").accessibilityHidden(true)
                            Text("保存しました")
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(colorScheme == .dark ? Color("DarkControlLabel") : Color.accentColor)
                    }
                    Text("\(record.date.formatted(tripDateFormat)) ・ \(record.spotName)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if let tideLabel {
                        Text(tideLabel)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .frame(minHeight: 44)
        }
        .accessibilityIdentifier("catch-log-row")
    }

    private var tripDateFormat: Date.FormatStyle {
        .init(date: .abbreviated, time: .shortened, locale: Locale(identifier: "ja_JP"),
              calendar: PaidPredictions.calendar, timeZone: PaidPredictions.calendar.timeZone)
    }

    @ViewBuilder private var catchPatternSection: some View {
        let records = catches
        let inputs = records.map {
            PersonalCatches.CatchPatternInput(
                date: $0.date,
                location: $0.location,
                tideTrend: $0.tideTrend,
                nextTurnMinute: $0.nextTurnMinute,
                currentSpeed: $0.currentSpeed
            )
        }
        Section("よく釣れた潮と時間帯") {
            if let summary = PersonalCatches.summarize(inputs) {
                NavigationLink {
                    List {
                        ForEach(summary.matchingIndices, id: \.self) { index in
                            let record = records[index]
                            Section {
                                catchRow(record, tideLabel: inputs[index].tideLabel)
                                NavigationLink("この釣り場の潮見表") {
                                    CatchTideTableView(record: record)
                                }
                                .frame(minHeight: 44)
                                .accessibilityIdentifier("catch-pattern-tide-link")
                            }
                        }
                    }
                    .navigationTitle("一致した釣果")
                    .accessibilityIdentifier("catch-pattern-matches")
                } label: {
                    HStack(alignment: .firstTextBaseline) {
                        Text(summary.headline).font(.headline)
                        Spacer()
                        Text(summary.countText)
                            .font(.title3.weight(.semibold).monospacedDigit())
                    }
                    .frame(minHeight: 44)
                }
                .accessibilityIdentifier("catch-pattern-summary")
            } else {
                Text("2件以上記録すると、よく釣れた潮回りと時間帯が表示されます")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("catch-pattern-empty")
            }
        }
    }

    @ViewBuilder private var statisticsSection: some View {
        let stats = catches.reduce(into: PersonalCatches.Statistics()) { result, record in
            result.add(count: record.count, trend: record.tideTrend,
                       sampleTide: record.isSampleTide != false, knots: record.currentSpeed,
                       sample: record.isSampleCurrent)
        }
        let headline = stats.topTides.map(\.label).joined(separator: "・")
        if stats.tide.isEmpty && stats.speed.isEmpty {
            Section("釣果統計") {
                Text(catches.isEmpty ? "集計する釣果がありません。釣果を記録してください"
                     : "集計できる海況がありません。予測のある地点と時刻で記録してください")
            }
        } else {
            DisclosureGroup {
                if stats.tide.isEmpty {
                    Text("潮汐の記録がありません。潮汐予測のある釣果を記録してください")
                } else {
                    ForEach(CatchConditions.Trend.allCases, id: \.self) { stage in
                        LabeledContent(stage == .rising ? "↗ 上げ潮" : "↘ 下げ潮",
                                       value: "\(stats.tide[stage, default: 0]) 匹")
                    }
                }
                if stats.speed.isEmpty {
                    Text("潮流の記録がありません。潮流予測のある釣果を記録してください")
                } else {
                    ForEach(CurrentMapDay.SpeedStep.allCases, id: \.self) { step in
                        LabeledContent("\(step.label) ノット", value: "\(stats.speed[step, default: 0]) 匹")
                    }
                }
            } label: {
                Text(headline.isEmpty ? "流速別の釣果" : "よく釣れた潮　\(headline)")
                    .frame(minHeight: 44)
            }
        }
    }

    private func csvFields(_ record: CatchRecord, dateFormatter: ISO8601DateFormatter) -> [PersonalCatches.Field] {
        func time(_ minute: Int?) -> String {
            guard let minute else { return "" }
            return String(format: "%02d:%02d", minute / 60, minute % 60)
        }
        return [
            .text(dateFormatter.string(from: record.date)), .text(record.spotName),
            .number(String(record.latitude)), .number(String(record.longitude)), .text(record.species),
            .number(String(record.size)), .number(String(record.count)), .text(record.note),
            .text(record.tideStation ?? ""),
            .text(record.tideTrend.flatMap { CatchConditions.Trend(rawValue: $0)?.label } ?? ""),
            .text(record.nextTurnKind.map { $0 == "high" ? "満潮" : "干潮" } ?? ""),
            .text(time(record.nextTurnMinute)), .text(time(record.currentHour.map { $0 * 60 })),
            .number(record.currentSpeed.map { String($0) } ?? ""),
            .number(record.currentDirection.map { String($0) } ?? ""),
            .text(record.currentSpeed == nil ? "" : (record.isSampleCurrent ? "仮のデータ" : "予測")),
            .text(record.tideTrend == nil ? "" : (record.isSampleTide == false ? "予測" : "仮のデータ"))
        ]
    }
}

private struct CatchTideTableView: View {
    let record: CatchRecord
    @State private var table: TideTable?
    @State private var issue: PredictionIssue?
    @State private var retry = 0

    private var day: String { PaidPredictions.day(record.date) }

    var body: some View {
        List {
            Text("\(record.spotName) ・ \(day)")
            if let table {
                TideSections(table: table, referenceMinute: 0, isSample: false, followingDay: nil)
            } else if let issue {
                PredictionNotice(issue: issue, topic: "潮見表", savedAt: nil) { retry += 1 }
            } else {
                ProgressView("潮見表を読み込み中")
            }
        }
        .navigationTitle("潮見表")
        .accessibilityIdentifier("catch-pattern-tide-table")
        .task(id: retry) {
            issue = nil
            do {
                let tables = try await MSILTideClient().predictions(
                    near: record.location, day: day, includeFollowingDay: false
                )
                try Task.checkCancellation()
                table = tables.first
                if table == nil { issue = .empty }
            } catch {
                guard !Task.isCancelled else { return }
                issue = PredictionIssue(error)
            }
        }
    }
}

private struct CatchCSVDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.commaSeparatedText]
    let data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.data = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

private struct CatchDetailView: View {
    let record: CatchRecord
    @State private var includeApproximateSpot = false
    @State private var image: UIImage?

    var body: some View {
        List {
            Section("釣果") {
                LabeledContent("日時（日本時間）", value: catchDate)
                LabeledContent("サイズ", value: sizeText)
                LabeledContent("匹数", value: record.count.formatted())
                LabeledContent(record.spotName, value: coordinateText(record.location, precision: 4))
                if !record.note.isEmpty { Text(record.note) }
                if let photo = record.photo, let image = UIImage(data: photo) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .accessibilityLabel("釣果の写真")
                }
            }
            Section("釣った時刻の海況") {
                if record.tideTrend == nil {
                    Text("潮汐がありません。潮見表で釣った日を確認してください")
                } else {
                    LabeledContent("潮汐", value: tideText)
                }
                if let station = record.tideStation { Text(station).font(.footnote) }
                if record.currentSpeed == nil {
                    Text("潮流がありません。潮流マップで釣った時刻を確認してください")
                } else {
                    LabeledContent("潮流", value: currentText)
                }
                if record.currentSpeed != nil {
                    Text("出典：海上保安庁 海洋状況表示システム（海しる）").font(.footnote)
                }
            }
            Section("共有画像") {
                Toggle("約1 km単位の釣り場を載せる", isOn: $includeApproximateSpot)
                if let image, let png = image.pngData() {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .accessibilityLabel("共有画像のプレビュー")
                    ShareLink(item: CatchShareImage(png: png),
                              preview: SharePreview("釣果記録", image: Image(uiImage: image))) {
                        Label("画像を共有", systemImage: "square.and.arrow.up").frame(minHeight: 44)
                    }
                } else {
                    Text("共有画像を作れません。釣り場の表示を切り替えてください")
                }
            }
        }
        .navigationTitle(record.species)
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: includeApproximateSpot, initial: true) { _, _ in renderShareCard() }
    }

    private var catchDate: String {
        record.date.formatted(
            Date.FormatStyle(date: .numeric, time: .shortened, locale: Locale(identifier: "ja_JP"),
                             calendar: CatchEntryView.calendar, timeZone: CatchEntryView.calendar.timeZone)
        )
    }

    private var sizeText: String {
        record.size.formatted(.number.precision(.fractionLength(0...1))) + " cm"
    }

    private var tideText: String {
        guard let trend = record.tideTrend else { return "データなし" }
        guard let stage = CatchConditions.Trend(rawValue: trend) else { return "データなし" }
        let label = stage.label
        let source = record.isSampleTide == false ? "" : "（仮のデータ）"
        if let minute = record.nextTurnMinute, let kind = record.nextTurnKind {
            let turn = kind == TideTable.Event.Kind.high.rawValue ? "満潮" : "干潮"
            return "\(label)・次の\(turn) \(clock(minute))\(source)"
        }
        return label + source
    }

    private var currentText: String {
        guard let hour = record.currentHour, let speed = record.currentSpeed,
              let direction = record.currentDirection else { return "データなし" }
        let flow = speed.formatted(.number.precision(.fractionLength(2)))
        let heading = direction.formatted(.number.precision(.fractionLength(0...1)))
        let source = record.isSampleCurrent ? "仮のデータ" : "予測"
        return "\(flow) ノット・\(heading)°（\(clock(hour * 60))の\(source)）"
    }

    private func clock(_ minute: Int) -> String {
        String(format: "%02d:%02d", minute / 60, minute % 60)
    }

    private func coordinateText(_ location: MSILCurrent.Location, precision: Int) -> String {
        String(format: "%.*f°, %.*f°", precision, location.latitude, precision, location.longitude)
    }

    @MainActor
    private func renderShareCard() {
        let location = includeApproximateSpot ? CatchConditions.roundedLocation(record.location) : nil
        let content = VStack(alignment: .leading, spacing: 12) {
            Text(record.species).font(.title2.weight(.semibold))
            Text(sizeText).font(.largeTitle.weight(.semibold).monospacedDigit())
            Divider()
            Text(catchDate + "（日本時間）")
            if let location { Text("釣り場の目安 " + coordinateText(location, precision: 4)) }
            Text("潮汐　" + tideText)
            Text("潮流　" + currentText)
            if record.currentSpeed != nil {
                Text("出典：海上保安庁 海洋状況表示システム（海しる）").font(.caption2)
            }
        }
        .font(.footnote)
        .padding(24)
        .frame(width: 360, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .background(Color(uiColor: .systemBackground))
        .environment(\.colorScheme, .light)
        let renderer = ImageRenderer(content: content)
        renderer.scale = 3
        image = renderer.uiImage
    }
}

private struct CatchShareImage: Transferable {
    let png: Data

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { image in image.png }
    }
}
