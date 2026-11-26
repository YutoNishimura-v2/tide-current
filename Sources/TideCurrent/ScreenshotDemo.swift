
import Foundation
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
}
