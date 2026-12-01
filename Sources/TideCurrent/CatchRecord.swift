import Foundation
import SwiftData
import TideDomain

@Model
final class CatchRecord {
    var date: Date = Date.now
    var spotName: String = ""
    var latitude: Double = 0
    var longitude: Double = 0
    var species: String = ""
    var size: Double = 0
    var count: Int = 0
    var note: String = ""
    @Attribute(.externalStorage) var photo: Data?

    var tideStation: String?
    var tideTrend: String?
    var isSampleTide: Bool?
    var nextTurnKind: String?
    var nextTurnMinute: Int?
    var currentHour: Int?
    var currentSpeed: Double?
    var currentDirection: Double?
    var isSampleCurrent: Bool = false

    init(date: Date, spotName: String, location: MSILCurrent.Location, species: String,
         size: Double, count: Int, note: String, photo: Data?, tideStation: String?,
         tide: CatchConditions.TideState?, isSampleTide: Bool?, current: MSILCurrent.Point?, currentHour: Int,
         isSampleCurrent: Bool) {
        self.date = date
        self.spotName = spotName
        latitude = location.latitude
        longitude = location.longitude
        self.species = species
        self.size = size
        self.count = count
        self.note = note
        self.photo = photo
        self.tideStation = tideStation
        tideTrend = tide?.trend.rawValue
        self.isSampleTide = isSampleTide
        nextTurnKind = tide?.nextTurn?.kind.rawValue
        nextTurnMinute = tide?.nextTurn?.minute
        self.currentHour = current == nil ? nil : currentHour
        currentSpeed = current?.speedKt
        currentDirection = current?.direction
        self.isSampleCurrent = isSampleCurrent
    }

    var location: MSILCurrent.Location { .init(latitude: latitude, longitude: longitude) }

    @MainActor
    static func makeContainer() throws -> ModelContainer {
        let schema = Schema([CatchRecord.self])
        let identifier = Bundle.main.object(forInfoDictionaryKey: "CatchCloudKitContainer") as? String
        let cloud: ModelConfiguration.CloudKitDatabase =
            identifier.flatMap { $0.hasPrefix("iCloud.") ? .private($0) : nil } ?? .none
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: ScreenshotDemo.enabled,
                                               cloudKitDatabase: ScreenshotDemo.enabled ? .none : cloud)
        let container = try ModelContainer(for: schema, configurations: [configuration])
        if ScreenshotDemo.enabled {
            ScreenshotDemo.seedCatches(into: container.mainContext)
        }
        return container
    }
}
