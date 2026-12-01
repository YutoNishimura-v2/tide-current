import Foundation

public struct JMAWeatherArea: Equatable, Sendable {
    public let officeCode: String
    public let areaCode: String
    public let areaName: String

    public init(officeCode: String, areaCode: String, areaName: String) {
        self.officeCode = officeCode
        self.areaCode = areaCode
        self.areaName = areaName
    }

    private static let tokyo = JMAWeatherArea(officeCode: "130000", areaCode: "130010", areaName: "東京地方")
    private static let kanagawaEast = JMAWeatherArea(officeCode: "140000", areaCode: "140010", areaName: "神奈川県東部")
    private static let chibaNorthwest = JMAWeatherArea(officeCode: "120000", areaCode: "120010", areaName: "千葉県北西部")
    private static let chibaSouth = JMAWeatherArea(officeCode: "120000", areaCode: "120030", areaName: "千葉県南部")
    private static let mieNorthCentral = JMAWeatherArea(officeCode: "240000", areaCode: "240010", areaName: "三重県北中部")
    private static let hyogoSouth = JMAWeatherArea(officeCode: "280000", areaCode: "280010", areaName: "兵庫県南部")
    private static let kagawa = JMAWeatherArea(officeCode: "370000", areaCode: "370000", areaName: "香川県")
    private static let kitakyushu = JMAWeatherArea(officeCode: "400000", areaCode: "400020", areaName: "福岡県北九州地方")
    private static let nagasakiNorth = JMAWeatherArea(officeCode: "420000", areaCode: "420020", areaName: "長崎県北部")
    private static let okinawaMainSouth = JMAWeatherArea(officeCode: "471000", areaCode: "471010", areaName: "沖縄本島中南部")
    private static let okinawaMainNorth = JMAWeatherArea(officeCode: "471000", areaCode: "471020", areaName: "沖縄本島北部")

    /// Canonical spot-to-JMA-office/area mapping for every bundled free and Pro spot.
    public static let spotAreas: [String: JMAWeatherArea] = [
        // 東京 (5)
        "wakasu": tokyo,
        "jonanjima": tokyo,
        "oi": tokyo,
        "shinkiba": tokyo,
        "keihinjima": tokyo,
        // 川崎・横浜 (4)
        "higashi-ogishima": kanagawaEast,
        "daikoku": kanagawaEast,
        "honmoku": kanagawaEast,
        "isogo": kanagawaEast,
        // 金沢・横須賀 (5)
        "fukuura": kanagawaEast,
        "nojima": kanagawaEast,
        "umikaze": kanagawaEast,
        "yokosuka-umibe": kanagawaEast,
        "kannonzaki": kanagawaEast,
        // 千葉・内房 (6)
        "takasunishi": chibaNorthwest,
        "mihama": chibaNorthwest,
        "chiba-port": chibaNorthwest,
        "ichihara": chibaNorthwest,
        "kisarazu": chibaSouth,
        "futtsu": chibaSouth,
        // 伊勢湾 (10)
        "ise-1": mieNorthCentral,
        "ise-2": mieNorthCentral,
        "ise-3": mieNorthCentral,
        "ise-4": mieNorthCentral,
        "ise-5": mieNorthCentral,
        "ise-6": mieNorthCentral,
        "ise-7": mieNorthCentral,
        "ise-8": mieNorthCentral,
        "ise-9": mieNorthCentral,
        "ise-10": mieNorthCentral,
        // 瀬戸内海 (10)
        "setouchi-1": hyogoSouth,
        "setouchi-2": hyogoSouth,
        "setouchi-3": hyogoSouth,
        "setouchi-4": hyogoSouth,
        "setouchi-5": hyogoSouth,
        "setouchi-6": hyogoSouth,
        "setouchi-7": hyogoSouth,
        "setouchi-8": kagawa,
        "setouchi-9": kagawa,
        "setouchi-10": kagawa,
        // 九州 (10)
        "kyushu-1": kitakyushu,
        "kyushu-2": kitakyushu,
        "kyushu-3": kitakyushu,
        "kyushu-4": kitakyushu,
        "kyushu-5": kitakyushu,
        "kyushu-6": kitakyushu,
        "kyushu-7": kitakyushu,
        "kyushu-8": kitakyushu,
        "kyushu-9": nagasakiNorth,
        "kyushu-10": nagasakiNorth,
        // 沖縄 (10)
        "okinawa-1": okinawaMainSouth,
        "okinawa-2": okinawaMainSouth,
        "okinawa-3": okinawaMainSouth,
        "okinawa-4": okinawaMainSouth,
        "okinawa-5": okinawaMainSouth,
        "okinawa-6": okinawaMainSouth,
        "okinawa-7": okinawaMainSouth,
        "okinawa-8": okinawaMainSouth,
        "okinawa-9": okinawaMainSouth,
        "okinawa-10": okinawaMainNorth,
    ]

    public static func area(for spotID: String) -> JMAWeatherArea? {
        spotAreas[spotID]
    }
}
