import Foundation

/// Approximate lunar tide name and astronomical daylight in Japan time.
public struct DaylightTide {
    public let tideName: String
    public let sunriseMinute: Int?
    public let sunsetMinute: Int?

    public init(date: Date, location: MSILCurrent.Location) {
        let calendar = PaidPredictions.calendar
        let noon = calendar.startOfDay(for: date).addingTimeInterval(12 * 3600)
        let dayOfYear = Double(calendar.ordinality(of: .day, in: .year, for: noon) ?? 1)
        let yearLength = Double(calendar.range(of: .day, in: .year, for: noon)?.count ?? 365)
        tideName = Self.name(at: noon)

        // NOAA fractional-year approximation. The zenith includes refraction and the solar disk.
        let angle = 2 * Double.pi * (dayOfYear - 1) / yearLength
        let equation = 229.18 * (0.000075 + 0.001868 * cos(angle) - 0.032077 * sin(angle)
                                 - 0.014615 * cos(2 * angle) - 0.040849 * sin(2 * angle))
        let declination = 0.006918 - 0.399912 * cos(angle) + 0.070257 * sin(angle)
            - 0.006758 * cos(2 * angle) + 0.000907 * sin(2 * angle)
            - 0.002697 * cos(3 * angle) + 0.00148 * sin(3 * angle)
        let latitude = Self.radians(location.latitude)
        let hourCosine = (cos(Self.radians(90.833)) - sin(latitude) * sin(declination))
            / (cos(latitude) * cos(declination))
        if location.isValid, (-1...1).contains(hourCosine) {
            let solarNoon = 720 - 4 * location.longitude - equation + 9 * 60
            let offset = acos(hourCosine) * 720 / Double.pi
            sunriseMinute = Self.minuteOfDay(solarNoon - offset)
            sunsetMinute = Self.minuteOfDay(solarNoon + offset)
        } else {
            sunriseMinute = nil
            sunsetMinute = nil
        }
    }

    private static func name(at date: Date) -> String {
        // Mean elongation from J2000 with the principal lunar and solar longitude terms.
        let days = date.timeIntervalSince1970 / 86_400 - 10_957.5
        let elongation = 297.850 + 12.190749 * days
        let lunarAnomaly = radians(134.963 + 13.064993 * days)
        let solarAnomaly = radians(357.529 + 0.985600 * days)
        let twiceElongation = radians(2 * elongation)
        let phase = elongation + 6.289 * sin(lunarAnomaly)
            + 1.274 * sin(twiceElongation - lunarAnomaly) + 0.658 * sin(twiceElongation)
            + 0.214 * sin(2 * lunarAnomaly) - 2.101 * sin(solarAnomaly)
        let degrees = (phase.truncatingRemainder(dividingBy: 360) + 360)
            .truncatingRemainder(dividingBy: 360)
        switch degrees {
        case ..<24, 156..<204, 336...: return "大潮"
        case 72..<108, 252..<288: return "小潮"
        case 108..<120, 288..<300: return "長潮"
        case 120..<132, 300..<312: return "若潮"
        default: return "中潮"
        }
    }

    private static func radians(_ degrees: Double) -> Double { degrees * .pi / 180 }

    private static func minuteOfDay(_ value: Double) -> Int {
        (Int(value.rounded()) % 1440 + 1440) % 1440
    }
}
