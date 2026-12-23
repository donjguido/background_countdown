import Foundation

/// A date read from the settings file, and whether it named a time of day.
public struct ParsedDate: Equatable {
    public var date: Date
    public var hasTime: Bool
}

/// Reads the date formats people and AI assistants tend to write.
/// Dates without a time zone are read in the Mac's own time zone.
public struct DateParser {
    public var timeZone: TimeZone

    public init(timeZone: TimeZone = .current) { self.timeZone = timeZone }

    private static let dateOnly = ["yyyy-MM-dd", "yyyy/MM/dd", "MMMM d, yyyy", "MMM d, yyyy", "d MMMM yyyy", "d MMM yyyy"]
    private static let dateTime = ["yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd'T'HH:mm", "yyyy-MM-dd HH:mm:ss",
                                   "yyyy-MM-dd HH:mm", "yyyy-MM-dd h:mm a", "yyyy-MM-dd'T'HH:mm:ss.SSS"]

    public func parse(_ text: String?) -> ParsedDate? {
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }

        // Full ISO 8601 with a zone, e.g. 2027-05-14T09:30:00Z or 2027-05-14T09:30:00-04:00.
        let hasZone = text.hasSuffix("Z") || text.range(of: #"[+-]\d\d:?\d\d$"#, options: .regularExpression) != nil
        if text.contains("T") && hasZone {
            let iso = ISO8601DateFormatter()
            iso.formatOptions = [.withInternetDateTime]
            if let d = iso.date(from: text) { return ParsedDate(date: d, hasTime: true) }
            iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let d = iso.date(from: text) { return ParsedDate(date: d, hasTime: true) }
        }

        for format in DateParser.dateTime {
            if let d = DateParser.formatter(format, timeZone).date(from: text) { return ParsedDate(date: d, hasTime: true) }
        }
        for format in DateParser.dateOnly {
            if let d = DateParser.formatter(format, timeZone).date(from: text) { return ParsedDate(date: d, hasTime: false) }
        }
        return nil
    }

    // Making date formatters is slow and the clocks redraw every second, so they are made once and kept.
    private static var cache: [String: DateFormatter] = [:]
    private static let cacheLock = NSLock()

    private static func formatter(_ format: String, _ timeZone: TimeZone) -> DateFormatter {
        let key = timeZone.identifier + "|" + format
        cacheLock.lock()
        defer { cacheLock.unlock() }
        if let f = cache[key] { return f }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = timeZone
        f.isLenient = false
        f.dateFormat = format
        cache[key] = f
        return f
    }

    /// Writes a date back the way the settings file expects it.
    public func format(_ date: Date, withTime: Bool) -> String {
        DateParser.formatter(withTime ? "yyyy-MM-dd'T'HH:mm" : "yyyy-MM-dd", timeZone).string(from: date)
    }
}

/// When a clock's event starts and ends.
public struct Schedule: Equatable {
    public var start: Date
    public var end: Date
    public var startHasTime: Bool
    /// True when the clock has an end date, i.e. it is a trip rather than a single day.
    public var hasEndDate: Bool
}

/// Where a clock is right now.
public enum ClockPhase: Equatable {
    /// Still counting down to `target`.
    case counting(target: Date)
    /// The day has come, or the vacation is underway, until `until`.
    case happening(until: Date)
    /// Over, and not repeating.
    case over
    /// The date could not be read; the message says why.
    case invalid(String)
}

/// Days, hours, minutes and seconds left.
public struct TimeParts: Equatable {
    public var days: Int
    public var hours: Int
    public var minutes: Int
    public var seconds: Int

    public init(days: Int, hours: Int, minutes: Int, seconds: Int) {
        self.days = days
        self.hours = hours
        self.minutes = minutes
        self.seconds = seconds
    }
}

public struct CountdownCalculator {
    public var calendar: Calendar
    public var parser: DateParser

    public init(timeZone: TimeZone = .current) {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        calendar = cal
        parser = DateParser(timeZone: timeZone)
    }

    /// Start and end of the clock's event, before any yearly repeat is applied.
    public func baseSchedule(for clock: ClockSpec) -> Result<Schedule, ScheduleError> {
        guard let text = clock.dateText else { return .failure(.missingDate) }
        guard let start = parser.parse(text) else { return .failure(.unreadableDate(text)) }

        var end: Date
        var hasEnd = false
        if let endText = clock.endDateText {
            guard let parsedEnd = parser.parse(endText) else { return .failure(.unreadableEndDate(endText)) }
            hasEnd = true
            // A date-only end date means "the vacation includes that whole day".
            end = parsedEnd.hasTime ? parsedEnd.date : startOfNextDay(after: parsedEnd.date)
        } else {
            // No end date: the clock celebrates for the rest of that day.
            end = startOfNextDay(after: start.date)
        }
        if end <= start.date { end = startOfNextDay(after: start.date) }
        return .success(Schedule(start: start.date, end: end, startHasTime: start.hasTime, hasEndDate: hasEnd))
    }

    /// The schedule that applies now, moved forward a year at a time for yearly clocks.
    public func schedule(for clock: ClockSpec, now: Date) -> Result<Schedule, ScheduleError> {
        switch baseSchedule(for: clock) {
        case .failure(let e): return .failure(e)
        case .success(var s):
            guard clock.repeatsYearly else { return .success(s) }
            var guardCount = 0
            while now >= s.end && guardCount < 500 {
                guard let ns = calendar.date(byAdding: .year, value: 1, to: s.start),
                      let ne = calendar.date(byAdding: .year, value: 1, to: s.end) else { break }
                s.start = ns
                s.end = ne
                guardCount += 1
            }
            return .success(s)
        }
    }

    public func phase(for clock: ClockSpec, now: Date) -> ClockPhase {
        switch schedule(for: clock, now: now) {
        case .failure(let e): return .invalid(e.message)
        case .success(let s):
            if now < s.start { return .counting(target: s.start) }
            if now < s.end { return .happening(until: s.end) }
            return .over
        }
    }

    /// Time left between two moments, counted on the calendar so daylight saving changes don't add a stray hour.
    public func parts(from now: Date, to target: Date) -> TimeParts {
        if target <= now { return TimeParts(days: 0, hours: 0, minutes: 0, seconds: 0) }
        let c = calendar.dateComponents([.day, .hour, .minute, .second], from: now, to: target)
        return TimeParts(days: max(c.day ?? 0, 0), hours: max(c.hour ?? 0, 0),
                         minutes: max(c.minute ?? 0, 0), seconds: max(c.second ?? 0, 0))
    }

    /// Calendar days left, counting from today's date (so "tomorrow" is always 1).
    public func calendarDaysLeft(from now: Date, to target: Date) -> Int {
        let a = calendar.startOfDay(for: now)
        let b = calendar.startOfDay(for: target)
        return max(calendar.dateComponents([.day], from: a, to: b).day ?? 0, 0)
    }

    /// How far along the wait is, from 0 (just started) to 1 (the day has come).
    /// The wait starts at the clock's `countFrom` date, or 100 days before if it has none.
    public func progress(for clock: ClockSpec, now: Date) -> Double {
        guard case .success(let s) = schedule(for: clock, now: now) else { return 0 }
        if now >= s.start { return 1 }
        var from = parser.parse(clock.countFromText)?.date ?? s.start.addingTimeInterval(-100 * 86_400)
        if clock.repeatsYearly, let lastYear = calendar.date(byAdding: .year, value: -1, to: s.start), lastYear > from {
            from = lastYear
        }
        if from >= s.start { from = s.start.addingTimeInterval(-86_400) }
        let total = s.start.timeIntervalSince(from)
        let done = now.timeIntervalSince(from)
        return min(max(done / total, 0), 1)
    }

    public func startOfNextDay(after date: Date) -> Date {
        let start = calendar.startOfDay(for: date)
        return calendar.date(byAdding: .day, value: 1, to: start) ?? start.addingTimeInterval(86_400)
    }
}

public enum ScheduleError: Error, Equatable {
    case missingDate
    case unreadableDate(String)
    case unreadableEndDate(String)

    public var message: String {
        switch self {
        case .missingDate: return "No date yet"
        case .unreadableDate(let t): return "Can’t read the date “\(t)”"
        case .unreadableEndDate(let t): return "Can’t read the end date “\(t)”"
        }
    }
}
