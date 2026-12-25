import Foundation

/// A JSON value. Written in Swift as it stands in a message: `["t": "watch", "id": .string(id), "after": .null]`. A field that is `nil` is left out.
nonisolated enum JSON: Hashable, Sendable {
    case null, bool(Bool), number(Double), string(String), list([JSON]), object([String: JSON])
}

nonisolated extension JSON {
    /// Nothing when it isn't JSON.
    init?(_ text: String) {
        self.init(data: Data(text.utf8))
    }

    init?(data: Data) {
        guard let v = try? JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed) else { return nil }
        self.init(any: v)
    }

    private init(any v: Any) {
        switch v {
        case let s as String: self = .string(s)
        case let n as NSNumber: self = CFGetTypeID(n) == CFBooleanGetTypeID() ? .bool(n.boolValue) : .number(n.doubleValue)
        case let l as [Any]: self = .list(l.map(JSON.init(any:)))
        case let o as [String: Any]: self = .object(o.mapValues(JSON.init(any:)))
        default: self = .null
        }
    }

    /// What a value of the app's is as JSON.
    init(encoding v: some Encodable) {
        self = (try? JSONEncoder().encode(v)).flatMap { JSON(data: $0) } ?? .null
    }

    func decoded<T: Decodable>(as kind: T.Type) -> T? {
        try? JSONDecoder().decode(kind, from: data)
    }

    var text: String {
        var out = ""
        write(to: &out)
        return out
    }

    var data: Data { Data(text.utf8) }

    private func write(to out: inout String) {
        switch self {
        case .null: out += "null"
        case .bool(let b): out += b ? "true" : "false"
        // A whole number stays one: the computer takes no `262144.0` for a place in a file
        case .number(let n): out += !n.isFinite ? "null" : Int(exactly: n).map(String.init) ?? "\(n)"
        case .string(let s): JSON.write(s, to: &out)
        case .list(let l):
            out += "["
            for (i, v) in l.enumerated() {
                if i > 0 { out += "," }
                v.write(to: &out)
            }
            out += "]"
        case .object(let o):
            out += "{"
            for (i, k) in o.keys.sorted().enumerated() {
                if i > 0 { out += "," }
                JSON.write(k, to: &out)
                out += ":"
                o[k]!.write(to: &out)
            }
            out += "}"
        }
    }

    private static func write(_ s: String, to out: inout String) {
        out += "\""
        for u in s.unicodeScalars {
            switch u {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            case _ where u.value < 0x20: out += "\\u" + String(format: "%04x", u.value)
            default: out.unicodeScalars.append(u)
            }
        }
        out += "\""
    }

    subscript(_ key: String) -> JSON? {
        get { object?[key] }
        set {
            var o = object ?? [:]
            o[key] = newValue
            self = .object(o)
        }
    }

    subscript(_ i: Int) -> JSON? {
        guard let list, list.indices.contains(i) else { return nil }
        return list[i]
    }

    var string: String? { if case .string(let s) = self { s } else { nil } }
    var number: Double? { if case .number(let n) = self { n } else { nil } }
    var int: Int? { number.flatMap(Int.init(exactly:)) }
    var bool: Bool? { if case .bool(let b) = self { b } else { nil } }
    var list: [JSON]? { if case .list(let l) = self { l } else { nil } }
    var object: [String: JSON]? { if case .object(let o) = self { o } else { nil } }
}

nonisolated extension JSON: Codable {
    init(from decoder: any Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let b = try? c.decode(Bool.self) { self = .bool(b) }
        else if let n = try? c.decode(Double.self) { self = .number(n) }
        else if let s = try? c.decode(String.self) { self = .string(s) }
        else if let l = try? c.decode([JSON].self) { self = .list(l) }
        else { self = .object(try c.decode([String: JSON].self)) }
    }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .null: try c.encodeNil()
        case .bool(let b): try c.encode(b)
        case .number(let n): try c.encode(n)
        case .string(let s): try c.encode(s)
        case .list(let l): try c.encode(l)
        case .object(let o): try c.encode(o)
        }
    }
}

nonisolated extension JSON: ExpressibleByStringLiteral, ExpressibleByFloatLiteral, ExpressibleByIntegerLiteral, ExpressibleByBooleanLiteral, ExpressibleByArrayLiteral, ExpressibleByDictionaryLiteral {
    init(stringLiteral s: String) { self = .string(s) }
    init(floatLiteral n: Double) { self = .number(n) }
    init(integerLiteral n: Int) { self = .number(Double(n)) }
    init(booleanLiteral b: Bool) { self = .bool(b) }
    init(arrayLiteral l: JSON...) { self = .list(l) }
    init(dictionaryLiteral fields: (String, JSON?)...) {
        self = .object(Dictionary(fields.compactMap { k, v in v.map { (k, $0) } }) { $1 })
    }
}
