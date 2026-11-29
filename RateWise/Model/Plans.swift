import Foundation

enum Utility {
    static let name = "Pacific Gas & Electric"
    static let short = "PG&E"
    static let city = "Berkeley, CA"
    static let zip = "94710"
}

/// PG&E's bundled prices as published on its tariff sheets, in effect from this date.
let ratesAsOf = "June 1, 2026"

/// Baseline allowance for Territory P, basic service: kWh a day in summer (June–September) and winter.
private let baselineSummer = 13.5
private let baselineWinter = 11.0

private func season(
    _ months: [Int],
    _ rates: Rates,
    peak: HourWindow,
    partial: [HourWindow] = [],
    weekend: Windows? = nil
) -> Season {
    Season(months: months, rates: rates, peak: peak, partial: partial, weekend: weekend)
}

private let summer = [6, 9] // June–September
private let winter = [10, 5] // October–May
private let evSummer = [5, 10] // May–October
private let evWinter = [11, 4] // November–April

private let everyEvening = HourWindow(start: 16, end: 21)
private let threePeriodPeak = HourWindow(start: 16, end: 21)
private let threePeriodPartial = [HourWindow(start: 15, end: 16), HourWindow(start: 21, end: 24)]
private let weekdayEvening = HourWindow(start: 17, end: 20)
private let offAllDay = HourWindow(start: 0, end: 0)
private let evWeekdayPeak = HourWindow(start: 14, end: 21)
private let evWeekdayPartial = [HourWindow(start: 7, end: 14), HourWindow(start: 21, end: 23)]
private let evWeekend = Windows(peak: HourWindow(start: 15, end: 19), partial: [])

let plans: [Plan] = [
    Plan(
        id: "e1",
        name: "E-1",
        kind: .tiered,
        summaryKey: "plan.e1.summary",
        tier1: 0.32561,
        tier2: 0.40702,
        baselineKwhPerDay: baselineSummer,
        baselineWinterKwhPerDay: baselineWinter,
        seasons: []
    ),
    Plan(
        id: "etouc",
        name: "E-TOU-C",
        kind: .tou,
        summaryKey: "plan.etouc.summary",
        baselineKwhPerDay: baselineSummer,
        baselineWinterKwhPerDay: baselineWinter,
        baselineCredit: 0.0814,
        seasons: [
            season(summer, Rates(offpeak: 0.3994, partial: 0.3994, peak: 0.5224), peak: everyEvening),
            season(winter, Rates(offpeak: 0.36757, partial: 0.36757, peak: 0.39757), peak: everyEvening),
        ]
    ),
    Plan(
        id: "etoud",
        name: "E-TOU-D",
        kind: .tou,
        summaryKey: "plan.etoud.summary",
        seasons: [
            season(
                summer,
                Rates(offpeak: 0.342, partial: 0.342, peak: 0.477),
                peak: weekdayEvening,
                weekend: Windows(peak: offAllDay, partial: [])
            ),
            season(
                winter,
                Rates(offpeak: 0.349, partial: 0.349, peak: 0.387),
                peak: weekdayEvening,
                weekend: Windows(peak: offAllDay, partial: [])
            ),
        ]
    ),
    Plan(
        id: "eelec",
        name: "E-ELEC",
        kind: .tou,
        summaryKey: "plan.eelec.summary",
        seasons: [
            season(summer, Rates(offpeak: 0.33358, partial: 0.39026, peak: 0.55214), peak: threePeriodPeak, partial: threePeriodPartial),
            season(winter, Rates(offpeak: 0.28468, partial: 0.29854, peak: 0.32063), peak: threePeriodPeak, partial: threePeriodPartial),
        ],
        requires: [.ev, .heatPump]
    ),
    Plan(
        id: "ev2a",
        name: "EV2-A",
        kind: .tou,
        summaryKey: "plan.ev2a.summary",
        seasons: [
            season(summer, Rates(offpeak: 0.22558, partial: 0.4276, peak: 0.53809), peak: threePeriodPeak, partial: threePeriodPartial),
            season(winter, Rates(offpeak: 0.22558, partial: 0.39428, peak: 0.41099), peak: threePeriodPeak, partial: threePeriodPartial),
        ],
        requires: [.ev, .heatPump]
    ),
    Plan(
        id: "evb",
        name: "EV-B",
        kind: .evMeter,
        summaryKey: "plan.evb.summary",
        housePlanId: "e1",
        seasons: [
            season(
                evSummer,
                Rates(offpeak: 0.26465, partial: 0.3772, peak: 0.62131),
                peak: evWeekdayPeak,
                partial: evWeekdayPartial,
                weekend: evWeekend
            ),
            season(
                evWinter,
                Rates(offpeak: 0.23504, partial: 0.30677, peak: 0.43878),
                peak: evWeekdayPeak,
                partial: evWeekdayPartial,
                weekend: evWeekend
            ),
        ],
        requires: [.ev]
    ),
]

func plan(_ id: String) -> Plan {
    plans.first { $0.id == id } ?? plans[0]
}

/// A closed plan is one the home has no qualifying technology for.
func planOpenTo(_ plan: Plan, _ profile: HomeProfile) -> Bool {
    guard let requires = plan.requires, !requires.isEmpty else { return true }
    return requires.contains { tech in
        switch tech {
        case .ev: return profile.ev
        case .heatPump: return profile.heatPump
        }
    }
}
