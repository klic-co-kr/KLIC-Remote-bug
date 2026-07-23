import XCTest
@testable import IMECursorCore

final class ImeKindTests: XCTestCase {
    func testKoreanByLanguage() {
        XCTAssertEqual(ImeKind(languages: ["ko"]), .korean)
    }
    func testJapaneseByLanguage() {
        XCTAssertEqual(ImeKind(languages: ["ja"]), .japanese)
    }
    func testEnglishFallback() {
        XCTAssertEqual(ImeKind(languages: ["en"]), .english)
        XCTAssertEqual(ImeKind(languages: []), .english)
    }
    func testKoreanWinsOverEnglishInList() {
        XCTAssertEqual(ImeKind(languages: ["en", "ko"]), .korean)
    }
}
