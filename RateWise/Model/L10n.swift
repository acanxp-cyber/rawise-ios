import Foundation

/**
 The string table is generated from the web app's dictionary, so both builds say the same thing.
 Language is switched at runtime rather than through the bundle: a house on a plan comparison screen
 should not have to restart to read it in Spanish.
 */
enum L {
    // Written once at launch and whenever the picker changes it, always on the main actor.
    nonisolated(unsafe) static var lang: String = "en"

    static func s(_ key: String) -> String {
        Strings.all[lang]?[key] ?? Strings.all["en"]?[key] ?? key
    }

    static func f(_ key: String, _ params: [String: String]) -> String {
        var text = s(key)
        for (name, value) in params {
            text = text.replacingOccurrences(of: "{\(name)}", with: value)
        }
        return text
    }
}

enum LanguagePicker {
    /// Saved choice first, then the device language. Anything unrecognised falls back to English.
    static func detect(_ tag: String?) -> String {
        let lower = (tag ?? "").lowercased()
        guard !lower.isEmpty else { return "en" }
        let parts = lower.split(separator: "-").map(String.init)
        let primary = parts.first ?? "en"
        let tail = parts.dropFirst().joined(separator: "-")

        if primary == "zh" {
            return ["hant", "tw", "hk", "mo"].contains(where: { tail.contains($0) }) ? "zhHant" : "zh"
        }
        let map: [String: String] = [
            "en": "en", "es": "es", "vi": "vi", "ko": "ko", "tl": "tl", "fil": "tl",
            "ja": "ja", "hi": "hi", "pt": "pt",
        ]
        return map[primary] ?? "en"
    }

    /// Every tag the device reports, best first. iOS reports these in the user's own order.
    static func detectPreferred() -> String {
        for tag in Locale.preferredLanguages {
            let candidate = detect(tag)
            if candidate != "en" || tag.lowercased().hasPrefix("en") { return candidate }
        }
        return "en"
    }

    static func meta(_ id: String) -> LanguageMeta {
        Languages.all.first { $0.id == id } ?? Languages.all[0]
    }
}
