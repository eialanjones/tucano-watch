import Foundation

/// Reads short spoken answers ("pode", "não", "a 1") out of a transcription. Accent-insensitive.
enum YesNo {
    private static let yes: Set<String> = ["pode", "sim", "aprova", "aprovado", "manda", "ok", "beleza"]
    private static let no: Set<String> = ["nao", "recusa", "nega", "cancela"]

    private static let numbers: [String: Int] = [
        "1": 0, "um": 0, "uma": 0, "primeira": 0, "primeiro": 0,
        "2": 1, "dois": 1, "duas": 1, "segunda": 1, "segundo": 1,
        "3": 2, "tres": 2, "terceira": 2, "terceiro": 2,
        "4": 3, "quatro": 3, "quarta": 3, "quarto": 3,
        "5": 4, "cinco": 4, "quinta": 4, "quinto": 4,
    ]
    private static let fillers: Set<String> = ["a", "o", "opcao", "numero", "letra", "quero"]
    private static let deliveryAccept: Set<String> = ["aceito", "aceita", "aceitar", "pode", "sim", "ok", "beleza"]
    private static let deliveryReturn: Set<String> = ["devolve", "devolver", "devolvo", "nao"]

    static func words(_ text: String) -> [String] {
        let folded = text.lowercased().folding(options: .diacriticInsensitive, locale: Locale(identifier: "pt_BR"))
        return folded.split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    /// true = approve, false = refuse, nil = could not tell. "no" wins when both appear ("não pode").
    static func decision(_ text: String) -> Bool? {
        let w = words(text)
        if w.contains(where: no.contains) { return false }
        if w.contains(where: yes.contains) { return true }
        return nil
    }

    /// A short "aceito" (up to two words) accepts a delivery.
    static func acceptsDelivery(_ text: String) -> Bool {
        let w = words(text)
        return w.count <= 2 && w.contains(where: deliveryAccept.contains)
    }

    /// Only "devolve" or "não", with nothing else: the person has not said what to adjust.
    static func isBareReturn(_ text: String) -> Bool {
        let w = words(text)
        return w.count <= 1 && w.contains(where: deliveryReturn.contains)
    }

    /// Index of the picked option for short answers like "a 1", "dois", "segunda".
    static func option(_ text: String, count: Int) -> Int? {
        let w = words(text)
        guard !w.isEmpty, w.count <= 3 else { return nil }
        let rest = w.filter { !fillers.contains($0) }
        guard rest.count == 1, let index = numbers[rest[0]], index < count else { return nil }
        return index
    }
}
