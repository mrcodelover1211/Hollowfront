import XCTest
import Foundation
@testable import HollowCore

final class ContentTests: XCTestCase {
    static let contentDir = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Sources/App/Resources/Content")

    func loadShipped() -> ContentDatabase {
        ContentDatabase.load { try? Data(contentsOf: Self.contentDir.appendingPathComponent($0)) }
    }

    func testShippedContentLoadsWithoutIssues() {
        let db = loadShipped()
        XCTAssertEqual(db.issues, [], "content issues: \(db.issues)")
        XCTAssertNotNil(db.weapons["wpn.ak74n"])
        XCTAssertNotNil(db.weapons["wpn.glock17"])
        XCTAssertEqual(db.items["item.ak74n"]?.width, 5)
    }

    func testMissingFilesProduceIssuesNotCrash() {
        let db = ContentDatabase.load { _ in nil }
        XCTAssertTrue(db.items.isEmpty)
        XCTAssertEqual(db.issues.count, 28)
    }

    func testCorruptJSONIsReported() {
        let db = ContentDatabase.load { $0 == "items.json" ? Data("{not json".utf8) : nil }
        XCTAssertTrue(db.issues.contains { $0.file == "items.json" && $0.message.hasPrefix("decode failed") })
    }

    func testDanglingReferenceDetected() {
        let weapons = """
        {"version":1,"entries":[{"id":"wpn.x","itemId":"item.nope","weaponClass":"pistol","caliber":"9x19",
        "fireRateRPM":1,"fireModes":["single"],"muzzleVelocity":1,"recoilVertical":1,"recoilHorizontal":1,
        "ergonomics":1,"accuracyMOA":1,"effectiveRange":1,"magazineCapacity":1}]}
        """
        let db = ContentDatabase.load { $0 == "weapons.json" ? Data(weapons.utf8) : nil }
        XCTAssertTrue(db.issues.contains { $0.message.contains("unknown item item.nope") })
    }

    func testProceduralShapeParsing() {
        XCTAssertEqual(ProceduralShape.parse("box:1x2x3"), .box(w: 1, h: 2, d: 3))
        XCTAssertEqual(ProceduralShape.parse("cylinder:0.3x0.9"), .cylinder(radius: 0.3, height: 0.9))
        XCTAssertEqual(ProceduralShape.parse("sphere:2"), .sphere(radius: 2))
        XCTAssertEqual(ProceduralShape.parse("garbage"), .box(w: 1, h: 1, d: 1))
        XCTAssertEqual(ProceduralShape.parse(nil), .box(w: 1, h: 1, d: 1))
        XCTAssertEqual(ProceduralShape.parse("box:-5x1x1"), .box(w: 0.01, h: 1, d: 1))
    }

    func testRarityOrdering() {
        XCTAssertLessThan(Rarity.common, Rarity.exotic)
        XCTAssertEqual(Rarity.allCases.sorted().first, .common)
    }
}
