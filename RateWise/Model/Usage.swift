import Foundation

private let kwhPerMile = 0.25
private let baseKwhPerDay = 17.0
let sampleYear = 2026

/// Roughly how much of a home's base load falls in each hour. Sums to 24.
private let baseShape: [Double] = [
    0.55, 0.5, 0.48, 0.47, 0.5, 0.6, 0.8, 1.1, 1.25, 1.1, 1.0, 1.0, 1.05, 1.0, 0.98, 1.0, 1.08, 1.2,
    1.35, 1.4, 1.3, 1.15, 0.95, 0.75,
]
private let heatShape: [Double] = [
    0.7, 0.7, 0.7, 0.7, 0.75, 0.8, 0.9, 0.95, 0.85, 0.8, 0.75, 0.72, 0.7, 0.72, 0.75, 0.82, 0.95, 1.15,
    1.35, 1.45, 1.35, 1.15, 0.95, 0.8,
]
private let coolShape: [Double] = [
    0.5, 0.5, 0.5, 0.5, 0.5, 0.55, 0.6, 0.65, 0.7, 0.8, 0.9, 1.0, 1.1, 1.2, 1.35, 1.45, 1.5, 1.45, 1.35,
    1.25, 1.1, 0.9, 0.7, 0.55,
]

/// The same generator the web build uses, so a given profile produces the same sample home.
private struct Mulberry32 {
    private var a: UInt32

    init(seed: UInt32) { a = seed }

    mutating func next() -> Double {
        a = a &+ 0x6d2b_79f5
        var t = a
        t = (t ^ (t >> 15)) &* (t | 1)
        t ^= t &+ ((t ^ (t >> 7)) &* (t | 61))
        return Double(t ^ (t >> 14)) / 4_294_967_296.0
    }
}

/// Adding a Double to a Float buffer the way a Float32Array does: compute wide, store narrow.
@inline(__always)
private func add(_ buffer: inout [Float], _ index: Int, _ value: Double) {
    buffer[index] = Float(Double(buffer[index]) + value)
}

private func spreadDay(_ target: inout [Float], day: Int, shape: [Double], totalKwh: Double) {
    let total = shape.reduce(0, +)
    let base = day * Intervals.slotsPerDay
    for hour in 0..<24 {
        let perSlot = totalKwh * shape[hour] / total / 4
        for slot in 0..<4 {
            add(&target, base + hour * 4 + slot, perSlot)
        }
    }
}

/// Charge a car from `startHour` until `kwh` is delivered. May run past midnight.
private func charge(_ target: inout [Float], day: Int, startHour: Int, kwh: Double, kw: Double) {
    var remaining = kwh
    var slot = day * Intervals.slotsPerDay + startHour * 4
    let step = kw / 4
    while remaining > 1e-9 && slot < Intervals.count {
        let delivered = min(step, remaining)
        add(&target, slot, delivered)
        remaining -= delivered
        slot += 1
    }
}

/**
 A plausible home: seasonal base load, a heat pump's heating and cooling, and a car charged from
 `profile.chargeStartHour`. Weekdays and weekends differ. Deterministic for a given profile.
 */
private func shapeUsage(_ profile: HomeProfile, evKwhPerDay: Double, year: Int) -> UsageSeries {
    var series = UsageSeries.blank(year: year)
    for day in 0..<Intervals.days { series.days[day] = 1 }
    var random = Mulberry32(seed: 20_261_129)

    for day in 0..<Intervals.days {
        let phase = 2 * Double.pi * Double(day - 15) / Double(Intervals.days)
        let season = 1 + 0.08 * cos(phase)
        let noise = 1 + (random.next() - 0.5) * 0.24
        let weekday = Intervals.isWeekday(day: day, year: year) ? 1.0 : 1.1
        spreadDay(&series.base, day: day, shape: baseShape, totalKwh: baseKwhPerDay * season * noise * weekday)

        if profile.heatPump {
            let heating = pow(max(0, cos(phase)), 1.5)
            let cooling = pow(max(0, -cos(phase)), 3)
            let heatNoise = 1 + (random.next() - 0.5) * 0.3
            if heating > 0.02 { spreadDay(&series.heat, day: day, shape: heatShape, totalKwh: 8 * heating * heatNoise) }
            if cooling > 0.02 { spreadDay(&series.heat, day: day, shape: coolShape, totalKwh: 4.5 * cooling * heatNoise) }
        }

        if profile.ev {
            let commute = Intervals.isWeekday(day: day, year: year) ? 1.25 : 0.6
            let tripNoise = 1 + (random.next() - 0.5) * 0.5
            charge(
                &series.ev,
                day: day,
                startHour: profile.chargeStartHour,
                kwh: evKwhPerDay * commute * tripNoise,
                kw: profile.chargerKw
            )
        }
    }

    return series
}

func generateUsage(_ profile: HomeProfile) -> UsageSeries {
    shapeUsage(profile, evKwhPerDay: profile.evMilesPerYear / Double(Intervals.days) * kwhPerMile, year: sampleYear)
}

func totalKwh(_ series: [Float]) -> Double {
    var total = 0.0
    for value in series { total += Double(value) }
    return total
}

func scaleRange(_ target: inout [Float], from: Int, to: Int, factor: Double) {
    guard from < to else { return }
    for i in from..<to {
        target[i] = Float(Double(target[i]) * factor)
    }
}

/// kWh a home typically draws in each hour: the median slot reading times four. Robust to the odd big night.
private func hourFloors(_ total: [Float]) -> [Double] {
    var values = [[Float]](repeating: [], count: 24)
    for i in 0..<total.count where total[i] > 0 {
        values[hourOfIndex(i)].append(total[i])
    }
    return values.map { list in
        if list.isEmpty { return 0 }
        return Double(list.sorted()[list.count / 2]) * 4
    }
}

/**
 The car's share of a whole-home meter. A charging night shows as power at or above half the charger's
 rating, so a night without charging contributes nothing. Each night stops at the lesser of `kwhPerNight`
 and the first slot that drops below that level.
 */
func extractEv(_ total: [Float], startHour: Int, kwhPerNight: Double, chargerKw: Double) -> [Float] {
    var ev = [Float](repeating: 0, count: Intervals.count)
    if kwhPerNight <= 0 || chargerKw <= 0 { return ev }
    let charging = (chargerKw / 4) * 0.5

    for day in 0..<Intervals.days {
        var left = kwhPerNight
        var slot = day * Intervals.slotsPerDay + startHour * 4
        let stop = min(slot + 14 * 4, Intervals.count)
        while left > 1e-9 && slot < stop {
            if Double(total[slot]) < charging { break }
            let take = min(left, Double(total[slot]))
            ev[slot] = Float(take)
            left -= take
            slot += 1
        }
    }
    return ev
}

struct EvGuess {
    /// False when no hour stands out as charging; the figures are then meaningless.
    var found: Bool
    var startHour: Int
    var kwhPerNight: Double
}

/// A first guess at charging time and size, read from the tallest typical hour of the day.
func inferEv(_ total: [Float]) -> EvGuess {
    let floors = hourFloors(total)
    var startHour = 0
    for hour in 1..<24 where floors[hour] > floors[startHour] {
        startHour = hour
    }
    let typicalHour = floors[startHour]
    if typicalHour < 2 { return EvGuess(found: false, startHour: startHour, kwhPerNight: 0) }

    var blocks: [Double] = []
    let threshold = typicalHour * 0.5
    for day in 0..<Intervals.days {
        var block = 0.0
        var any = false
        for step in 0..<8 {
            let hour = (startHour + step) % 24
            var energy = 0.0
            for s in 0..<4 {
                energy += Double(total[day * Intervals.slotsPerDay + hour * 4 + s])
            }
            if energy < threshold { break }
            block += energy
            any = true
        }
        if any { blocks.append(block) }
    }
    blocks.sort()
    let median = blocks.isEmpty ? 0 : blocks[blocks.count / 2]
    return EvGuess(found: median >= 2, startHour: startHour, kwhPerNight: median)
}

/// The same home with the car charging from `startHour` instead. Each day's car energy is kept, only its hour moves.
func shiftEv(_ series: UsageSeries, startHour: Int, chargerKw: Double) -> UsageSeries {
    var out = UsageSeries.blank(year: series.year)
    out.days = series.days
    out.base = series.base
    out.heat = series.heat

    for day in 0..<Intervals.days {
        var energy = 0.0
        let base = day * Intervals.slotsPerDay
        for slot in 0..<Intervals.slotsPerDay {
            energy += Double(series.ev[base + slot])
        }
        charge(&out.ev, day: day, startHour: startHour, kwh: energy, kw: chargerKw)
    }
    return out
}

/// A real export: the whole house on one meter, with the car separated by the user's own figures.
func usageFromFile(_ data: GreenButtonData, _ profile: HomeProfile) -> UsageSeries {
    var series = UsageSeries.blank(year: data.years.last ?? sampleYear)
    series.days = data.daySeen
    let ev = profile.ev
        ? extractEv(data.kwh, startHour: profile.chargeStartHour, kwhPerNight: profile.evKwhPerNight, chargerKw: profile.chargerKw)
        : nil

    for i in 0..<Intervals.count {
        series.base[i] = max(0, data.kwh[i] - (ev?[i] ?? 0))
    }
    if let ev { series.ev = ev }
    return series
}

/**
 Twelve bills and no interval data: a typical daily pattern is scaled to each month's total. The car keeps
 its nightly figure unless that would leave less than 40% of the month to the house.
 */
func usageFromMonths(_ monthlyKwh: [Double], _ profile: HomeProfile) -> UsageSeries {
    var series = shapeUsage(profile, evKwhPerDay: profile.ev ? profile.evKwhPerNight : 0, year: sampleYear)
    for day in 0..<Intervals.days { series.days[day] = 0 }

    var day = 0
    for month in 1...12 {
        let length = Intervals.daysIn(month: month)
        let from = day * Intervals.slotsPerDay
        let to = (day + length) * Intervals.slotsPerDay
        let target = max(0, month - 1 < monthlyKwh.count ? monthlyKwh[month - 1] : 0)

        var evTotal = 0.0
        var houseTotal = 0.0
        for i in from..<to {
            evTotal += Double(series.ev[i])
            houseTotal += Double(series.base[i]) + Double(series.heat[i])
        }

        let evScale = evTotal > 0 ? min(1, target / evTotal, target * 0.6 / evTotal) : 0
        let houseScale = houseTotal > 0 ? (target - evTotal * evScale) / houseTotal : 0

        scaleRange(&series.ev, from: from, to: to, factor: evScale)
        scaleRange(&series.base, from: from, to: to, factor: houseScale)
        scaleRange(&series.heat, from: from, to: to, factor: houseScale)
        if target > 0 {
            for i in day..<(day + length) { series.days[i] = 1 }
        }
        day += length
    }
    return series
}

/// Average power in kW for each hour, weekdays only, within one month.
func hourlyProfile(_ series: UsageSeries, month: Int) -> (base: [Double], heat: [Double], ev: [Double]) {
    var base = [Double](repeating: 0, count: 24)
    var heat = [Double](repeating: 0, count: 24)
    var ev = [Double](repeating: 0, count: 24)
    var days = 0

    for day in 0..<Intervals.days {
        if Intervals.monthOfDay(day) != month || series.days[day] == 0 { continue }
        if !Intervals.isWeekday(day: day, year: series.year) { continue }
        days += 1
        for hour in 0..<24 {
            for slot in 0..<4 {
                let i = day * Intervals.slotsPerDay + hour * 4 + slot
                base[hour] += Double(series.base[i]) / 4
                heat[hour] += Double(series.heat[i]) / 4
                ev[hour] += Double(series.ev[i]) / 4
            }
        }
    }

    guard days > 0 else { return (base, heat, ev) }
    let n = Double(days)
    return (base.map { $0 / n }, heat.map { $0 / n }, ev.map { $0 / n })
}
