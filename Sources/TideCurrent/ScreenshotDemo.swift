
import Foundation
import SwiftData
import SwiftUI
import TideDomain

enum ScreenshotDemo {
    static let enabled: Bool = {
        #if DEBUG && targetEnvironment(simulator)
        ProcessInfo.processInfo.arguments.contains("-screenshot-demo")
        #else
        false
        #endif
    }()

    static let paywall = enabled && ProcessInfo.processInfo.arguments.contains("-screenshot-paywall")
    static let trialIneligible = paywall && ProcessInfo.processInfo.arguments.contains("-screenshot-trial-ineligible")
    static let trialChecking = paywall && ProcessInfo.processInfo.arguments.contains("-screenshot-trial-checking")
    static let pro = enabled && ProcessInfo.processInfo.arguments.contains("-screenshot-pro")
    static var colorScheme: ColorScheme? {
        guard enabled else { return nil }
        return ProcessInfo.processInfo.arguments.contains("-screenshot-dark") ? .dark : .light
    }
    static let now = Date(timeIntervalSince1970: 1_795_651_200) // 2026-11-26 09:00 JST
    static let hour = 9

    static var referenceTime: Date { enabled ? now : .now }

    static let currents: [MSILCurrent.Prediction] = {
        guard let points = try? MSILCurrentClient().tokyoBaySample().predictions.first?.points,
              let times = try? CurrentMapDay.hourlyTimes(for: PaidPredictions.day(now)) else { return [] }
        return times.enumerated().map { hour, time in
            let phase = Double(hour - ScreenshotDemo.hour + 1) * .pi / 6
            let strength = cos(phase)
            return .init(time: time, points: points.map { point in
                .init(location: point.location,
                      direction: (point.direction + (strength < 0 ? 180 : 0)).truncatingRemainder(dividingBy: 360),
                      speedMs: point.speedMs * abs(strength), speedKt: point.speedKt * abs(strength))
            })
        }
    }()

    static func jmaWeather(for area: JMAWeatherArea) -> JMAWeatherClient.Snapshot? {
        guard let forecastURL = Bundle.main.url(forResource: "jma-forecast-sample-130000", withExtension: "json"),
              let forecastData = try? Data(contentsOf: forecastURL),
              let forecast = try? JMAWeatherForecast.parse(forecastData, areaCode: area.areaCode) else {
            return nil
        }
        let warnings: [JMAWarning.ActiveWarning] = {
            guard let warningURL = Bundle.main.url(forResource: "jma-warning-sample-130000", withExtension: "json"),
                  let warningData = try? Data(contentsOf: warningURL),
                  let parsed = try? JMAWarning.parse(warningData, areaCode: area.areaCode) else {
                return []
            }
            return parsed.activeWarnings
        }()
        return JMAWeatherClient.Snapshot(forecast: forecast, warnings: warnings, savedAt: forecast.reportDatetime)
    }

    @MainActor
    static func seedCatches(into context: ModelContext) {
        guard (try? context.fetchCount(FetchDescriptor<CatchRecord>())) == 0 else { return }
        let location = MSILCurrent.Location(latitude: 35.619, longitude: 139.835)
        let calendar = PaidPredictions.calendar
        let startOfToday = calendar.startOfDay(for: now)
        func jst(dayOffset: Int, hour: Int, minute: Int) -> Date {
            let day = calendar.date(byAdding: .day, value: dayOffset, to: startOfToday) ?? startOfToday
            return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day
        }
        let samples: [(Date, String, Double, Int, CatchConditions.Trend, Double)] = [
            (jst(dayOffset: 0, hour: 7, minute: 30), "アジ", 24, 3, .falling, 0.9),
            (jst(dayOffset: -2, hour: 6, minute: 45), "シーバス", 52, 1, .falling, 1.1),
            (jst(dayOffset: -2, hour: 8, minute: 15), "アジ", 22, 4, .falling, 0.8),
            (jst(dayOffset: -3, hour: 7, minute: 10), "クロダイ", 38, 1, .falling, 0.7),
            (jst(dayOffset: -4, hour: 16, minute: 20), "カサゴ", 20, 2, .rising, 0.6),
            (jst(dayOffset: -5, hour: 17, minute: 5), "メバル", 19, 2, .rising, 0.5),
        ]
        for (date, species, size, count, trend, speed) in samples {
            let tide = CatchConditions.TideState(trend: trend, nextTurn: nil)
            let point = MSILCurrent.Point(location: location, direction: 180, speedMs: speed * 0.5144, speedKt: speed)
            let hour = calendar.component(.hour, from: date)
            let record = CatchRecord(
                date: date,
                spotName: "若洲海浜公園",
                location: location,
                species: species,
                size: size,
                count: count,
                note: "",
                photo: nil,
                tideStation: "東京",
                tide: tide,
                isSampleTide: false,
                current: point,
                currentHour: hour,
                isSampleCurrent: false
            )
            context.insert(record)
        }
        try? context.save()
    }
}
