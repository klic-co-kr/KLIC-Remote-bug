import Foundation

public enum BadgeLabel {
    public static func text(for kind: ImeKind) -> String {
        switch kind {
        case .english: return "A"
        case .korean: return "한"
        case .japanese: return "あ"
        case .other: return ""
        }
    }
}
