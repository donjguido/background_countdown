import Foundation

/// The clock styles the app can draw.
public enum ClockStyle: String, CaseIterable {
    case flip, ring, digital, minimal

    public var displayName: String {
        switch self {
        case .flip: return "Flip cards"
        case .ring: return "Ring"
        case .digital: return "Digital"
        case .minimal: return "Big number"
        }
    }

    /// Width divided by height of the clock's card.
    public var aspectRatio: Double {
        switch self {
        case .flip: return 380.0 / 190.0
        case .ring: return 240.0 / 270.0
        case .digital: return 380.0 / 160.0
        case .minimal: return 300.0 / 190.0
        }
    }

    public var defaultWidth: Double {
        switch self {
        case .flip: return 380
        case .ring: return 220
        case .digital: return 360
        case .minimal: return 280
        }
    }

    public static func parse(_ raw: String?) -> ClockStyle? {
        guard let raw = raw?.lowercased().trimmingCharacters(in: .whitespaces) else { return nil }
        if let style = ClockStyle(rawValue: raw) { return style }
        switch raw {
        case "flipclock", "flip-clock", "cards", "split-flap", "splitflap": return .flip
        case "circle", "progress", "donut", "dial": return .ring
        case "lcd", "led", "digits": return .digital
        case "simple", "big", "number", "plain", "bignumber", "big-number": return .minimal
        default: return nil
        }
    }
}

/// What a clock does when the mouse moves over it (or it is clicked).
public enum HoverAnimation: String, CaseIterable {
    case flip, spin, bounce, pulse, none

    public var displayName: String {
        switch self {
        case .flip: return "Flip"
        case .spin: return "Spin"
        case .bounce: return "Bounce"
        case .pulse: return "Glow"
        case .none: return "None"
        }
    }

    public static func parse(_ raw: String?) -> HoverAnimation? {
        guard let raw = raw?.lowercased().trimmingCharacters(in: .whitespaces) else { return nil }
        if let a = HoverAnimation(rawValue: raw) { return a }
        switch raw {
        case "rotate", "twirl": return .spin
        case "jump", "grow", "resize", "pop": return .bounce
        case "glow", "flash": return .pulse
        case "off", "false", "no": return HoverAnimation.none
        default: return nil
        }
    }
}

/// The card behind a clock.
public enum ClockBackground: String, CaseIterable {
    case glass, solid, dark, clear

    public var displayName: String {
        switch self {
        case .glass: return "Frosted glass"
        case .solid: return "Solid colour"
        case .dark: return "Dark"
        case .clear: return "No card"
        }
    }

    public static func parse(_ raw: String?) -> ClockBackground? {
        guard let raw = raw?.lowercased().trimmingCharacters(in: .whitespaces) else { return nil }
        if let b = ClockBackground(rawValue: raw) { return b }
        switch raw {
        case "frosted", "blur", "translucent": return .glass
        case "color", "colour", "filled": return .solid
        case "black", "night": return .dark
        case "none", "transparent", "off": return .clear
        default: return nil
        }
    }
}

/// Keys used in the settings file. Kept in one place so the README, the prompt and the code agree.
public enum Key {
    public static let id = "id"
    public static let title = "title"
    public static let emoji = "emoji"
    public static let date = "date"
    public static let endDate = "endDate"
    public static let repeats = "repeat"
    public static let color = "color"
    public static let style = "style"
    public static let background = "background"
    public static let hoverAnimation = "hoverAnimation"
    public static let x = "x"
    public static let y = "y"
    public static let width = "width"
    public static let hidden = "hidden"
    public static let countFrom = "countFrom"
    public static let note = "note"

    /// The order keys are written in for each clock, so the file reads naturally.
    public static let clockOrder = [id, title, emoji, date, endDate, repeats, color, style, background,
                                    hoverAnimation, x, y, width, hidden, countFrom, note]
}

/// One countdown clock. It is a thin, typed view over the raw JSON object,
/// so fields the app does not know about survive every save.
public struct ClockSpec: Equatable {
    public var raw: [String: JSONValue]

    public init(raw: [String: JSONValue]) { self.raw = raw }

    public init(title: String, date: String) {
        raw = [Key.title: .string(title), Key.date: .string(date)]
    }

    // MARK: Generic access

    public func string(_ key: String) -> String? {
        guard let s = raw[key]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return nil }
        return s
    }

    public func number(_ key: String) -> Double? { raw[key]?.doubleValue }
    public func bool(_ key: String) -> Bool? { raw[key]?.boolValue }

    public mutating func set(_ key: String, _ value: String?) {
        if let value, !value.isEmpty { raw[key] = .string(value) } else { raw.removeValue(forKey: key) }
    }

    public mutating func set(_ key: String, _ value: Double?) {
        if let value { raw[key] = .number(value) } else { raw.removeValue(forKey: key) }
    }

    public mutating func set(_ key: String, _ value: Bool?) {
        if let value { raw[key] = .bool(value) } else { raw.removeValue(forKey: key) }
    }

    // MARK: Typed fields

    public var id: String? {
        get { string(Key.id) }
        set { set(Key.id, newValue) }
    }

    public var title: String {
        get { string(Key.title) ?? string("name") ?? string("label") ?? "Untitled" }
        set { set(Key.title, newValue) }
    }

    public var emoji: String? {
        get { string(Key.emoji) ?? string("icon") }
        set { set(Key.emoji, newValue) }
    }

    /// The raw date text, e.g. "2027-05-14" or "2027-05-14T09:30".
    public var dateText: String? {
        get { string(Key.date) ?? string("start") ?? string("startDate") ?? string("target") }
        set { set(Key.date, newValue) }
    }

    public var endDateText: String? {
        get { string(Key.endDate) ?? string("end") ?? string("until") }
        set { set(Key.endDate, newValue) }
    }

    public var repeatsYearly: Bool {
        get {
            switch raw[Key.repeats] {
            case .bool(let b)?: return b
            case .string(let s)?:
                return ["yearly", "annually", "every year", "annual", "true", "yes"].contains(s.lowercased())
            default: return false
            }
        }
        set { set(Key.repeats, newValue ? "yearly" : nil) }
    }

    public var colorText: String? {
        get { string(Key.color) ?? string("colour") }
        set { set(Key.color, newValue) }
    }

    public var style: ClockStyle {
        get { ClockStyle.parse(string(Key.style)) ?? .flip }
        set { set(Key.style, newValue.rawValue) }
    }

    public var background: ClockBackground {
        get { ClockBackground.parse(string(Key.background)) ?? .glass }
        set { set(Key.background, newValue.rawValue) }
    }

    /// The clock's own hover animation, if it overrides the app-wide one.
    public var hoverAnimation: HoverAnimation? {
        get { HoverAnimation.parse(string(Key.hoverAnimation)) }
        set { set(Key.hoverAnimation, newValue?.rawValue) }
    }

    public var x: Double? {
        get { number(Key.x) }
        set { set(Key.x, newValue) }
    }

    public var y: Double? {
        get { number(Key.y) }
        set { set(Key.y, newValue) }
    }

    /// Width in screen points. The height follows from the style.
    public var width: Double {
        get {
            let w = number(Key.width) ?? number("size") ?? style.defaultWidth
            return min(max(w, 120), 1600)
        }
        set { set(Key.width, newValue.rounded()) }
    }

    public var hasPosition: Bool { x != nil && y != nil }

    public var height: Double { width / style.aspectRatio }

    public var isHidden: Bool {
        get { bool(Key.hidden) ?? false }
        set { set(Key.hidden, newValue ? true : nil) }
    }

    public var countFromText: String? {
        get { string(Key.countFrom) }
        set { set(Key.countFrom, newValue) }
    }
}

/// Settings that apply to the whole app.
public struct AppSettings: Equatable {
    public var raw: [String: JSONValue]

    public init(raw: [String: JSONValue] = [:]) { self.raw = raw }

    /// True (the usual state): the clocks sit on the wallpaper, under the desktop icons,
    /// and clicks go straight through them. False while the person is moving and resizing them.
    public var locked: Bool {
        get { raw["locked"]?.boolValue ?? true }
        set { raw["locked"] = .bool(newValue) }
    }

    public var showSeconds: Bool {
        get { raw["showSeconds"]?.boolValue ?? true }
        set { raw["showSeconds"] = .bool(newValue) }
    }

    public var hoverAnimation: HoverAnimation {
        get { HoverAnimation.parse(raw["hoverAnimation"]?.stringValue) ?? .flip }
        set { raw["hoverAnimation"] = .string(newValue.rawValue) }
    }

    /// Hide a clock once its vacation is over (unless it repeats yearly).
    public var hideFinished: Bool {
        get { raw["hideFinished"]?.boolValue ?? true }
        set { raw["hideFinished"] = .bool(newValue) }
    }

    public var showClocks: Bool {
        get { raw["showClocks"]?.boolValue ?? true }
        set { raw["showClocks"] = .bool(newValue) }
    }
}
