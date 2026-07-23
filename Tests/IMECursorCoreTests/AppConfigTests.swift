import XCTest
@testable import IMECursorCore

final class AppConfigTests: XCTestCase {
    func testBadgeLabelText() {
        XCTAssertEqual(BadgeLabel.text(for: .english), "A")
        XCTAssertEqual(BadgeLabel.text(for: .korean), "한")
        XCTAssertEqual(BadgeLabel.text(for: .japanese), "あ")
        XCTAssertEqual(BadgeLabel.text(for: .other), "")
    }
    func testDefaultsMatchSpec() {
        let d = AppConfig.defaults
        XCTAssertTrue(d.showBadge)
        XCTAssertTrue(d.showKorean)
        XCTAssertTrue(d.playSounds)
        XCTAssertEqual(d.hotKeyCode, 40)                 // kVK_ANSI_K
        XCTAssertEqual(d.hotKeyModifiers, 4096 | 2048)   // controlKey | optionKey
        XCTAssertFalse(d.launchAtLogin)
    }
    func testRoundTripThroughUserDefaults() {
        let suite = UserDefaults(suiteName: "imecursor.test")!
        suite.removePersistentDomain(forName: "imecursor.test")
        let store = ConfigStore(defaults: suite)
        var c = AppConfig.defaults
        c.showBadge = false
        c.playKoreanSound = false
        c.hotKeyCode = 0
        store.save(c)
        let loaded = store.load()
        XCTAssertEqual(loaded, c)
    }
    func testLoadWithoutSavedValuesReturnsDefaults() {
        let suite = UserDefaults(suiteName: "imecursor.test.empty")!
        suite.removePersistentDomain(forName: "imecursor.test.empty")
        let store = ConfigStore(defaults: suite)
        XCTAssertEqual(store.load(), AppConfig.defaults)
    }
}
