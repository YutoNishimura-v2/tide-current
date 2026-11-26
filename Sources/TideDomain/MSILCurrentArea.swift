import Foundation

public struct MSILCurrentArea: Identifiable, Sendable {
    public let id: String
    public let name: String
    private let polygons: [[[[Double]]]]

    public static let tokyoBay = Self(id: CurrentMapDay.areaCode, name: "東京湾", polygons: [[[
        [139.675, 35.2083], [140.025, 35.2083], [140.025, 35.6417],
        [139.675, 35.6417], [139.675, 35.2083]
    ]]])

    public var bounds: (west: Double, south: Double, east: Double, north: Double) {
        let vertices = polygons.flatMap { $0.flatMap { $0 } }
        let longitudes = vertices.map { $0[0] }
        let latitudes = vertices.map { $0[1] }
        return (longitudes.min()!, latitudes.min()!, longitudes.max()!, latitudes.max()!)
    }

    public static func area(at location: MSILCurrent.Location, in areas: [Self]) -> Self? {
        guard location.isValid else { return nil }
        if let containing = areas.first(where: { area in
            area.polygons.contains { polygon in
                contains(location, ring: polygon[0]) &&
                    !polygon.dropFirst().contains { contains(location, ring: $0) }
            }
        }) { return containing }

        // Allow for shore coordinates just outside the water coverage.
        var nearest: Self?
        var minimum = Double.infinity
        for area in areas {
            for polygon in area.polygons {
                for ring in polygon {
                    for (a, b) in zip(ring, ring.dropFirst()) {
                        let distance = squaredDistance(location, from: a, to: b)
                        if distance < minimum {
                            minimum = distance
                            nearest = area
                        }
                    }
                }
            }
        }
        return minimum <= 0.1 * 0.1 ? nearest : nil
    }

    private static func squaredDistance(_ location: MSILCurrent.Location, from a: [Double], to b: [Double]) -> Double {
        let dx = b[0] - a[0]
        let dy = b[1] - a[1]
        let length = dx * dx + dy * dy
        let x = location.longitude - a[0]
        let y = location.latitude - a[1]
        let fraction = length > 0 ? max(0, min(1, (x * dx + y * dy) / length)) : 0
        let offsetX = x - fraction * dx
        let offsetY = y - fraction * dy
        return offsetX * offsetX + offsetY * offsetY
    }

    private static func contains(_ location: MSILCurrent.Location, ring: [[Double]]) -> Bool {
        let x = location.longitude
        let y = location.latitude
        var inside = false
        for (a, b) in zip(ring, ring.dropFirst()) {
            let cross = (x - a[0]) * (b[1] - a[1]) - (y - a[1]) * (b[0] - a[0])
            if abs(cross) < 1e-10, (min(a[0], b[0])...max(a[0], b[0])).contains(x),
               (min(a[1], b[1])...max(a[1], b[1])).contains(y) { return true }
            if (a[1] > y) != (b[1] > y), x < a[0] + (y - a[1]) * (b[0] - a[0]) / (b[1] - a[1]) {
                inside.toggle()
            }
        }
        return inside
    }

    public static func parse(_ data: Data) throws -> [Self] {
        let collection = try JSONDecoder().decode(Collection.self, from: data)
        guard collection.type == "FeatureCollection", !collection.features.isEmpty else {
            throw MSILCurrent.ValidationError.invalidResponse
        }
        var areas: [Self] = []
        for feature in collection.features.compactMap(\.value) {
            let code = feature.properties.areaCode
            let polygons = feature.geometry.polygons
            guard code.utf8.count == 2, code.utf8.allSatisfy({ (48...57).contains($0) }),
                  !polygons.isEmpty, polygons.allSatisfy({ polygon in
                      !polygon.isEmpty && polygon.allSatisfy { ring in
                          ring.count >= 4 && ring.first == ring.last && ring.allSatisfy {
                              $0.count >= 2 && (-180...180).contains($0[0]) && (-90...90).contains($0[1])
                          }
                      }
                  }) else { continue }
            if let index = areas.firstIndex(where: { $0.id == code }) {
                let existing = areas[index]
                areas[index] = Self(id: code, name: existing.name, polygons: existing.polygons + polygons)
            } else {
                let name = feature.properties.nameJa ?? feature.properties.areaNameJa ?? feature.properties.areaName
                areas.append(Self(id: code, name: name ?? "海域 \(areas.count + 1)", polygons: polygons))
            }
        }
        guard !areas.isEmpty else { throw MSILCurrent.ValidationError.invalidResponse }
        return areas
    }

    private struct Collection: Decodable {
        struct Feature: Decodable {
            struct Properties: Decodable {
                let areaCode: String
                let nameJa: String?
                let areaNameJa: String?
                let areaName: String?
            }

            struct Geometry: Decodable {
                let polygons: [[[[Double]]]]

                init(from decoder: Decoder) throws {
                    let data = try decoder.container(keyedBy: Keys.self)
                    switch try data.decode(String.self, forKey: .type) {
                    case "Polygon": polygons = [try data.decode([[[Double]]].self, forKey: .coordinates)]
                    case "MultiPolygon": polygons = try data.decode([[[[Double]]]].self, forKey: .coordinates)
                    default: throw MSILCurrent.ValidationError.invalidResponse
                    }
                }

                private enum Keys: String, CodingKey { case type, coordinates }
            }

            let properties: Properties
            let geometry: Geometry
        }

        struct AreaEntry: Decodable {
            let value: Feature?

            init(from decoder: Decoder) {
                value = try? Feature(from: decoder)
            }
        }

        let type: String
        let features: [AreaEntry]
    }
}
