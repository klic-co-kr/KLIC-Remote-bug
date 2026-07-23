import AppKit
import IMECursorCore

final class SoundPlayer {
    private var config: AppConfig
    private let englishSound: NSSound?
    private let koreanSound: NSSound?
    private let japaneseSound: NSSound?

    init(config: AppConfig) {
        self.config = config
        self.englishSound = Self.load("IMEE")
        self.koreanSound = Self.load("IMEK")
        self.japaneseSound = Self.load("IMEJ")
    }

    func updateConfig(_ c: AppConfig) { self.config = c }

    func play(for kind: ImeKind) {
        guard config.playSounds else { return }
        let sound: NSSound?
        let enabled: Bool
        switch kind {
        case .english: sound = englishSound; enabled = config.playEnglishSound
        case .korean: sound = koreanSound; enabled = config.playKoreanSound
        case .japanese: sound = japaneseSound; enabled = config.playJapaneseSound
        case .other: return
        }
        guard enabled else { return }
        sound?.play()
    }

    private static func load(_ name: String) -> NSSound? {
        if let url = Bundle.main.url(forResource: name, withExtension: "wav") {
            return NSSound(contentsOf: url, byReference: false)
        }
        return nil
    }
}
