import XCTest
@testable import AsciCam

final class AsciCamTests: XCTestCase {

    func testCharRampsAreUsableLengths() throws {
        for ramp in CharSet.builtIns {
            XCTAssertGreaterThanOrEqual(ramp.characters.count, 2, "ramp \(ramp.name) must have at least 2 characters")
            XCTAssertLessThanOrEqual(ramp.characters.count, 512, "ramp \(ramp.name) too large for atlas: \(ramp.characters.count)")
        }
    }

    func testPresetIDsAreUnique() throws {
        let ids = Preset.defaults.map { $0.id }
        XCTAssertEqual(Set(ids).count, ids.count, "duplicate preset IDs found")
    }

    func testAspectRatioInvariants() throws {
        XCTAssertEqual(AspectRatio.square1x1.widthOverHeight, 1.0, accuracy: 1e-6)
        XCTAssertLessThan(AspectRatio.portrait9x16.widthOverHeight, 1.0)
        XCTAssertGreaterThan(AspectRatio.landscape16x9.widthOverHeight, 1.0)
    }
}
