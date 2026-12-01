import CoreLocation
import Foundation
import OSLog
import TideDomain
import WeatherKit

actor WeatherKitWindClient {
    static let shared = WeatherKitWindClient()
    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "io.github.yutonishimura-v2.tidecurrent",
        category: "WeatherKitWindClient"
    )

    private struct CacheKey: Hashable {
        let spotID: String
        let day: String
    }

    private struct CacheEntry {
        let savedAt: Date
        let batch: HourlyWindBatch
    }

    private var cache: [CacheKey: CacheEntry] = [:]
    private let cacheTTL: TimeInterval = 3600

    func hourlyWind(for spot: MSILTide.Spot, day: String, now: Date = .now) async -> HourlyWindBatch? {
        if ScreenshotDemo.enabled {
            return HourlyWindBatch(rows: Self.loadSampleRows(for: day), isSample: true)
        }

        let key = CacheKey(spotID: spot.id, day: day)
        if let entry = cache[key], entry.savedAt.addingTimeInterval(cacheTTL) > now {
            return entry.batch
        }

        do {
            let location = CLLocation(latitude: spot.latitude, longitude: spot.longitude)
            let hourly = try await WeatherService.shared.weather(for: location, including: .hourly)
            let samples = hourly.forecast.map { hour in
                (
                    date: hour.date,
                    speedMs: hour.wind.speed.converted(to: .metersPerSecond).value,
                    directionDegrees: hour.wind.direction.converted(to: .degrees).value
                )
            }
            let rows = HourlyWindBatch.strip(for: day, samples: samples)
            guard !rows.isEmpty else {
                Self.logger.notice("WeatherKit returned no hourly wind rows for spot=\(spot.id, privacy: .public) day=\(day, privacy: .public)")
                #if DEBUG || targetEnvironment(simulator)
                return HourlyWindBatch(rows: Self.loadSampleRows(for: day), isSample: true)
                #else
                return nil
                #endif
            }
            let legalURL = (try? await WeatherService.shared.attribution)?.legalPageURL
                ?? HourlyWindBatch.appleWeatherLegalURL
            let batch = HourlyWindBatch(rows: rows, isSample: false, legalURL: legalURL)
            cache[key] = CacheEntry(savedAt: now, batch: batch)
            return batch
        } catch {
            Self.logger.error("WeatherKit hourly wind fetch failed for spot=\(spot.id, privacy: .public) day=\(day, privacy: .public): \(error.localizedDescription, privacy: .public)")
            #if DEBUG || targetEnvironment(simulator)
            // Without a WeatherKit entitlement (CI, simulator), fall back to the bundled fixture labelled 仮のデータ.
            return HourlyWindBatch(rows: Self.loadSampleRows(for: day), isSample: true)
            #else
            return nil
            #endif
        }
    }

    static func loadSampleRows(for day: String) -> [HourlyWind] {
        guard let url = Bundle.main.url(forResource: "wind-sample-tokyo-bay", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let rows = try? HourlyWindBatch.parseSample(data) else {
            return []
        }
        let targetPrefix = day.replacingOccurrences(of: "-", with: "")
        return rows.map { row in
            HourlyWind(
                time: targetPrefix + String(row.time.suffix(4)),
                speedMs: row.speedMs,
                directionDegrees: row.directionDegrees
            )
        }
    }
}
