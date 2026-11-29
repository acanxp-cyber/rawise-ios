import Foundation

/**
 The model calendar: one non-leap year of 365 days in 15-minute slots. Real data from any year is folded
 onto it by month and day; February 29 is read as a second February 28.
 */
enum Intervals {
    static let days = 365
    static let slotsPerDay = 96
    static let count = days * slotsPerDay

    /// Day-of-year index (0-based) of the first day of each month.
    static let monthStartDay = [0, 31, 59, 90, 120, 151, 181, 212, 243, 273, 304, 334]
    static let daysInMonth = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]

    /// 1-based month of the day that holds slot `i`.
    static func monthOfIndex(_ i: Int) -> Int {
        monthOfDay(i / slotsPerDay)
    }

    static func monthOfDay(_ day: Int) -> Int {
        var month = 11
        while month > 0 && monthStartDay[month] > day {
            month -= 1
        }
        return month + 1
    }

    static func daysIn(month: Int) -> Int {
        guard month >= 1 && month <= 12 else { return 0 }
        return daysInMonth[month - 1]
    }

    /// Day-of-year index (0-based) for a 1-based month and day. Out-of-range days clamp into the month.
    static func dayIndex(month: Int, day: Int) -> Int {
        let bounded = min(max(day, 1), daysIn(month: month))
        let start = (month >= 1 && month <= 12) ? monthStartDay[month - 1] : 0
        return start + bounded - 1
    }

    /// PG&E bills Saturday, Sunday and holidays alike; holidays are not modelled, only the weekend.
    static func isWeekday(day: Int, year: Int) -> Bool {
        guard let jan1 = gregorian.date(from: DateComponents(year: year, month: 1, day: 1)) else { return true }
        let weekday = gregorian.component(.weekday, from: jan1) // 1 is Sunday
        let dow = (weekday - 1 + day) % 7
        return dow >= 1 && dow <= 5
    }

    static func weekdayTable(year: Int) -> [Bool] {
        (0..<days).map { isWeekday(day: $0, year: year) }
    }

    static var gregorian: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        return calendar
    }
}
