import XCTest
@testable import CountdownCore

final class DateParsingTests: XCTestCase {
    let toronto = TimeZone(identifier: "America/Toronto")!

    func testDateOnly() {
        let p = DateParser(timeZone: toronto)
        let parsed = p.parse("2027-05-14")
        XCTAssertNotNil(parsed)
        XCTAssertEqual(parsed?.hasTime, false)
        XCTAssertEqual(p.format(parsed!.date, withTime: false), "2027-05-14")
    }

    func testDateAndTime() {
        let p = DateParser(timeZone: toronto)
        XCTAssertEqual(p.parse("2027-05-14T09:30")?.hasTime, true)
        XCTAssertEqual(p.parse("2027-05-14 09:30")?.hasTime, true)
        XCTAssertEqual(p.format(p.parse("2027-05-14T09:30")!.date, withTime: true), "2027-05-14T09:30")
    }

    func testZonedISO() {
        let p = DateParser(timeZone: toronto)
        let a = p.parse("2027-05-14T13:30:00Z")
        let b = p.parse("2027-05-14T09:30")
        XCTAssertEqual(a?.date, b?.date) // Toronto is UTC-4 in May
    }

    func testWrittenOut() {
        let p = DateParser(timeZone: toronto)
        XCTAssertEqual(p.parse("May 14, 2027")?.date, p.parse("2027-05-14")?.date)
    }

    func testRejectsNonsense() {
        let p = DateParser(timeZone: toronto)
        XCTAssertNil(p.parse("next summer"))
        XCTAssertNil(p.parse("2027-13-45"))
        XCTAssertNil(p.parse(""))
    }
}

final class CountdownTests: XCTestCase {
    let tz = TimeZone(identifier: "America/Toronto")!
    var calc: CountdownCalculator { CountdownCalculator(timeZone: tz) }

    func date(_ s: String) -> Date { DateParser(timeZone: tz).parse(s)!.date }

    func testCountingThenHappeningThenOver() {
        var clock = ClockSpec(title: "Lisbon", date: "2027-05-14")
        clock.endDateText = "2027-05-20"
        XCTAssertEqual(calc.phase(for: clock, now: date("2027-05-01T12:00")), .counting(target: date("2027-05-14")))
        XCTAssertEqual(calc.phase(for: clock, now: date("2027-05-14T08:00")), .happening(until: date("2027-05-21")))
        XCTAssertEqual(calc.phase(for: clock, now: date("2027-05-20T23:59")), .happening(until: date("2027-05-21")))
        XCTAssertEqual(calc.phase(for: clock, now: date("2027-05-21T00:01")), .over)
    }

    func testSingleDayLastsAllDay() {
        let clock = ClockSpec(title: "Party", date: "2027-02-10T18:00")
        XCTAssertEqual(calc.phase(for: clock, now: date("2027-02-10T20:00")), .happening(until: date("2027-02-11")))
        XCTAssertEqual(calc.phase(for: clock, now: date("2027-02-11T00:00")), .over)
    }

    func testYearlyRepeats() {
        var clock = ClockSpec(title: "Birthday", date: "2020-03-03")
        clock.repeatsYearly = true
        XCTAssertEqual(calc.phase(for: clock, now: date("2027-01-01")), .counting(target: date("2027-03-03")))
        XCTAssertEqual(calc.phase(for: clock, now: date("2027-03-04T01:00")), .counting(target: date("2028-03-03")))
    }

    func testParts() {
        let p = calc.parts(from: date("2027-05-01T10:00"), to: date("2027-05-03T12:30"))
        XCTAssertEqual(p, TimeParts(days: 2, hours: 2, minutes: 30, seconds: 0))
    }

    func testPartsAcrossDaylightSaving() {
        // Clocks spring forward on 2027-03-14 in Toronto; still exactly 2 days.
        let p = calc.parts(from: date("2027-03-13T12:00"), to: date("2027-03-15T12:00"))
        XCTAssertEqual(p.days, 2)
        XCTAssertEqual(p.hours, 0)
    }

    func testCalendarDays() {
        XCTAssertEqual(calc.calendarDaysLeft(from: date("2027-05-13T23:00"), to: date("2027-05-14")), 1)
    }

    func testBadDates() {
        XCTAssertEqual(calc.phase(for: ClockSpec(raw: ["title": .string("X")]), now: Date()), .invalid("No date yet"))
        if case .invalid = calc.phase(for: ClockSpec(title: "X", date: "soon"), now: Date()) {} else { XCTFail() }
    }

    func testEndBeforeStartIsForgiven() {
        var clock = ClockSpec(title: "Oops", date: "2027-05-14")
        clock.endDateText = "2027-05-01"
        XCTAssertEqual(calc.phase(for: clock, now: date("2027-05-14T12:00")), .happening(until: date("2027-05-15")))
    }

    func testProgress() {
        var clock = ClockSpec(title: "Trip", date: "2027-05-11")
        clock.countFromText = "2027-05-01"
        XCTAssertEqual(calc.progress(for: clock, now: date("2027-05-06")), 0.5, accuracy: 0.01)
        XCTAssertEqual(calc.progress(for: clock, now: date("2027-05-12")), 1)
    }
}

final class ConfigTests: XCTestCase {
    func testRoundTripKeepsUnknownKeys() throws {
        let json = """
        {"settings": {"locked": true, "mood": "sunny"},
         "clocks": [{"title": "Lisbon", "date": "2027-05-14", "color": "blue", "bookedBy": "Claude"}],
         "owner": "Dad"}
        """
        guard case .success(let result) = ConfigDocument.parse(Data(json.utf8)) else { return XCTFail() }
        let doc = result.document
        XCTAssertTrue(doc.settings.locked)
        XCTAssertEqual(doc.clocks.count, 1)
        let again = ConfigDocument.parse(doc.serialized())
        guard case .success(let second) = again else { return XCTFail() }
        XCTAssertEqual(second.document, doc)
        let text = String(decoding: doc.serialized(), as: UTF8.self)
        XCTAssertTrue(text.contains("\"bookedBy\": \"Claude\""))
        XCTAssertTrue(text.contains("\"mood\": \"sunny\""))
        XCTAssertTrue(text.contains("\"owner\": \"Dad\""))
    }

    func testClockKeysComeInReadableOrder() {
        var c = ClockSpec(title: "Lisbon", date: "2027-05-14")
        c.id = "lisbon"
        c.width = 300
        let text = String(decoding: ConfigDocument(clocks: [c]).serialized(), as: UTF8.self)
        let id = text.range(of: "\"id\"")!.lowerBound
        let title = text.range(of: "\"title\"")!.lowerBound
        let width = text.range(of: "\"width\"")!.lowerBound
        XCTAssertLessThan(id, title)
        XCTAssertLessThan(title, width)
    }

    func testBareListIsAccepted() {
        let json = #"[{"title": "A", "date": "2027-01-01"}, "junk"]"#
        guard case .success(let r) = ConfigDocument.parse(Data(json.utf8)) else { return XCTFail() }
        XCTAssertEqual(r.document.clocks.count, 1)
        XCTAssertEqual(r.warnings.count, 1)
    }

    func testSyntaxErrorIsReported() {
        if case .failure(.notJSON) = ConfigDocument.parse(Data(#"{"clocks": [ {"title": "A",} ]"#.utf8)) {} else { XCTFail() }
    }

    func testFillInMissing() {
        var doc = ConfigDocument(clocks: [ClockSpec(title: "Café à Paris", date: "2027-01-01"),
                                          ClockSpec(title: "Café à Paris", date: "2027-02-01")])
        XCTAssertTrue(doc.fillInMissing(today: "2026-12-25"))
        XCTAssertEqual(doc.clocks[0].id, "cafe-a-paris")
        XCTAssertEqual(doc.clocks[1].id, "cafe-a-paris-2")
        XCTAssertEqual(doc.clocks[0].countFromText, "2026-12-25")
        XCTAssertFalse(doc.fillInMissing(today: "2026-12-25"))
    }

    func testDuplicateIDsGetSeparated() {
        var a = ClockSpec(title: "A", date: "2027-01-01"); a.id = "same"; a.countFromText = "2026-01-01"
        var b = ClockSpec(title: "B", date: "2027-01-01"); b.id = "same"; b.countFromText = "2026-01-01"
        var doc = ConfigDocument(clocks: [a, b])
        XCTAssertTrue(doc.fillInMissing(today: "2026-12-25"))
        XCTAssertNotEqual(doc.clocks[0].id, doc.clocks[1].id)
    }

    func testFriendlyAliases() {
        let c = ClockSpec(raw: ["name": .string("Trip"), "start": .string("2027-01-01"), "style": .string("Circle"),
                                "width": .string("250"), "repeat": .bool(true)])
        XCTAssertEqual(c.title, "Trip")
        XCTAssertEqual(c.dateText, "2027-01-01")
        XCTAssertEqual(c.style, .ring)
        XCTAssertEqual(c.width, 250)
        XCTAssertTrue(c.repeatsYearly)
    }

    func testClocksStartOnTheWallpaper() {
        XCTAssertTrue(AppSettings().locked)
    }

    func testStarterFileIsValid() {
        let doc = ConfigDocument.starter(today: Date())
        XCTAssertEqual(doc.clocks.count, 2)
        guard case .success(let r) = ConfigDocument.parse(doc.serialized()) else { return XCTFail() }
        XCTAssertEqual(r.document, doc)
    }

    func testExampleFileParses() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("examples/clocks.json")
        let data = try Data(contentsOf: url)
        guard case .success(let r) = ConfigDocument.parse(data) else { return XCTFail("example file did not parse") }
        XCTAssertTrue(r.warnings.isEmpty)
        let calc = CountdownCalculator()
        for clock in r.document.clocks {
            if case .invalid(let why) = calc.phase(for: clock, now: Date()) { XCTFail("\(clock.title): \(why)") }
            XCTAssertNotNil(ColorSpec.parse(clock.colorText), "\(clock.title) colour")
        }
    }
}

final class ColorTests: XCTestCase {
    func testParsing() {
        XCTAssertEqual(ColorSpec.parse("#3A86FF")?.hexString, "#3A86FF")
        XCTAssertEqual(ColorSpec.parse("3a86ff")?.hexString, "#3A86FF")
        XCTAssertEqual(ColorSpec.parse("#fff")?.hexString, "#FFFFFF")
        XCTAssertEqual(ColorSpec.parse("Blue")?.hexString, "#3A86FF")
        XCTAssertNil(ColorSpec.parse("not a colour"))
    }
}

final class JSONTests: XCTestCase {
    func testQuoting() {
        XCTAssertEqual(JSONValue.quote("a\"b\\c\nd"), #""a\"b\\c\nd""#)
        XCTAssertEqual(JSONValue.quote("🏖️ Café"), "\"🏖️ Café\"")
    }

    func testNumbers() {
        XCTAssertEqual(JSONValue.format(number: 120), "120")
        XCTAssertEqual(JSONValue.format(number: 12.3456), "12.35")
    }

    func testBoolsStayBools() throws {
        let v = try JSONDecoder().decode(JSONValue.self, from: Data(#"{"a": true, "b": 1}"#.utf8))
        XCTAssertEqual(v, .object(["a": .bool(true), "b": .number(1)]))
    }
}
