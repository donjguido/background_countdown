import Foundation

/// A colour as red, green and blue from 0 to 1.
public struct RGB: Equatable {
    public var red: Double
    public var green: Double
    public var blue: Double

    public init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    public init(hex: UInt32) {
        red = Double((hex >> 16) & 0xFF) / 255
        green = Double((hex >> 8) & 0xFF) / 255
        blue = Double(hex & 0xFF) / 255
    }

    public var hexString: String {
        func byte(_ v: Double) -> Int { Int((min(max(v, 0), 1) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", byte(red), byte(green), byte(blue))
    }

    /// Perceived brightness, used to pick dark or light text on a solid card.
    public var luminance: Double { 0.2126 * red + 0.7152 * green + 0.0722 * blue }
}

public enum ColorSpec {
    /// Friendly names the settings file accepts, besides hex codes like "#3A86FF".
    public static let named: [String: UInt32] = [
        "red": 0xE63946, "coral": 0xFF6F59, "orange": 0xF4A259, "amber": 0xFFB703, "yellow": 0xF6D743,
        "lime": 0xA7C957, "green": 0x2A9D8F, "mint": 0x52B788, "teal": 0x219EBC, "cyan": 0x4CC9F0,
        "sky": 0x8ECAE6, "blue": 0x3A86FF, "navy": 0x1D3557, "indigo": 0x5E60CE, "purple": 0x9B5DE5,
        "violet": 0x7B2CBF, "pink": 0xF15BB5, "magenta": 0xD63384, "brown": 0x9C6644, "sand": 0xD4A373,
        "gray": 0x8D99AE, "grey": 0x8D99AE, "silver": 0xC0C7D0, "black": 0x1B1B1E, "white": 0xF8F9FA,
        "gold": 0xD4AF37
    ]

    /// Colours handed out to clocks that don't name one, in order.
    public static let palette: [UInt32] = [0x3A86FF, 0xFF6F59, 0x2A9D8F, 0x9B5DE5, 0xFFB703, 0xF15BB5, 0x219EBC, 0xA7C957]

    public static func parse(_ text: String?) -> RGB? {
        guard var s = text?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), !s.isEmpty else { return nil }
        if let hex = named[s.replacingOccurrences(of: " ", with: "")] { return RGB(hex: hex) }
        if s.hasPrefix("#") { s.removeFirst() } else if s.hasPrefix("0x") { s.removeFirst(2) }
        if s.count == 3 { s = s.map { "\($0)\($0)" }.joined() }
        guard s.count == 6, let value = UInt32(s, radix: 16) else { return nil }
        return RGB(hex: value)
    }

    public static func fallback(index: Int) -> RGB {
        RGB(hex: palette[((index % palette.count) + palette.count) % palette.count])
    }
}
