import Foundation
import TideDomain
import XCTest

final class MSILCurrentAreaTests: XCTestCase {
    func testKeepsValidFeaturesInMixedFeed() throws {
        let input = """
        {"type":"FeatureCollection","features":[
          {"type":"Feature","properties":{"areaCode":"K1"},"geometry":{"type":"Polygon",
            "coordinates":[[[130,30],[131,30],[131,31],[130,30]]]}},
          {"type":"Feature","properties":{"areaCode":"02"},"geometry":{"type":"Point","coordinates":[136,34]}},
          {"type":"Feature","properties":{"areaCode":"03"},"geometry":{"type":"Polygon",
            "coordinates":[[[130,30],[131,30],[131,31],[130,31]]]}},
          {"type":"Feature","properties":null,"geometry":null},
          {"type":"Feature","properties":{"areaCode":"04","nameJa":"伊勢湾"},"geometry":{"type":"Polygon",
            "coordinates":[[[136.67,34.56],[137.1,34.56],[137.1,35.05],[136.67,35.05],[136.67,34.56]]]}}
        ]}
        """
        let areas = try MSILCurrentArea.parse(Data(input.utf8))
        XCTAssertEqual(areas.map(\.id), ["04"])
        XCTAssertEqual(areas.first?.name, "伊勢湾")
        let shore = MSILCurrent.Location(latitude: 34.998, longitude: 136.658)
        XCTAssertEqual(MSILCurrentArea.area(at: shore, in: areas)?.id, "04")
        let far = MSILCurrent.Location(latitude: 34.998, longitude: 136.56)
        XCTAssertNil(MSILCurrentArea.area(at: far, in: areas))
    }

    func testRejectsFeedWithoutUsableAreas() {
        let input = #"{"type":"FeatureCollection","features":[null,{}]}"#
        XCTAssertThrowsError(try MSILCurrentArea.parse(Data(input.utf8)))
    }
}
