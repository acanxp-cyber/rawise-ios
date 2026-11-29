import Foundation

/**
 Dollars are always formatted the American way: that is what the bill on the user's desk looks like,
 whichever language they read the app in. Month names and hours come from the platform.
 */
enum Fmt {
    private static let usd0: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = "USD"
        formatter.locale = Locale(identifier: "en_US")
        formatter.maximumFractionDigits = 0
        return formatter
    }()

    private static let usd2: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = "USD"
        formatter.locale = Locale(identifier: "en_US")
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 2
        return formatter
    }()

    private static let whole: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.locale = Locale(identifier: "en_US")
        formatter.maximumFractionDigits = 0
        return formatter
    }()

    static func money(_ value: Double) -> String {
        usd0.string(from: NSNumber(value: value)) ?? "$\(Int(value.rounded()))"
    }

    static func moneyCents(_ value: Double) -> String {
        usd2.string(from: NSNumber(value: value)) ?? "$\(value)"
    }

    static func wholeNumber(_ value: Double) -> String {
        whole.string(from: NSNumber(value: value)) ?? "\(Int(value.rounded()))"
    }

    static func kwh(_ value: Double) -> String {
        "\(wholeNumber(value)) kWh"
    }

    static func percent(_ part: Double, _ total: Double) -> String {
        if total <= 0 { return "0%" }
        return "\(Int((part / total * 100).rounded()))%"
    }

    static func monthNames(_ lang: String = L.lang, long: Bool = false) -> [String] {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: LanguagePicker.meta(lang).locale)
        formatter.timeZone = TimeZone(identifier: "UTC")
        return (long ? formatter.monthSymbols : formatter.shortMonthSymbols) ?? []
    }

    /// Noon and midnight carry their own marker, as on the utility's own tariff sheets.
    private static func chineseDayPart(_ hour: Int) -> String {
        switch hour {
        case ..<6: return "凌晨"
        case 6..<12: return "上午"
        case 12: return "中午"
        case 13..<18: return "下午"
        default: return "晚上"
        }
    }

    static func hourLabel(_ hour: Int, lang: String = L.lang) -> String {
        let h = ((hour % 24) + 24) % 24
        if lang == "zh" || lang == "zhHant" {
            let dot = lang == "zhHant" ? "點" : "点"
            if h == 0 { return "凌晨12\(dot)" }
            let twelve = h % 12 == 0 ? 12 : h % 12
            return "\(chineseDayPart(h))\(twelve)\(dot)"
        }

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: LanguagePicker.meta(lang).locale)
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "h a"
        var components = DateComponents()
        components.year = 2021
        components.month = 1
        components.day = 15
        components.hour = h
        let date = Intervals.gregorian.date(from: components) ?? Date()
        // Some locales put a narrow no-break space before AM/PM; it looks like a space but is not one.
        return formatter.string(from: date)
            .replacingOccurrences(of: "\u{202F}", with: " ")
            .replacingOccurrences(of: "\u{00A0}", with: " ")
    }

    static func hoursLabel(_ window: HourWindow) -> String {
        "\(hourLabel(window.start))–\(hourLabel(window.end))"
    }

    static func monthsLabel(_ months: [Int]) -> String {
        guard months.count == 2 else { return "" }
        let long = monthNames(long: true)
        if months[0] == 1 && months[1] == 12 { return L.s("common.allYear") }
        if months[0] == months[1] { return long[months[0] - 1] }
        return "\(long[months[0] - 1])–\(long[months[1] - 1])"
    }

    static func monthRange(_ from: Int, _ to: Int) -> String {
        let long = monthNames(long: true)
        return L.f("monthRange", ["a": long[from - 1], "b": long[to - 1]])
    }

    /// Rate per kWh, to a tenth of a cent.
    static func price(_ rate: Double) -> String {
        cents(rate)
    }
}
