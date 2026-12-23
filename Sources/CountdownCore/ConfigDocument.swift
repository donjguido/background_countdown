import Foundation

/// The whole settings file: app settings plus the list of clocks.
public struct ConfigDocument: Equatable {
    public static let currentVersion = 1

    public var settings: AppSettings
    public var clocks: [ClockSpec]
    /// Top-level keys the app doesn't use, kept as they are.
    public var extra: [String: JSONValue]

    public init(settings: AppSettings = AppSettings(), clocks: [ClockSpec] = [], extra: [String: JSONValue] = [:]) {
        self.settings = settings
        self.clocks = clocks
        self.extra = extra
    }

    public static let helpText = "Countdown clocks for Background Countdown. Each clock needs a title and a date (YYYY-MM-DD, or YYYY-MM-DDTHH:MM for a set time). Optional: endDate, emoji, color (a name like blue or a hex code like #3A86FF), style (flip, ring, digital or minimal), background (glass, solid, dark or clear), hoverAnimation (flip, spin, bounce, pulse or none), repeat (yearly). x, y and width are the clock's place and size on screen in points; the app fills them in when the clock is dragged. Full guide: https://github.com/donjguido/background_countdown#the-settings-file"

    // MARK: Reading

    public struct ParseResult {
        public var document: ConfigDocument
        /// Problems worth telling the person about, e.g. an entry that isn't a clock.
        public var warnings: [String]
    }

    public enum ParseError: Error, Equatable {
        case notJSON(String)
        case wrongShape

        public var message: String {
            switch self {
            case .notJSON(let detail): return "The settings file isn’t valid JSON (\(detail))."
            case .wrongShape: return "The settings file should hold a list of clocks."
            }
        }
    }

    public static func parse(_ data: Data) -> Result<ParseResult, ParseError> {
        // JSONSerialization gives friendlier messages ("around line 12, column 5") for syntax errors.
        do {
            _ = try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
        } catch {
            let ns = error as NSError
            let detail = (ns.userInfo[NSDebugDescriptionErrorKey] as? String) ?? ns.localizedDescription
            return .failure(.notJSON(detail))
        }
        let value: JSONValue
        do {
            value = try JSONDecoder().decode(JSONValue.self, from: data)
        } catch {
            return .failure(.notJSON(error.localizedDescription))
        }

        var warnings: [String] = []
        var doc = ConfigDocument()
        var clockValues: [JSONValue]

        switch value {
        case .array(let items):
            // A bare list of clocks is fine too.
            clockValues = items
        case .object(var top):
            if let s = top.removeValue(forKey: "settings")?.objectValue { doc.settings = AppSettings(raw: s) }
            if let list = top.removeValue(forKey: "clocks") {
                guard let items = list.arrayValue else { return .failure(.wrongShape) }
                clockValues = items
            } else if top["title"] != nil || top["date"] != nil {
                // A single clock on its own.
                clockValues = [.object(top)]
                top = [:]
            } else {
                clockValues = []
            }
            top.removeValue(forKey: "version")
            top.removeValue(forKey: "_help")
            doc.extra = top
        default:
            return .failure(.wrongShape)
        }

        for (index, item) in clockValues.enumerated() {
            guard let object = item.objectValue else {
                warnings.append("Entry \(index + 1) in “clocks” isn’t a clock, so it was skipped.")
                continue
            }
            doc.clocks.append(ClockSpec(raw: object))
        }
        return .success(ParseResult(document: doc, warnings: warnings))
    }

    // MARK: Writing

    public func serialized() -> Data {
        var top = extra
        top["_help"] = .string(ConfigDocument.helpText)
        top["version"] = .number(Double(ConfigDocument.currentVersion))
        top["settings"] = .object(settings.raw)
        top["clocks"] = .array(clocks.map { .object($0.raw) })
        let text = JSONValue.object(top).prettyPrinted { parent in
            switch parent {
            case nil: return ["_help", "version", "settings", "clocks"]
            case "clocks"?: return Key.clockOrder
            case "settings"?: return ["showClocks", "locked", "showSeconds", "hoverAnimation", "hideFinished"]
            default: return []
            }
        }
        return Data(text.utf8)
    }

    // MARK: Tidying

    /// Gives every clock an id and a start date for its progress ring.
    /// Returns true if anything changed (so the app knows to save).
    @discardableResult
    public mutating func fillInMissing(today: String) -> Bool {
        var changed = false
        var used = Set(clocks.compactMap { $0.id })
        for i in clocks.indices {
            if clocks[i].id == nil {
                let id = ConfigDocument.makeID(title: clocks[i].title, taken: used)
                clocks[i].id = id
                used.insert(id)
                changed = true
            }
            if clocks[i].countFromText == nil {
                clocks[i].countFromText = today
                changed = true
            }
        }
        // Two clocks with the same id would fight over one window; rename the later one.
        var seen = Set<String>()
        for i in clocks.indices {
            guard let id = clocks[i].id else { continue }
            if seen.contains(id) {
                let fresh = ConfigDocument.makeID(title: clocks[i].title, taken: used.union(seen))
                clocks[i].id = fresh
                used.insert(fresh)
                seen.insert(fresh)
                changed = true
            } else {
                seen.insert(id)
            }
        }
        return changed
    }

    public static func makeID(title: String, taken: Set<String>) -> String {
        let allowed = CharacterSet.alphanumerics
        let folded = title.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        var slug = ""
        var lastDash = false
        for scalar in folded.unicodeScalars {
            if allowed.contains(scalar) && scalar.isASCII {
                slug.unicodeScalars.append(scalar)
                lastDash = false
            } else if !lastDash && !slug.isEmpty {
                slug += "-"
                lastDash = true
            }
        }
        while slug.hasSuffix("-") { slug.removeLast() }
        if slug.isEmpty { slug = "clock" }
        if slug.count > 40 { slug = String(slug.prefix(40)) }
        var candidate = slug
        var n = 2
        while taken.contains(candidate) {
            candidate = "\(slug)-\(n)"
            n += 1
        }
        return candidate
    }

    public func index(ofClockWithID id: String) -> Int? {
        clocks.firstIndex { $0.id == id }
    }

    /// The file new users start with.
    public static func starter(today: Date, calculator: CountdownCalculator = CountdownCalculator()) -> ConfigDocument {
        let cal = calculator.calendar
        let in45 = cal.date(byAdding: .day, value: 45, to: today) ?? today
        let in52 = cal.date(byAdding: .day, value: 52, to: today) ?? today
        let in120 = cal.date(byAdding: .day, value: 120, to: today) ?? today

        var beach = ClockSpec(title: "Next vacation", date: calculator.parser.format(in45, withTime: false))
        beach.endDateText = calculator.parser.format(in52, withTime: false)
        beach.emoji = "🏖️"
        beach.colorText = "teal"
        beach.style = .flip
        beach.set(Key.note, "An example. Right-click the clock and choose Edit, or ask Claude to fill in your real vacations.")

        var trip = ClockSpec(title: "Big trip", date: calculator.parser.format(in120, withTime: false))
        trip.emoji = "✈️"
        trip.colorText = "coral"
        trip.style = .ring

        var doc = ConfigDocument(clocks: [beach, trip])
        doc.fillInMissing(today: calculator.parser.format(today, withTime: false))
        return doc
    }
}

/// Reads and writes the settings file on disk, and notices when someone else changes it.
public final class ConfigFile {
    public let url: URL
    private var lastData: Data?
    private var lastModified: Date?

    public init(url: URL) { self.url = url }

    /// ~/CountdownClocks/clocks.json. A folder in the home folder needs no extra macOS permission.
    public static var defaultURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("CountdownClocks", isDirectory: true)
            .appendingPathComponent("clocks.json")
    }

    public var exists: Bool { FileManager.default.fileExists(atPath: url.path) }

    public enum LoadOutcome {
        case loaded(ConfigDocument.ParseResult)
        case missing
        case broken(String)
    }

    public func load() -> LoadOutcome {
        guard let data = try? Data(contentsOf: url) else {
            remember(data: nil)
            return exists ? .broken("The settings file couldn’t be opened.") : .missing
        }
        remember(data: data)
        switch ConfigDocument.parse(data) {
        case .success(let result): return .loaded(result)
        case .failure(let error): return .broken(error.message)
        }
    }

    public func save(_ document: ConfigDocument) throws {
        let data = document.serialized()
        if data == lastData { return }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
        remember(data: data)
    }

    /// True when the file on disk differs from what the app last read or wrote.
    public func changedOnDisk() -> Bool {
        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        let modified = attrs?[.modificationDate] as? Date
        if modified == lastModified { return false }
        lastModified = modified
        let data = try? Data(contentsOf: url)
        return data != lastData
    }

    private func remember(data: Data?) {
        lastData = data
        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        lastModified = attrs?[.modificationDate] as? Date
    }
}
