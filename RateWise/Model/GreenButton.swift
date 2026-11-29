import Foundation

enum GreenButtonErrorCode: String, Error {
    case notGreenButton, noIntervals, wrongUnits, tooCoarse, unreadable
}

struct GreenButtonError: LocalizedError {
    let code: GreenButtonErrorCode

    var errorDescription: String? {
        L.s("err.\(code.rawValue)")
    }
}

private let maxChars = 40_000_000

private struct DateParts {
    var year: Int
    var month: Int
    var day: Int

    var order: Int { year * 400 + month * 32 + day }
}

private let isoFormatter: (DateParts) -> String = { parts in
    String(format: "%04d-%02d-%02d", parts.year, parts.month, parts.day)
}

private func validDate(year: Int, month: Int, day: Int) -> DateParts? {
    guard year >= 1990, year <= 2200, month >= 1, month <= 12, day >= 1, day <= 31 else { return nil }
    var components = DateComponents()
    components.year = year
    components.month = month
    components.day = day
    guard let probe = Intervals.gregorian.date(from: components) else { return nil }
    let check = Intervals.gregorian.dateComponents([.year, .month, .day], from: probe)
    guard check.year == year, check.month == month, check.day == day else { return nil }
    return DateParts(year: year, month: month, day: day)
}

/// Accepts YYYY-MM-DD, M/D/YYYY (what PG&E exports) and D/M/YYYY when the first number cannot be a month.
private func parseDate(_ raw: String) -> DateParts? {
    let text = raw.trimmingCharacters(in: .whitespaces)
    if text.contains("-") {
        let parts = text.split(separator: "-", maxSplits: 3, omittingEmptySubsequences: false)
        if parts.count >= 3, let year = Int(parts[0]), let month = Int(parts[1].prefix(while: { $0.isNumber })),
           let day = Int(parts[2].prefix(while: { $0.isNumber })) {
            return validDate(year: year, month: month, day: day)
        }
        return nil
    }
    let parts = text.split(separator: "/", maxSplits: 3, omittingEmptySubsequences: false)
    guard parts.count >= 3, let a = Int(parts[0].prefix(while: { $0.isNumber })),
          let b = Int(parts[1].prefix(while: { $0.isNumber })),
          let year = Int(parts[2].prefix(while: { $0.isNumber })) else { return nil }
    return a > 12 ? validDate(year: year, month: b, day: a) : validDate(year: year, month: a, day: b)
}

/// Minutes past midnight. `24:00` is accepted for an end time.
private func parseMinutes(_ raw: String) -> Int? {
    let text = raw.trimmingCharacters(in: .whitespaces).uppercased()
    if text.hasSuffix("AM") || text.hasSuffix("PM") {
        let isPM = text.hasSuffix("PM")
        let clock = text.dropLast(2).trimmingCharacters(in: .whitespaces)
        let parts = clock.split(separator: ":")
        guard parts.count >= 2, let rawHour = Int(parts[0]), let minute = Int(parts[1].prefix(while: { $0.isNumber })) else {
            return nil
        }
        var hour = rawHour % 12
        if isPM { hour += 12 }
        return hour * 60 + minute
    }
    let parts = text.split(separator: ":")
    guard parts.count >= 2, let hour = Int(parts[0]), let minute = Int(parts[1].prefix(while: { $0.isNumber })) else {
        return nil
    }
    let second = parts.count >= 3 ? Int(parts[2].prefix(while: { $0.isNumber })) ?? 0 : 0
    guard hour <= 24, minute <= 59, second <= 59 else { return nil }
    return hour * 60 + minute
}

private func parseNumber(_ raw: String) -> Double? {
    let cleaned = raw.filter { !"$, \t".contains($0) }
    guard let value = Double(cleaned), value.isFinite else { return nil }
    return value
}

/// Meters report "00:00 to 00:59" for an hour; that is a 60-minute reading, not a 59-minute one.
private func snapMinutes(_ span: Int) -> Int? {
    if span >= 45 && span <= 60 { return 60 }
    if span >= 22 && span < 45 { return 30 }
    if span >= 1 && span < 22 { return 15 }
    return nil
}

/// Groups a reader's rows by year so the same day-of-year in two years can be averaged rather than summed.
private struct YearBins {
    var kwh: [Int: [Float]] = [:]
    var day: [Int: [UInt8]] = [:]

    mutating func ensure(_ year: Int) {
        if kwh[year] == nil {
            kwh[year] = [Float](repeating: 0, count: Intervals.count)
            day[year] = [UInt8](repeating: 0, count: Intervals.days)
        }
    }

    mutating func add(_ year: Int, slot: Int, value: Double) {
        ensure(year)
        kwh[year]![slot] = Float(Double(kwh[year]![slot]) + value)
    }

    mutating func markDay(_ year: Int, dayIndex: Int) {
        ensure(year)
        day[year]![dayIndex] = 1
    }
}

private func finish(
    fileName: String,
    bins: YearBins,
    intervalMinutes: Int?,
    from: DateParts?,
    to: DateParts?,
    rows: Int
) throws -> GreenButtonData {
    if rows == 0 { throw GreenButtonError(code: .noIntervals) }
    if let intervalMinutes, intervalMinutes > 60 { throw GreenButtonError(code: .tooCoarse) }

    let years = bins.kwh.keys.sorted()
    var kwh = [Float](repeating: 0, count: Intervals.count)
    var seen = [UInt8](repeating: 0, count: Intervals.days * Intervals.slotsPerDay)
    var daySeen = [UInt8](repeating: 0, count: Intervals.days)
    var totalKwh = 0.0
    var daysWith = 0

    for day in 0..<Intervals.days {
        let covering = years.filter { bins.day[$0]?[day] == 1 }
        if covering.isEmpty { continue }
        daySeen[day] = 1
        daysWith += 1

        for slot in 0..<Intervals.slotsPerDay {
            let i = day * Intervals.slotsPerDay + slot
            var sum = 0.0
            var count = 0
            for year in covering {
                let value = Double(bins.kwh[year]?[i] ?? 0)
                if value != 0 {
                    sum += value
                    count += 1
                }
            }
            if count == 0 { continue }
            seen[i] = 1
            // An average over the years that actually reported this slot, so a gap in one year reads as zero.
            kwh[i] = Float(sum / Double(count))
            totalKwh += Double(kwh[i])
        }
    }

    var warnings: [GreenButtonWarning] = []
    if let intervalMinutes, intervalMinutes >= 30 { warnings.append(.hourly) }
    if years.count > 1 { warnings.append(.multiYear) }

    var spanDays = daysWith
    if let from, let to,
       let first = Intervals.gregorian.date(from: DateComponents(year: from.year, month: from.month, day: from.day)),
       let last = Intervals.gregorian.date(from: DateComponents(year: to.year, month: to.month, day: to.day)) {
        spanDays = (Intervals.gregorian.dateComponents([.day], from: first, to: last).day ?? daysWith - 1) + 1
    }
    if spanDays < 350 { warnings.append(.short) }
    if daysWith < Int(Double(min(spanDays, Intervals.days)) * 0.97) { warnings.append(.gaps) }

    return GreenButtonData(
        fileName: fileName,
        intervalMinutes: intervalMinutes,
        from: from.map(isoFormatter),
        to: to.map(isoFormatter),
        rows: rows,
        years: years,
        kwh: kwh,
        seen: seen,
        daySeen: daySeen,
        totalKwh: totalKwh,
        warnings: warnings
    )
}

// MARK: - CSV

/// RFC 4180 with one addition: a lone carriage return also ends a row. Parsed as bytes, because every
/// delimiter is ASCII and a multi-byte character must never be split.
private func parseCSV(_ bytes: [UInt8]) -> [[String]] {
    var rows: [[String]] = []
    var row: [String] = []
    var cell: [UInt8] = []
    var quoted = false

    func endRow() {
        row.append(String(decoding: cell, as: UTF8.self))
        rows.append(row)
        row = []
        cell = []
    }

    var i = 0
    while i < bytes.count {
        let ch = bytes[i]
        if quoted {
            if ch == 0x22 {
                if i + 1 < bytes.count && bytes[i + 1] == 0x22 {
                    cell.append(0x22)
                    i += 2
                    continue
                }
                quoted = false
            } else {
                cell.append(ch)
            }
        } else if ch == 0x22 {
            quoted = true
        } else if ch == 0x2C {
            row.append(String(decoding: cell, as: UTF8.self))
            cell = []
        } else if ch == 0x0A {
            endRow()
        } else if ch == 0x0D {
            if i + 1 >= bytes.count || bytes[i + 1] != 0x0A { endRow() }
        } else {
            cell.append(ch)
        }
        i += 1
    }
    if !cell.isEmpty || !row.isEmpty { endRow() }
    return rows
}

private func normalize(_ value: String?) -> String {
    (value ?? "")
        .replacingOccurrences(of: "\u{FEFF}", with: "")
        .trimmingCharacters(in: .whitespacesAndNewlines)
        .lowercased()
        .replacingOccurrences(of: " ", with: "")
        .replacingOccurrences(of: "_", with: "")
        .replacingOccurrences(of: "-", with: "")
}

private struct Columns {
    var type: Int?
    var date: Int
    var start: Int
    var end: Int?
    var usage: Int
    var units: Int?
}

private func findColumns(_ header: [String]) -> Columns? {
    let normalized = header.map { normalize($0) }
    func index(_ names: [String]) -> Int { normalized.firstIndex { names.contains($0) } ?? -1 }

    let date = index(["date"])
    let start = index(["starttime", "start"])
    let usage = index(["usage", "value"])
    guard date >= 0, start >= 0, usage >= 0 else { return nil }
    let type = index(["type"])
    let end = index(["endtime", "end"])
    let units = index(["units", "unit"])
    return Columns(
        type: type >= 0 ? type : nil,
        date: date,
        start: start,
        end: end >= 0 ? end : nil,
        usage: usage,
        units: units >= 0 ? units : nil
    )
}

private func readCSV(text: String, fileName: String) throws -> GreenButtonData {
    let rows = parseCSV(Array(text.utf8))
    var headerAt = -1
    var columns: Columns?

    for r in 0..<min(rows.count, 40) {
        if let found = findColumns(rows[r]) {
            headerAt = r
            columns = found
            break
        }
    }
    guard let columns else { throw GreenButtonError(code: .notGreenButton) }

    var bins = YearBins()
    var lengths: [Int: Int] = [:]
    var from: DateParts?
    var to: DateParts?
    var rowsRead = 0
    var coarse = 0

    func note(_ parts: DateParts) {
        if from == nil || parts.order < from!.order { from = parts }
        if to == nil || parts.order > to!.order { to = parts }
    }

    let gasUnits = { (units: String) in
        units.contains("therm") || units.contains("ccf") || units.contains("btu")
    }

    for r in (headerAt + 1)..<rows.count {
        let row = rows[r]
        let type = columns.type.map { normalize(row.count > $0 ? row[$0] : "") } ?? ""

        if !type.isEmpty,
           type.contains("gas") || type.contains("total") || type.contains("bill") || type == "day" || type.contains("estimated"),
           !type.contains("electricusage") {
            continue
        }
        let isInterval = type.contains("interval") || type.contains("electricusage") || columns.type == nil
        if !isInterval { continue }

        let units = columns.units.map { normalize(row.count > $0 ? row[$0] : "") } ?? "kwh"
        if gasUnits(units) { throw GreenButtonError(code: .wrongUnits) }
        var scale = 1.0
        if units == "mwh" { scale = 1000 } else if units == "wh" { scale = 0.001 }

        guard row.count > columns.usage,
              let kwh = parseNumber(row[columns.usage]),
              row.count > columns.date,
              let date = parseDate(row[columns.date]),
              row.count > columns.start,
              let start = parseMinutes(row[columns.start]),
              kwh >= 0 else { continue }

        var minutes = 15
        if let endColumn = columns.end, row.count > endColumn, var end = parseMinutes(row[endColumn]) {
            if end <= start { end += 24 * 60 }
            let span = end - start
            if let snapped = snapMinutes(span) {
                minutes = snapped
                lengths[snapped, default: 0] += 1
            } else if span > 60 {
                coarse += 1 // a daily total dressed as an interval row
            }
        }

        let slots = min(4, max(1, Int((Double(minutes) / 15.0).rounded())))
        let each = kwh * scale / Double(slots)
        let dayIndex = Intervals.dayIndex(month: date.month, day: date.day)
        let first = dayIndex * Intervals.slotsPerDay + start / 15
        for k in 0..<slots where first + k < Intervals.count {
            bins.add(date.year, slot: first + k, value: each)
        }
        bins.markDay(date.year, dayIndex: dayIndex)

        note(date)
        rowsRead += 1
    }

    // Mostly daily totals: the rows carry no time-of-day information worth pricing.
    if rowsRead > 0 && coarse > rowsRead / 2 { throw GreenButtonError(code: .tooCoarse) }

    // A file without end times leaves the detail unknown; the start times alone cannot tell 15 minutes from an hour.
    var intervalMinutes: Int?
    var best = 0
    for (span, count) in lengths where count > best {
        best = count
        intervalMinutes = span
    }

    return try finish(fileName: fileName, bins: bins, intervalMinutes: intervalMinutes, from: from, to: to, rows: rowsRead)
}

// MARK: - XML

/// Green Button XML (ESPI): IntervalReading elements holding an epoch start, a duration in seconds and watt-hours.
private final class EspiParser: NSObject, XMLParserDelegate {
    struct Reading {
        var start: Double?
        var duration: Double?
        var value: Double?
    }

    var readings: [Reading] = []
    private var current: Reading?
    private var text = ""

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        let name = (qName ?? elementName).split(separator: ":").last.map(String.init) ?? elementName
        if name == "IntervalReading" {
            current = Reading()
            return
        }
        if current != nil {
            text = ""
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if current != nil { text += string }
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        guard current != nil else { return }
        let name = (qName ?? elementName).split(separator: ":").last.map(String.init) ?? elementName

        switch name {
        case "timePeriodStart": current?.start = Double(text.trimmingCharacters(in: .whitespacesAndNewlines))
        case "duration": current?.duration = Double(text.trimmingCharacters(in: .whitespacesAndNewlines))
        case "value": current?.value = Double(text.trimmingCharacters(in: .whitespacesAndNewlines))
        case "IntervalReading":
            if let reading = current { readings.append(reading) }
            current = nil
            return
        default: break
        }

        text = ""
    }
}

private func readXML(text: String, fileName: String) throws -> GreenButtonData {
    guard let data = text.data(using: .utf8) else { throw GreenButtonError(code: .unreadable) }
    let xml = XMLParser(data: data)
    let delegate = EspiParser()
    xml.delegate = delegate
    xml.shouldProcessNamespaces = false
    guard xml.parse(), !delegate.readings.isEmpty else {
        throw GreenButtonError(code: .notGreenButton)
    }

    var bins = YearBins()
    var lengths: [Int: Int] = [:]
    var from: DateParts?
    var to: DateParts?
    var rowsRead = 0

    func note(_ parts: DateParts) {
        if from == nil || parts.order < from!.order { from = parts }
        if to == nil || parts.order > to!.order { to = parts }
    }

    let calendar = Calendar.current

    for reading in delegate.readings {
        guard let start = reading.start, let wh = reading.value, start.isFinite, wh.isFinite else { continue }
        let seconds = reading.duration ?? 900
        let minutes = snapMinutes(Int((seconds / 60).rounded())) ?? 15
        lengths[minutes, default: 0] += 1

        let date = Date(timeIntervalSince1970: start < 1e11 ? start : start / 1000)
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        guard let year = parts.year, let month = parts.month, let day = parts.day,
              let valid = validDate(year: year, month: month, day: day) else { continue }

        let slots = min(4, max(1, Int((Double(minutes) / 15.0).rounded())))
        let each = wh / 1000 / Double(slots)
        let dayIndex = Intervals.dayIndex(month: valid.month, day: valid.day)
        let minutesOfDay = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        let first = dayIndex * Intervals.slotsPerDay + minutesOfDay / 15
        for k in 0..<slots where first + k < Intervals.count {
            bins.add(valid.year, slot: first + k, value: each)
        }
        bins.markDay(valid.year, dayIndex: dayIndex)
        note(valid)
        rowsRead += 1
    }

    if rowsRead == 0 { throw GreenButtonError(code: .notGreenButton) }

    var intervalMinutes: Int?
    var best = 0
    for (span, count) in lengths where count > best {
        best = count
        intervalMinutes = span
    }

    return try finish(fileName: fileName, bins: bins, intervalMinutes: intervalMinutes, from: from, to: to, rows: rowsRead)
}

func parseGreenButton(_ text: String, fileName: String) throws -> GreenButtonData {
    guard !text.isEmpty else { throw GreenButtonError(code: .unreadable) }
    guard text.count <= maxChars else { throw GreenButtonError(code: .unreadable) }
    let head = text.drop(while: { $0 == " " || $0 == "\n" || $0 == "\r" || $0 == "\t" })
    return head.hasPrefix("<") ? try readXML(text: text, fileName: fileName) : try readCSV(text: text, fileName: fileName)
}
