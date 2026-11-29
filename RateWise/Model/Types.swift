import Foundation

/// The periods a time-of-use plan prices by.
enum TouPeriod: String, CaseIterable {
    case offpeak, partial, peak

    /// The matching reporting bucket. The raw values line up by construction.
    var periodId: PeriodId { PeriodId(rawValue: rawValue) ?? .offpeak }
}

/// Every bucket a cost can be reported in: the three time-of-use periods and the two tiers.
enum PeriodId: String, CaseIterable {
    case offpeak, partial, peak, tier1, tier2
}

/// An hour range, `[start, end)`.
struct HourWindow: Codable, Hashable {
    var start: Int
    var end: Int

    func contains(_ hour: Int) -> Bool { hour >= start && hour < end }
}

struct Windows: Codable, Hashable {
    var peak: HourWindow
    var partial: [HourWindow]
}

struct Rates: Codable, Hashable {
    var offpeak: Double
    var partial: Double
    var peak: Double
}

/// A season: the months it covers and how it prices each hour.
struct Season: Codable, Hashable {
    /// Inclusive month range, 1–12. A range that wraps (11 → 5) is allowed.
    var months: [Int]
    var rates: Rates
    var peak: HourWindow
    var partial: [HourWindow]
    /// Saturdays and Sundays. Absent means the weekday windows apply every day.
    var weekend: Windows?

    func covers(_ month: Int) -> Bool {
        guard months.count == 2 else { return false }
        let start = months[0]
        let end = months[1]
        return start <= end ? month >= start && month <= end : month >= start || month <= end
    }
}

enum Tech: String, Codable {
    case ev, heatPump
}

enum PlanKind: String, Codable {
    case tiered, tou, evMeter
}

struct Plan: Identifiable, Hashable {
    let id: String
    /// Official tariff name, never translated: it is what the bill says.
    let name: String
    let kind: PlanKind
    /// Key into the string table for the one-line explanation.
    let summaryKey: String
    var tier1: Double?
    var tier2: Double?
    /// kWh a day at Tier 1, summer (June–September) and winter.
    var baselineKwhPerDay: Double?
    var baselineWinterKwhPerDay: Double?
    /// Per-kWh credit on the day's usage within the baseline.
    var baselineCredit: Double?
    var seasons: [Season]
    /// For EV-meter plans: the plan the house stays on.
    var housePlanId: String?
    /// Open only to homes that have at least one of these. Empty means open to all.
    var requires: [Tech]?
}

struct HomeProfile: Codable, Hashable {
    var ev: Bool
    var evMilesPerYear: Double
    /// Nightly ceiling used when the home's own data is loaded and miles mean nothing.
    var evKwhPerNight: Double
    var chargeStartHour: Int
    var chargerKw: Double
    var heatPump: Bool
}

struct UsageSeries {
    var base: [Float]
    var heat: [Float]
    var ev: [Float]
    /// The calendar year the days of the week follow.
    var year: Int
    /// 1 for each day-of-year that holds a reading.
    var days: [UInt8]

    static func blank(year: Int) -> UsageSeries {
        UsageSeries(
            base: [Float](repeating: 0, count: Intervals.count),
            heat: [Float](repeating: 0, count: Intervals.count),
            ev: [Float](repeating: 0, count: Intervals.count),
            year: year,
            days: [UInt8](repeating: 0, count: Intervals.days)
        )
    }
}

enum GreenButtonWarning: String, Codable, CaseIterable {
    case hourly, gaps, short, multiYear
}

struct GreenButtonData: Codable {
    var fileName: String
    var intervalMinutes: Int?
    /// ISO dates, YYYY-MM-DD.
    var from: String?
    var to: String?
    /// Interval rows read.
    var rows: Int
    var years: [Int]
    /// kWh in each 15-minute slot of the model year, averaged over the years in the file.
    var kwh: [Float]
    /// 1 where at least one interval landed.
    var seen: [UInt8]
    var daySeen: [UInt8]
    var totalKwh: Double
    var warnings: [GreenButtonWarning]
}

/// Where the usage behind every figure comes from.
enum DataSource: Codable, Hashable {
    case sample
    case file(GreenButtonFile)
    case manual(monthlyKwh: [Double])

    var kind: DataSourceKind {
        switch self {
        case .sample: return .sample
        case .file: return .file
        case .manual: return .manual
        }
    }
}

/// The file source, split out so `DataSource` can stay `Hashable`.
struct GreenButtonFile: Codable, Hashable {
    var fileName: String
    var data: GreenButtonData

    static func == (lhs: GreenButtonFile, rhs: GreenButtonFile) -> Bool {
        lhs.fileName == rhs.fileName
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(fileName)
    }
}

extension GreenButtonData: Hashable {
    static func == (lhs: GreenButtonData, rhs: GreenButtonData) -> Bool {
        lhs.fileName == rhs.fileName && lhs.rows == rhs.rows
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(fileName)
        hasher.combine(rows)
    }
}

enum DataSourceKind: String, Codable {
    case sample, file, manual
}

/// A house the user owns or pays for. Each keeps its own usage file and its own current plan, because
/// a rental in another city is on another plan and has its own meter.
struct Home: Codable, Identifiable, Hashable {
    var id: String
    var label: String
    var profile: HomeProfile
    var currentPlanId: String
    var data: DataSource
}

struct DataMeta {
    var kind: DataSourceKind
    var fileName: String?
    var from: String?
    var to: String?
    var intervalMinutes: Int?
    /// Share of the 365 days that hold data, 0–1.
    var coverage: Double
    /// Months (1–12) with at least one day of data.
    var months: [Int]
    /// True only for the built-in sample, where heating is generated separately.
    var splitsHeat: Bool
}

enum AppPage: String, CaseIterable, Identifiable {
    case overview, homes, plans, usage, alerts, data, settings, pricing, legal

    var id: String { rawValue }

    var titleKey: String { "page.\(rawValue)" }

    /// The five that own a tab. The rest are reached from a tab.
    static let tabs: [AppPage] = [.overview, .homes, .plans, .data, .settings]
}
