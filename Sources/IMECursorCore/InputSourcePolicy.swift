import Foundation

public struct InputSourceDescriptor: Equatable {
    public let id: String
    public let languages: [String]
    public let isASCIICapable: Bool
    public init(id: String, languages: [String], isASCIICapable: Bool) {
        self.id = id
        self.languages = languages
        self.isASCIICapable = isASCIICapable
    }
}

public enum ToggleDecision: Equatable {
    case select(id: String)
    case noKoreanSourceInstalled
    case noEnglishSourceAvailable
}

public enum InputSourcePolicy {
    public static func decideToggle(
        currentIsKorean: Bool,
        candidates: [InputSourceDescriptor],
        rememberedEnglishID: String?
    ) -> ToggleDecision {
        if currentIsKorean {
            if let remembered = rememberedEnglishID,
               candidates.contains(where: { $0.id == remembered }) {
                return .select(id: remembered)
            }
            guard let english = candidates.first(where: {
                !$0.languages.contains("ko") && !$0.languages.contains("ja") && $0.isASCIICapable
            }) else {
                return .noEnglishSourceAvailable
            }
            return .select(id: english.id)
        } else {
            guard let korean = candidates.first(where: { $0.languages.contains("ko") }) else {
                return .noKoreanSourceInstalled
            }
            return .select(id: korean.id)
        }
    }
}
