import Foundation

public enum ImeKind: String, Equatable {
    case english, korean, japanese, other

    public init(languages: [String]) {
        if languages.contains("ko") {
            self = .korean
        } else if languages.contains("ja") {
            self = .japanese
        } else {
            self = .english
        }
    }
}
