import XCTest
@testable import IMECursorCore

final class ScreenClampTests: XCTestCase {
    private let screen = CGRect(x: 0, y: 0, width: 1920, height: 1080)
    private let size = CGSize(width: 26, height: 22)

    func testUnclampedPasses() {
        let origin = CGPoint(x: 500, y: 500)
        // clamp uses badge size to keep fully inside
        let r = ScreenClamp.clamp(origin: origin, into: screen, badgeSize: size)
        XCTAssertEqual(r, origin)
    }
    func testClampsRightEdge() {
        let r = ScreenClamp.clamp(origin: CGPoint(x: 2000, y: 500), into: screen, badgeSize: size)
        XCTAssertEqual(r.x, screen.maxX - size.width, accuracy: 0.01)
    }
    func testClampsTopEdge() {
        let r = ScreenClamp.clamp(origin: CGPoint(x: 500, y: 2000), into: screen, badgeSize: size)
        XCTAssertEqual(r.y, screen.maxY - size.height, accuracy: 0.01)
    }
    func testClampsToNegativeOriginScreen() {
        let leftScreen = CGRect(x: -1600, y: 0, width: 1600, height: 900)
        let r = ScreenClamp.clamp(origin: CGPoint(x: -5000, y: -5000), into: leftScreen, badgeSize: size)
        XCTAssertEqual(r.x, leftScreen.minX, accuracy: 0.01)
        XCTAssertEqual(r.y, leftScreen.minY, accuracy: 0.01)
    }
}
