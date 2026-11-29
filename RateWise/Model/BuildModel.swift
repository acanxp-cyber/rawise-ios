import Foundation

enum AlertTone {
    case saving, cost, info
}

struct Alert: Identifiable {
    let id: String
    let tone: AlertTone
    /// Evaluated when the row is drawn, so switching language re-reads it in the new one.
    let title: () -> String
    let body: () -> String
}

struct BestOption {
    var planId: String
    var planName: String
    var annual: Double
    /// True when the price depends on moving car charging overnight.
    var needsOvernightCharging: Bool
}

struct Model {
    var usage: UsageSeries
    var data: DataMeta
    var annualKwh: Double
    var costs: [String: PlanCost]
    /// Costs with the car charging from midnight.
    var overnightCosts: [String: PlanCost]
    /// False for plans this home has no qualifying technology for.
    var open: [String: Bool]
    var currentPlanId: String
    var current: PlanCost
    var best: BestOption
    var savings: Double
    var alerts: [Alert]
}

private let overnightHour = 0
private let recentDayCount = 30

func buildUsage(_ data: DataSource, _ profile: HomeProfile) -> UsageSeries {
    switch data {
    case .file(let file): return usageFromFile(file.data, profile)
    case .manual(let monthlyKwh): return usageFromMonths(monthlyKwh, profile)
    case .sample: return generateUsage(profile)
    }
}

func describeData(_ usage: UsageSeries, _ data: DataSource) -> DataMeta {
    var dayCount = 0
    var months: [Int] = []
    var currentMonth = 0

    for day in 0..<Intervals.days where usage.days[day] != 0 {
        dayCount += 1
        let month = Intervals.monthOfDay(day)
        if month != currentMonth {
            months.append(month)
            currentMonth = month
        }
    }

    var meta = DataMeta(
        kind: data.kind,
        coverage: Double(dayCount) / Double(Intervals.days),
        months: months,
        splitsHeat: data.kind != .file
    )
    if case .file(let file) = data {
        meta.fileName = file.fileName
        meta.from = file.data.from
        meta.to = file.data.to
        meta.intervalMinutes = file.data.intervalMinutes
    }
    return meta
}

/// The most recent `count` days that hold a reading, newest first.
private func recentDays(_ days: [UInt8], count: Int) -> [Int] {
    var out: [Int] = []
    var day = Intervals.days - 1
    while day >= 0 && out.count < count {
        if days[day] != 0 { out.append(day) }
        day -= 1
    }
    return out
}

private func peakChargingRecently(_ usage: UsageSeries, planId: String) -> (days: Int, extra: Double, lastMonth: Int) {
    let plan = plan(planId)
    let recent = recentDays(usage.days, count: recentDayCount)
    let lastMonth = recent.isEmpty ? 12 : Intervals.monthOfDay(recent[0])
    if plan.seasons.isEmpty || recent.isEmpty { return (0, 0, lastMonth) }

    var touched = 0
    var extra = 0.0
    for day in recent {
        var touchedPeak = false
        let season = seasonFor(plan, month: Intervals.monthOfDay(day))
        for slot in 0..<Intervals.slotsPerDay {
            let i = day * Intervals.slotsPerDay + slot
            let kwh = Double(usage.ev[i])
            if kwh <= 0 { continue }
            if periodAt(season, hour: hourOfIndex(i)) == .peak {
                touchedPeak = true
                extra += kwh * (season.rates.peak - season.rates.offpeak)
            }
        }
        if touchedPeak { touched += 1 }
    }
    return (touched, extra, lastMonth)
}

private func heatInPeak(_ usage: UsageSeries, planId: String) -> Double {
    let plan = plan(planId)
    if plan.seasons.isEmpty { return 0 }
    var inPeak = 0.0
    var total = 0.0
    for i in 0..<(31 * Intervals.slotsPerDay) {
        let kwh = Double(usage.heat[i])
        if kwh <= 0 { continue }
        total += kwh
        let season = seasonFor(plan, month: 1)
        if periodAt(season, hour: hourOfIndex(i)) == .peak { inPeak += kwh }
    }
    return total > 0 ? inPeak / total : 0
}

private func buildAlerts(_ profile: HomeProfile, _ model: Model) -> [Alert] {
    var alerts: [Alert] = []
    let currentPlan = plan(model.currentPlanId)
    let hasOvernightOption = model.best.needsOvernightCharging

    if model.savings > 1 {
        let bestPlan = plan(model.best.planId)
        alerts.append(
            Alert(
                id: "switch",
                tone: .saving,
                title: {
                    L.f("alert.switch.title", ["plan": bestPlan.name, "v": Fmt.money(model.savings)])
                },
                body: {
                    L.f("alert.switch.body", [
                        "cur": Fmt.money(model.current.annual / 12),
                        "curPlan": currentPlan.name,
                        "plan": bestPlan.name,
                        "best": Fmt.money(model.best.annual / 12),
                        "tail": hasOvernightOption ? L.s("alert.withOvernightTail") : "",
                    ])
                }
            )
        )
    }

    if profile.ev {
        if currentPlan.kind == .tiered {
            alerts.append(
                Alert(
                    id: "time-does-not-matter",
                    tone: .info,
                    title: { L.f("alert.time.title", ["plan": currentPlan.name]) },
                    body: { L.s("alert.time.body") }
                )
            )
        } else {
            let recent = peakChargingRecently(model.usage, planId: model.currentPlanId)
            if recent.days == 0 {
                alerts.append(
                    Alert(
                        id: "already-offpeak",
                        tone: .info,
                        title: { L.s("alert.already.title") },
                        body: { L.s("alert.already.body") }
                    )
                )
            } else {
                alerts.append(
                    Alert(
                        id: "peak-charging",
                        tone: .cost,
                        title: { L.f("alert.peak.title", ["days": String(recent.days)]) },
                        body: {
                            L.f("alert.peak.body", [
                                "v": Fmt.money(recent.extra),
                                "month": Fmt.monthNames(long: true)[recent.lastMonth - 1],
                            ])
                        }
                    )
                )
            }
        }
    }

    if profile.heatPump && !currentPlan.seasons.isEmpty && model.data.splitsHeat {
        let share = heatInPeak(model.usage, planId: model.currentPlanId)
        if share >= 0.25 {
            alerts.append(
                Alert(
                    id: "heat-in-peak",
                    tone: .cost,
                    title: { L.s("alert.heat.title") },
                    body: {
                        let peakStart = currentPlan.seasons[0].peak.start
                        return L.f("alert.heat.body", [
                            "share": Fmt.percent(share, 1),
                            "month": Fmt.monthNames(long: true)[0],
                            "when": L.s(peakStart > 12 ? "when.evening" : "when.afternoon"),
                        ])
                    }
                )
            )
        }
    }

    if alerts.isEmpty {
        alerts.append(
            Alert(
                id: "all-clear",
                tone: .info,
                title: { L.s("alert.clear.title") },
                body: { L.s("alert.clear.body") }
            )
        )
    }

    return alerts
}

func buildModel(profile: HomeProfile, currentPlanId: String, data: DataSource) -> Model {
    let usage = buildUsage(data, profile)
    let annualKwh = totalKwh(usage.base) + totalKwh(usage.heat) + totalKwh(usage.ev)

    var costs: [String: PlanCost] = [:]
    var overnightCosts: [String: PlanCost] = [:]
    var open: [String: Bool] = [:]

    let overnightUsage = (profile.ev && profile.chargeStartHour != overnightHour)
        ? shiftEv(usage, startHour: overnightHour, chargerKw: profile.chargerKw)
        : usage

    var best = BestOption(
        planId: currentPlanId,
        planName: plan(currentPlanId).name,
        annual: .infinity,
        needsOvernightCharging: false
    )

    for candidate in plans {
        let cost = costPlan(usage, candidate)
        costs[candidate.id] = cost
        overnightCosts[candidate.id] = profile.ev ? costPlan(overnightUsage, candidate) : cost
        let isOpen = planOpenTo(candidate, profile)
        open[candidate.id] = isOpen
        if !isOpen { continue }

        if cost.annual < best.annual {
            best = BestOption(planId: candidate.id, planName: candidate.name, annual: cost.annual, needsOvernightCharging: false)
        }
        if let overnight = overnightCosts[candidate.id], overnight.annual < best.annual {
            best = BestOption(planId: candidate.id, planName: candidate.name, annual: overnight.annual, needsOvernightCharging: true)
        }
    }

    let current = costs[currentPlanId] ?? PlanCost.fresh()

    var model = Model(
        usage: usage,
        data: describeData(usage, data),
        annualKwh: annualKwh,
        costs: costs,
        overnightCosts: overnightCosts,
        open: open,
        currentPlanId: currentPlanId,
        current: current,
        best: best,
        savings: max(0, current.annual - best.annual),
        alerts: []
    )
    model.alerts = buildAlerts(profile, model)
    return model
}

/// The cost shown for a plan, given whether the car is charged overnight.
func shownCost(_ model: Model, planId: String, overnight: Bool) -> PlanCost {
    (overnight ? model.overnightCosts[planId] : model.costs[planId]) ?? PlanCost.fresh()
}
