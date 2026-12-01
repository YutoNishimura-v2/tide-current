import Foundation

public enum CatchConditions {
    public enum Trend: String, CaseIterable {
        case rising, falling

        public var label: String { self == .rising ? "上げ潮" : "下げ潮" }
    }

    public struct TideState {
        public let trend: Trend
        public let nextTurn: TideTable.Event?

        public init(trend: Trend, nextTurn: TideTable.Event?) {
            self.trend = trend
            self.nextTurn = nextTurn
        }
    }

    public static func tideState(in table: TideTable, day: String, minute: Int) -> TideState? {
        guard day == table.day, (0..<1440).contains(minute) else { return nil }
        let next = table.nextTurn(on: day, after: minute)
        if let next {
            return TideState(trend: next.kind == .high ? .rising : .falling, nextTurn: next)
        }
        let before = table.hourly.last { $0.minute <= minute }
        let after = table.hourly.first { $0.minute > minute }
        guard let before, let after, after.minute - before.minute == 60,
              before.heightCm != after.heightCm else { return nil }
        return TideState(trend: after.heightCm > before.heightCm ? .rising : .falling, nextTurn: nil)
    }

    public enum EntryError: Error {
        case date, spot, species, size, count
    }

    @discardableResult
    public static func validate(date: Date, now: Date, spot: MSILCurrent.Location?,
                                species: String, size: Double?, count: Int?) throws -> String {
        guard date.timeIntervalSince1970.isFinite, now.timeIntervalSince1970.isFinite,
              date <= now else { throw EntryError.date }
        guard let spot, spot.isValid else { throw EntryError.spot }
        let name = species.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name.count <= 24,
              name.rangeOfCharacter(from: .newlines) == nil else { throw EntryError.species }
        guard let size, size.isFinite, (0.1...999.9).contains(size) else { throw EntryError.size }
        guard let count, (1...999).contains(count) else { throw EntryError.count }
        return name
    }

    public static func roundedLocation(_ location: MSILCurrent.Location) -> MSILCurrent.Location? {
        guard location.isValid else { return nil }
        let latitude = (location.latitude * 100).rounded() / 100
        // One hundredth of a latitude degree is about 1.1 km. Scale east-west
        // spacing using the already-rounded latitude to avoid leaking precision.
        let cells = max(1, (36_000 * cos(latitude * .pi / 180)).rounded())
        let longitude = (location.longitude / 360 * cells).rounded() * 360 / cells
        let wrapped = longitude >= 180 ? longitude - 360 : longitude < -180 ? longitude + 360 : longitude
        return .init(latitude: latitude == 0 ? 0 : latitude,
                     longitude: wrapped == 0 ? 0 : wrapped)
    }
}
