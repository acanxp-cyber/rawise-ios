import Foundation

struct PeriodTotals {
    var kwh: Double = 0
    var cost: Double = 0
}

struct MonthCost {
    var month: Int
    var kwh: Double = 0
    var cost: Double = 0
}

struct PlanCost {
    var annual: Double = 0
    var kwh: Double = 0
    var months: [MonthCost]
    var byPeriod: [PeriodId: PeriodTotals]

    static func fresh() -> PlanCost {
        PlanCost(
            annual: 0,
            kwh: 0,
            months: (1...12).map { MonthCost(month: $0) },
            byPeriod: Dictionary(uniqueKeysWithValues: PeriodId.allCases.map { ($0, PeriodTotals()) })
        )
    }

    func period(_ id: PeriodId) -> PeriodTotals {
        byPeriod[id] ?? PeriodTotals()
    }
}

func hourOfIndex(_ i: Int) -> Int {
    (i % Intervals.slotsPerDay) / 4
}

func seasonFor(_ plan: Plan, month: Int) -> Season {
    if let match = plan.seasons.first(where: { $0.covers(month) }) { return match }
    // A plan with no season covering the month still has to price it: the first season stands in.
    if let first = plan.seasons.first { return first }
    return Season(months: [1, 12], rates: Rates(offpeak: 0, partial: 0, peak: 0), peak: HourWindow(start: 0, end: 0), partial: [])
}

/// Weekends (and holidays, unmodelled) follow the season's weekend windows when it has any.
func periodAt(_ season: Season, hour: Int, weekend: Bool = false) -> TouPeriod {
    if weekend, let weekendWindows = season.weekend {
        if weekendWindows.peak.contains(hour) { return .peak }
        if weekendWindows.partial.contains(where: { $0.contains(hour) }) { return .partial }
        return .offpeak
    }
    if season.peak.contains(hour) { return .peak }
    if season.partial.contains(where: { $0.contains(hour) }) { return .partial }
    return .offpeak
}

/// Baseline allowance for a day in `month`: summer is June–September, everything else winter.
func baselineFor(_ plan: Plan, month: Int) -> Double {
    let summer = month >= 6 && month <= 9
    if summer || plan.baselineWinterKwhPerDay == nil {
        return plan.baselineKwhPerDay ?? 0
    }
    return plan.baselineWinterKwhPerDay ?? 0
}

/// Cost one series on a two-tier daily baseline. Everything on the meter is tiered together.
private func addTiered(_ target: inout PlanCost, _ series: [Float], _ plan: Plan) {
    let tier1Rate = plan.tier1 ?? 0
    let tier2Rate = plan.tier2 ?? 0
    let slots = Intervals.slotsPerDay

    for day in 0..<Intervals.days {
        var daily = 0.0
        let start = day * slots
        for i in start..<(start + slots) {
            daily += Double(series[i])
        }
        if daily <= 0 { continue }

        let month = Intervals.monthOfDay(day)
        let baseline = baselineFor(plan, month: month)
        let tier1Kwh = min(daily, baseline)
        let tier2Kwh = daily - tier1Kwh
        let cost = tier1Kwh * tier1Rate + tier2Kwh * tier2Rate

        target.kwh += daily
        target.annual += cost
        target.months[month - 1].kwh += daily
        target.months[month - 1].cost += cost
        target.byPeriod[.tier1]?.kwh += tier1Kwh
        target.byPeriod[.tier1]?.cost += tier1Kwh * tier1Rate
        target.byPeriod[.tier2]?.kwh += tier2Kwh
        target.byPeriod[.tier2]?.cost += tier2Kwh * tier2Rate
    }
}

/**
 Cost one series on a plan's seasons. The baseline credit, where the plan has one, applies to the day's
 usage up to the baseline and is spread over the periods in proportion to their kWh.
 */
private func addTou(_ target: inout PlanCost, _ series: [Float], _ plan: Plan, year: Int) {
    guard !plan.seasons.isEmpty else { return }
    let weekdays = Intervals.weekdayTable(year: year)
    let slots = Intervals.slotsPerDay
    let creditPerKwh = plan.baselineCredit ?? 0

    // The period only depends on the hour and whether it is a weekend, so the season is resolved 24 times
    // rather than 35,040. The inner loop then reads an array instead of walking the windows.
    var weekdayPeriods = [TouPeriod](repeating: .offpeak, count: 24)
    var weekendPeriods = [TouPeriod](repeating: .offpeak, count: 24)
    var tableMonth = -1

    for day in 0..<Intervals.days {
        let weekend = !weekdays[day]
        let month = Intervals.monthOfDay(day)
        let season = seasonFor(plan, month: month)
        if month != tableMonth {
            for hour in 0..<24 {
                weekdayPeriods[hour] = periodAt(season, hour: hour, weekend: false)
                weekendPeriods[hour] = periodAt(season, hour: hour, weekend: true)
            }
            tableMonth = month
        }
        let periods = weekend ? weekendPeriods : weekdayPeriods
        let rates = season.rates

        var daily = 0.0
        var cost = 0.0
        var byPeriod: [Double] = [0, 0, 0] // offpeak, partial, peak

        let base = day * slots
        for slot in 0..<slots {
            let i = base + slot
            let kwh = Double(series[i])
            if kwh <= 0 { continue }
            switch periods[slot >> 2] {
            case .offpeak:
                cost += kwh * rates.offpeak
                byPeriod[0] += kwh
            case .partial:
                cost += kwh * rates.partial
                byPeriod[1] += kwh
            case .peak:
                cost += kwh * rates.peak
                byPeriod[2] += kwh
            }
            daily += kwh
        }
        if daily <= 0 { continue }

        let credit = creditPerKwh * min(daily, baselineFor(plan, month: month))
        target.kwh += daily
        target.annual += cost - credit
        target.months[month - 1].kwh += daily
        target.months[month - 1].cost += cost - credit

        for (index, period) in TouPeriod.allCases.enumerated() {
            let kwh = byPeriod[index]
            if kwh <= 0 { continue }
            let rate: Double
            switch period {
            case .offpeak: rate = rates.offpeak
            case .partial: rate = rates.partial
            case .peak: rate = rates.peak
            }
            target.byPeriod[period.periodId]?.kwh += kwh
            target.byPeriod[period.periodId]?.cost += kwh * rate - credit * (kwh / daily)
        }
    }
}

/**
 Everything on one meter is priced together: tiers and baseline credits are worked out on the day's whole
 usage, house and car alike. Only EV-B keeps the car on its own meter.
 */
func costPlan(_ usage: UsageSeries, _ plan: Plan) -> PlanCost {
    var target = PlanCost.fresh()
    var house = [Float](repeating: 0, count: Intervals.count)
    var all = [Float](repeating: 0, count: Intervals.count)
    for i in 0..<Intervals.count {
        let h = usage.base[i] + usage.heat[i]
        house[i] = h
        all[i] = h + usage.ev[i]
    }

    switch plan.kind {
    case .tiered:
        addTiered(&target, all, plan)
    case .evMeter:
        // The parameter `plan` shadows the global `plan(_:)` lookup, so resolve the house plan here.
        let housePlan = plans.first { $0.id == (plan.housePlanId ?? "e1") } ?? plans[0]
        addTiered(&target, house, housePlan)
        addTou(&target, usage.ev, plan, year: usage.year)
    case .tou:
        addTou(&target, all, plan, year: usage.year)
    }
    return target
}

/// To a tenth of a cent: plans differ by less than a whole cent, which rounding would hide.
func cents(_ rate: Double) -> String {
    String(format: "%.1f¢", rate * 100)
}
