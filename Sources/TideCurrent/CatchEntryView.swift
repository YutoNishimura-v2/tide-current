import CoreTransferable
import Foundation
import ImageIO
import MapKit
import PhotosUI
import SwiftData
import SwiftUI
import TideDomain
import UniformTypeIdentifiers

struct CatchEntryView: View {
    let table: TideTable?
    @ObservedObject var subscriptions: Subscriptions
    let preferredSpot: MSILTide.Spot?
    let preferredSpotTables: [TideTable]
    let onSave: (PersistentIdentifier) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.colorScheme) private var colorScheme
    @State private var date = ScreenshotDemo.referenceTime
    @State private var spot: Spot?
    @State private var pin: MSILCurrent.Location?
    @State private var mapCenter = CurrentMapScreen.region.center
    @State private var species = "アジ"
    @State private var customSpecies = ""
    @State private var size = ""
    @FocusState private var sizeFocused: Bool
    @State private var showsSizeMessage = false
    @State private var count = "1"
    @State private var note = ""
    @State private var photoItem: PhotosPickerItem?
    @State private var processedPhotoItem: PhotosPickerItem?
    @State private var photo: Data?
    @State private var message: String?
    @State private var saving = false
    @State private var savedWithoutTide = false

    private enum Spot: Hashable {
        case fixed(Int), selectedFishingSpot, pin
    }

    private static let client = MSILCurrentClient()
    private static let locations = (try? client.tokyoBaySample())?
        .predictions.first?.points.map(\.location) ?? []
    private static let commonSpecies = ["アジ", "サバ", "イワシ", "シーバス", "クロダイ", "カサゴ", "キス", "メバル"]
    private static let sizePresets = [15, 20, 25, 30, 40, 50]

    static let calendar = PaidPredictions.calendar

    private var sizeIsEmpty: Bool {
        size.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        ScrollViewReader { proxy in entryNavigation(proxy) }
    }

    private func entryNavigation(_ proxy: ScrollViewProxy) -> some View {
        NavigationStack {
            Form {
                Section("いつ・どこで") {
                    DatePicker("釣った日時", selection: $date, in: ...ScreenshotDemo.referenceTime)
                    if let tideSummary {
                        Text(tideSummary)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("catch-tide-summary")
                    }
                    Picker("釣り場", selection: $spot) {
                        Text("選ぶ").tag(nil as Spot?)
                        if let preferredSpot, subscriptions.plan == .pro {
                            Text(preferredSpot.name).tag(Optional(Spot.selectedFishingSpot))
                        }
                        ForEach(Self.locations.indices, id: \.self) { index in
                            Text(coordinates(Self.locations[index])).tag(Optional(Spot.fixed(index)))
                        }
                        Text("地図で選ぶ").tag(Optional(Spot.pin))
                    }
                    .pickerStyle(.menu)
                    .tint(colorScheme == .dark ? Color("DarkControlLabel") : nil)
                    .listRowBackground(colorScheme == .dark ? Color("DarkSpotPickerBackground") : nil)
                    .accessibilityIdentifier("catch-spot-picker")
                    if spot == .pin { pinMap }
                }

                Section("釣れた魚") {
                    Picker("魚種", selection: $species) {
                        ForEach(Self.commonSpecies, id: \.self) { Text($0).tag($0) }
                        Text("その他").tag("")
                    }
                    .pickerStyle(.menu)
                    .tint(colorScheme == .dark ? Color("DarkControlLabel") : nil)
                    if species.isEmpty { TextField("魚種を入力", text: $customSpecies) }
                    sizeField
                    sizePresetsRow
                    LabeledContent("匹数") {
                        TextField("匹数", text: $count).keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .accessibilityLabel("匹数")
                    }
                }
                Section("写真・メモ（任意）") {
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        Text(photo == nil ? "写真を選ぶ" : "写真を変更").frame(minHeight: 44)
                            .foregroundStyle(colorScheme == .dark ? Color("DarkControlLabel") : Color.accentColor)
                    }
                    if photoItem != processedPhotoItem { ProgressView("写真を読み込み中") }
                    if photo != nil {
                        Button("写真を外す") {
                            photoItem = nil
                            processedPhotoItem = nil
                            photo = nil
                        }
                        .frame(minHeight: 44)
                    }
                    TextField("メモ", text: $note, axis: .vertical).lineLimit(1...4)
                }
            }
            .disabled(saving || savedWithoutTide)
            .environment(\.calendar, Self.calendar)
            .environment(\.timeZone, Self.calendar.timeZone)
            .environment(\.locale, Locale(identifier: "ja_JP"))
            .navigationTitle("釣果を記録")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("閉じる") { dismiss() }.disabled(saving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if saving {
                        ProgressView().accessibilityLabel("保存中")
                    } else {
                        Button {
                            if sizeIsEmpty {
                                showsSizeMessage = true
                                proxy.scrollTo("catch-size-row")
                                sizeFocused = true
                            } else {
                                Task { await save() }
                            }
                        } label: {
                            Text("保存").opacity(sizeIsEmpty ? 0.45 : 1)
                        }
                        .accessibilityIdentifier("catch-save")
                        .disabled(savedWithoutTide || photoItem != processedPhotoItem)
                    }
                }
            }
        }
        .onAppear {
            if subscriptions.plan == .pro, preferredSpot != nil, spot == nil {
                spot = .selectedFishingSpot
            } else if Self.locations.isEmpty, spot == nil {
                spot = .pin
            }
        }
        .onChange(of: subscriptions.plan) { _, plan in
            if plan != .pro, spot == .selectedFishingSpot { spot = nil }
        }
        .onChange(of: sizeIsEmpty) { _, isEmpty in
            if !isEmpty { showsSizeMessage = false }
        }
        .interactiveDismissDisabled(saving)
        .task(id: photoItem) { await loadPhoto(photoItem) }
        .alert("釣果の記録", isPresented: Binding(
            get: { message != nil }, set: { if !$0 { message = nil } }
        )) {
            Button("閉じる", role: .cancel) {
                if savedWithoutTide { dismiss() }
            }
        } message: {
            Text(message ?? "")
        }
    }

    private var sizeField: some View {
        VStack(alignment: .leading, spacing: 4) {
            LabeledContent("サイズ（必須）") {
                HStack(spacing: 8) {
                    TextField("入力", text: $size)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .padding(.horizontal, 10)
                        .frame(minHeight: 44)
                        .frame(minWidth: 64, idealWidth: 80, maxWidth: 120)
                        .background {
                            RoundedRectangle(cornerRadius: 8)
                                .strokeBorder(Color.secondary, lineWidth: 1)
                        }
                        .focused($sizeFocused)
                        .accessibilityLabel("サイズ（必須、センチメートル）")
                        .accessibilityIdentifier("catch-size")
                    Text("cm").foregroundStyle(.secondary)
                }
            }
            Text("cm で入力、または候補を選択")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("catch-size-hint")
            if showsSizeMessage {
                Text("サイズを入力してください")
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
        }
        .id("catch-size-row")
    }

    private var sizePresetsRow: some View {
        WrappingRow(spacing: 8) {
            ForEach(Self.sizePresets, id: \.self) { preset in
                let selected = Double(size.trimmingCharacters(in: .whitespaces)) == Double(preset)
                if colorScheme == .dark {
                    sizePreset(preset, selected: selected).buttonStyle(.plain)
                } else if selected {
                    sizePreset(preset).buttonStyle(.borderedProminent)
                } else {
                    sizePreset(preset).buttonStyle(.bordered)
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func sizePreset(_ preset: Int, selected: Bool = false) -> some View {
        Button {
            size = "\(preset)"
        } label: {
            let label = Text("\(preset) cm")
                .font(.body)
                .frame(minHeight: 44)
            if colorScheme == .dark {
                label
                    .foregroundStyle(Color("DarkControlLabel"))
                    .padding(.horizontal, 12)
                    .frame(minWidth: 44)
                    .background(Color("DarkSizePresetBackground"), in: Capsule())
                    .overlay {
                        if selected { Capsule().strokeBorder(Color("DarkControlLabel"), lineWidth: 2) }
                    }
                    .contentShape(Capsule())
            } else {
                label
            }
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("size-preset-\(preset)")
    }

    private var pinMap: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let pin {
                Text(coordinates(pin))
            } else {
                Text("地図をタップして釣り場にピンを置く")
            }
            MapReader { proxy in
                Map(initialPosition: .region(CurrentMapScreen.region)) {
                    if let pin {
                        Marker("釣り場", coordinate: .init(latitude: pin.latitude, longitude: pin.longitude))
                    }
                }
                .onTapGesture { point in
                    if let coordinate = proxy.convert(point, from: .local) {
                        pin = .init(latitude: coordinate.latitude, longitude: coordinate.longitude)
                    }
                }
                .onMapCameraChange(frequency: .onEnd) { change in
                    mapCenter = change.region.center
                }
            }
            .frame(height: 220)
            .onAppear { mapCenter = CurrentMapScreen.region.center }
            Button("地図の中心にピンを置く") {
                pin = .init(latitude: mapCenter.latitude, longitude: mapCenter.longitude)
            }
            .frame(minHeight: 44)
        }
    }

    private func preferredSpotTide(on day: String) -> TideTable? {
        guard spot == .selectedFishingSpot else { return nil }
        return preferredSpotTables.first { $0.day == day }
    }

    private var tideSummary: String? {
        let dayKey = PaidPredictions.day(date)
        guard let activeTable = preferredSpotTide(on: dayKey) else { return nil }
        let hour = Self.calendar.component(.hour, from: date)
        let minute = Self.calendar.component(.minute, from: date)
        let minuteOfDay = hour * 60 + minute
        guard let height = activeTable.heightCm(at: minuteOfDay) else { return nil }
        let rounded = Int(height.rounded())
        if let state = CatchConditions.tideState(in: activeTable, day: dayKey, minute: minuteOfDay) {
            return "潮位 \(rounded)cm \(state.trend == .rising ? "上げ" : "下げ")"
        }
        return "潮位 \(rounded)cm"
    }

    private func coordinates(_ location: MSILCurrent.Location) -> String {
        String(format: "%.4f°, %.4f°", location.latitude, location.longitude)
    }

    @MainActor
    private func loadPhoto(_ item: PhotosPickerItem?) async {
        guard let item else { return }
        do {
            guard let imported = try await item.loadTransferable(type: CatchPhoto.self) else {
                throw CatchPhoto.ImportError.invalidImage
            }
            guard !Task.isCancelled, item == photoItem else { return }
            photo = imported.data
        } catch {
            guard !Task.isCancelled, item == photoItem else { return }
            photoItem = nil
            processedPhotoItem = nil
            message = "写真を読み込めません。写真を選び直してください"
            return
        }
        processedPhotoItem = item
    }

    @MainActor
    private func save() async {
        guard !saving, !savedWithoutTide, photoItem == processedPhotoItem else { return }
        let location: MSILCurrent.Location?
        switch spot {
        case .some(.fixed(let index)):
            location = Self.locations.indices.contains(index) ? Self.locations[index] : nil
        case .some(.selectedFishingSpot):
            location = subscriptions.plan == .pro ? preferredSpot?.location : nil
        case .some(.pin):
            location = pin
        case nil:
            location = nil
        }
        let length = Double(size.trimmingCharacters(in: .whitespaces))
        let quantity = Int(count.trimmingCharacters(in: .whitespaces))
        let name: String
        do {
            name = try CatchConditions.validate(date: date, now: ScreenshotDemo.referenceTime, spot: location,
                                                species: species.isEmpty ? customSpecies : species,
                                                size: length, count: quantity)
        } catch {
            switch error as? CatchConditions.EntryError {
            case .date: message = "現在以前の日時を選んでください"
            case .spot: message = "釣り場を選んでください"
            case .species: message = "魚種を24文字以内で入力してください"
            case .size: message = "サイズは0.1〜999.9 cmで入力してください"
            case .count: message = "匹数は1〜999の整数で入力してください"
            case nil: message = "入力を確認してください"
            }
            return
        }
        guard let location, let length, let quantity else { return }

        saving = true
        defer { saving = false }
        let dayKey = PaidPredictions.day(date)
        let hour = Self.calendar.component(.hour, from: date)
        let minute = Self.calendar.component(.minute, from: date)
        let isPro = subscriptions.plan == .pro
        let spotName: String
        switch spot {
        case .selectedFishingSpot?: spotName = preferredSpot?.name ?? "釣り場"
        case .pin?: spotName = "地図のピン"
        default: spotName = "固定地点"
        }
        async let prediction = predictedTide(near: location, day: dayKey, isPro: isPro)
        let batch = await catchCurrent(near: location, day: dayKey, hour: hour, isPro: isPro)
        let tideTable: TideTable?
        let tideIssue: PredictionIssue?
        do {
            tideTable = try await prediction
            tideIssue = tideTable == nil ? .empty : nil
        } catch is CancellationError {
            return
        } catch {
            tideTable = nil
            tideIssue = PredictionIssue(error)
        }
        guard !Task.isCancelled else { return }
        let tide = tideTable.flatMap {
            CatchConditions.tideState(in: $0, day: dayKey, minute: hour * 60 + minute)
        }
        let current = batch?.predictions.first.flatMap {
            MSILCurrent.nearestPoint(to: location, in: $0.points)
        }
        let record = CatchRecord(date: date, spotName: spotName,
                                 location: location, species: name, size: length, count: quantity,
                                 note: note, photo: photo, tideStation: tide == nil ? nil : tideTable?.spotName,
                                 tide: tide, isSampleTide: tide.map { _ in !isPro }, current: current, currentHour: hour,
                                 isSampleCurrent: current != nil && batch?.isSample == true)
        context.insert(record)
        do {
            try context.save()
            onSave(record.persistentModelID)
            if isPro, !ScreenshotDemo.enabled, let tideIssue {
                savedWithoutTide = true
                if case .offline = tideIssue {
                    message = "通信できず潮汐を取得できませんでした。保存した釣果は記録から確認できます"
                } else {
                    message = "潮汐を取得できませんでした。保存した釣果は記録から確認できます"
                }
            } else {
                dismiss()
            }
        } catch {
            context.rollback()
            message = "釣果を保存できません。入力内容を残したまま再試行できます"
        }
    }

    private func predictedTide(near location: MSILCurrent.Location, day: String, isPro: Bool) async throws -> TideTable? {
        if let preferredTide = preferredSpotTide(on: day) { return preferredTide }
        if ScreenshotDemo.enabled { return nil }
        if isPro {
            return try await MSILTideClient().predictions(near: location, day: day, includeFollowingDay: false,
                                                          timeout: 4).first
        }
        return isInTokyoPreview(location) ? table : nil
    }

    private func isInTokyoPreview(_ location: MSILCurrent.Location) -> Bool {
        let region = CurrentMapScreen.region
        return abs(location.latitude - region.center.latitude) <= region.span.latitudeDelta / 2 &&
            abs(location.longitude - region.center.longitude) <= region.span.longitudeDelta / 2
    }

    private func catchCurrent(near location: MSILCurrent.Location, day: String, hour: Int,
                              isPro: Bool) async -> MSILCurrentClient.Batch? {
        if ScreenshotDemo.enabled { return nil }
        if !isPro {
            guard isInTokyoPreview(location) else { return nil }
            return try? await Self.client.catchHour(in: .tokyoBay, on: day, hour: hour)
        }
        let liveAreas = (try? await Self.client.areas()) ?? [.tokyoBay]
        guard let area = MSILCurrentArea.area(at: location, in: liveAreas) else { return nil }
        return try? await Self.client.catchHour(in: area, on: day, hour: hour)
    }
}

private struct CatchPhoto: Transferable {
    let data: Data

    enum ImportError: Error { case invalidImage }

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .image) { file in
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 1600
            ]
            let data = NSMutableData()
            guard let source = CGImageSourceCreateWithURL(file.file as CFURL, nil),
                  let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
                  let output = CGImageDestinationCreateWithData(data as CFMutableData,
                                                                UTType.jpeg.identifier as CFString, 1, nil)
            else { throw ImportError.invalidImage }
            CGImageDestinationAddImage(output, image, [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary)
            guard CGImageDestinationFinalize(output) else { throw ImportError.invalidImage }
            return CatchPhoto(data: data as Data)
        }
    }
}
