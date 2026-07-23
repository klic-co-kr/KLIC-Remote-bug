import XCTest
@testable import IMECursorCore

final class InputSourcePolicyTests: XCTestCase {
    private let ko = InputSourceDescriptor(id: "ko.src", languages: ["ko"], isASCIICapable: false)
    private let en = InputSourceDescriptor(id: "en.src", languages: ["en"], isASCIICapable: true)
    private let ja = InputSourceDescriptor(id: "ja.src", languages: ["ja"], isASCIICapable: false)

    func testFromEnglishSelectsKorean() {
        let d = InputSourcePolicy.decideToggle(currentIsKorean: false,
                                               candidates: [en, ko], rememberedEnglishID: nil)
        XCTAssertEqual(d, .select(id: "ko.src"))
    }
    func testNoKoreanInstalled() {
        let d = InputSourcePolicy.decideToggle(currentIsKorean: false,
                                               candidates: [en, ja], rememberedEnglishID: nil)
        XCTAssertEqual(d, .noKoreanSourceInstalled)
    }
    func testFromKoreanUsesRememberedEnglish() {
        let d = InputSourcePolicy.decideToggle(currentIsKorean: true,
                                               candidates: [en, ko], rememberedEnglishID: "en.src")
        XCTAssertEqual(d, .select(id: "en.src"))
    }
    func testFromKoreanFallsBackToAsciiNonCJK() {
        let d = InputSourcePolicy.decideToggle(currentIsKorean: true,
                                               candidates: [en, ko, ja], rememberedEnglishID: nil)
        XCTAssertEqual(d, .select(id: "en.src"))
    }
    func testFromKoreanNoEnglishAvailable() {
        let cjk = InputSourceDescriptor(id: "cjk.src", languages: ["ja"], isASCIICapable: false)
        let d = InputSourcePolicy.decideToggle(currentIsKorean: true,
                                               candidates: [ko, cjk], rememberedEnglishID: nil)
        XCTAssertEqual(d, .noEnglishSourceAvailable)
    }
    func testRememberedIdNotInCandidatesIgnored() {
        let d = InputSourcePolicy.decideToggle(currentIsKorean: true,
                                               candidates: [en, ko], rememberedEnglishID: "gone.src")
        XCTAssertEqual(d, .select(id: "en.src"))
    }
}
