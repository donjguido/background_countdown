import Foundation

/// A JSON value that keeps every key, so the app never throws away
/// anything a person (or Claude) wrote in the settings file.
public enum JSONValue: Equatable, Codable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([JSONValue].self) {
            self = .array(value)
        } else if let value = try? container.decode([String: JSONValue].self) {
            self = .object(value)
        } else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not a JSON value")
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case .bool(let v): try container.encode(v)
        case .number(let v): try container.encode(v)
        case .string(let v): try container.encode(v)
        case .array(let v): try container.encode(v)
        case .object(let v): try container.encode(v)
        }
    }

    public var stringValue: String? {
        switch self {
        case .string(let s): return s
        case .number(let n): return JSONValue.format(number: n)
        default: return nil
        }
    }

    public var doubleValue: Double? {
        switch self {
        case .number(let n): return n
        case .string(let s): return Double(s.trimmingCharacters(in: .whitespaces))
        default: return nil
        }
    }

    public var boolValue: Bool? {
        switch self {
        case .bool(let b): return b
        case .string(let s):
            switch s.lowercased() {
            case "true", "yes", "on": return true
            case "false", "no", "off": return false
            default: return nil
            }
        case .number(let n): return n != 0
        default: return nil
        }
    }

    public var objectValue: [String: JSONValue]? {
        if case .object(let o) = self { return o }
        return nil
    }

    public var arrayValue: [JSONValue]? {
        if case .array(let a) = self { return a }
        return nil
    }

    // MARK: - Writing it back out, readable and in a sensible key order

    /// Pretty-prints the value. `keyOrder` lists the keys that should come first
    /// at each depth (looked up by the parent key); everything else follows alphabetically.
    public func prettyPrinted(keyOrder: (_ parentKey: String?) -> [String] = { _ in [] }) -> String {
        var out = ""
        write(into: &out, indent: 0, parentKey: nil, keyOrder: keyOrder)
        out += "\n"
        return out
    }

    private func write(into out: inout String, indent: Int, parentKey: String?, keyOrder: (String?) -> [String]) {
        let pad = String(repeating: "  ", count: indent)
        let innerPad = String(repeating: "  ", count: indent + 1)
        switch self {
        case .null:
            out += "null"
        case .bool(let b):
            out += b ? "true" : "false"
        case .number(let n):
            out += JSONValue.format(number: n)
        case .string(let s):
            out += JSONValue.quote(s)
        case .array(let items):
            if items.isEmpty { out += "[]"; return }
            out += "[\n"
            for (i, item) in items.enumerated() {
                out += innerPad
                // Items of an array share the array's key, so "clocks" items use the clock order.
                item.write(into: &out, indent: indent + 1, parentKey: parentKey, keyOrder: keyOrder)
                out += i == items.count - 1 ? "\n" : ",\n"
            }
            out += pad + "]"
        case .object(let dict):
            if dict.isEmpty { out += "{}"; return }
            let preferred = keyOrder(parentKey)
            let first = preferred.filter { dict[$0] != nil }
            let rest = dict.keys.filter { !preferred.contains($0) }.sorted()
            let keys = first + rest
            out += "{\n"
            for (i, key) in keys.enumerated() {
                out += innerPad + JSONValue.quote(key) + ": "
                dict[key]!.write(into: &out, indent: indent + 1, parentKey: key, keyOrder: keyOrder)
                out += i == keys.count - 1 ? "\n" : ",\n"
            }
            out += pad + "}"
        }
    }

    public static func format(number n: Double) -> String {
        if n.isNaN || n.isInfinite { return "0" }
        if n == n.rounded(), abs(n) < 1e15 {
            return String(Int64(n))
        }
        // Two decimals are plenty for positions and sizes.
        let rounded = (n * 100).rounded() / 100
        if rounded == rounded.rounded() { return String(Int64(rounded)) }
        return String(rounded)
    }

    public static func quote(_ s: String) -> String {
        var out = "\""
        for scalar in s.unicodeScalars {
            switch scalar {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            default:
                if scalar.value < 0x20 {
                    out += String(format: "\\u%04x", scalar.value)
                } else {
                    out.unicodeScalars.append(scalar)
                }
            }
        }
        out += "\""
        return out
    }
}
