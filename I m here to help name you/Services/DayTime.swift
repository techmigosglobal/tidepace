import Foundation

struct DayTime: Sendable {
    var calendar: Calendar
    init(timeZoneID: String = TimeZone.current.identifier) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: timeZoneID) ?? .current
        self.calendar = calendar
    }
    func day(_ date: Date) -> DateInterval {
        let start = calendar.startOfDay(for: date)
        let end = calendar.date(byAdding: .day, value: 1, to: start) ?? start
        return DateInterval(start: start, end: end)
    }
    func at(_ minute: Int, on date: Date) -> Date? {
        calendar.date(bySettingHour: minute / 60, minute: minute % 60, second: 0,
                      of: date, matchingPolicy: .strict, repeatedTimePolicy: .first)
    }
    func bounds(on date: Date, start: Int, end: Int) -> DateInterval? {
        guard let a = at(start, on: date), let b = at(end, on: date), b > a,
              calendar.isDate(a, inSameDayAs: date), calendar.isDate(b, inSameDayAs: date) else { return nil }
        return DateInterval(start: a, end: b)
    }
    func nextDay(_ date: Date = Date()) -> Date {
        calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: date)) ?? date
    }
    func endOfDay(_ date: Date) -> Date { day(date).end.addingTimeInterval(-1) }
    func roundedUp(_ date: Date) -> Date {
        let c = calendar.dateComponents([.hour, .minute, .second, .nanosecond], from: date)
        let minute = c.minute ?? 0
        let fractional = (c.second ?? 0) > 0 || (c.nanosecond ?? 0) > 0
        let rounded = ((minute + (fractional ? 1 : 0) + 14) / 15) * 15
        let start = calendar.date(bySettingHour: c.hour ?? 0, minute: 0, second: 0, of: date) ?? date
        let candidate = calendar.date(byAdding: .minute, value: rounded, to: start) ?? date
        // Calendar hour-setting may select the first repeated hour during fall-back.
        return candidate >= date ? candidate : candidate.addingTimeInterval(3600)
    }
    func clock(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.timeZone = calendar.timeZone; formatter.dateStyle = .none; formatter.timeStyle = .short
        return formatter.string(from: date)
    }
    func label(_ date: Date) -> String {
        if calendar.isDateInToday(date) { return "Today" }
        if calendar.isDateInTomorrow(date) { return "Tomorrow" }
        let formatter = DateFormatter()
        formatter.timeZone = calendar.timeZone; formatter.dateFormat = "EEE, MMM d"
        return formatter.string(from: date)
    }
    static func overlaps(_ a: DateInterval, _ b: DateInterval) -> Bool {
        a.start < b.end && b.start < a.end
    }
}
