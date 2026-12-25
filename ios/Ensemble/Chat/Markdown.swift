import Foundation

// What agents write (Markdown), read into blocks. It becomes nothing but text here, and a link only leaves for the web.

// So that no text can hold the phone up: marks are looked for in pieces of this length, because looking costs the square of it,
// things in things end at a depth nobody writes, and a paragraph longer than `paragraph` is plain words, as is all that comes
// after `long`.
nonisolated enum Limit {
    static let piece = 1500
    static let paragraph = 20000
    static let deep = 8
    static let long = 100_000
}

// One block as it is written, with the line it begins at
nonisolated struct Block: Equatable, Sendable {
    nonisolated enum Kind: String, Sendable { case code, head, rule, quote, table, list, p, plain }
    var kind: Kind
    var text: String
    var level = 0
    var from: Int
}

// What stands in a line
nonisolated indirect enum Inline: Equatable, Sendable {
    case text(String), code(String), strong([Inline]), em([Inline]), struck([Inline])
    case link(WebAddress, String, named: Bool)  // `named`: its whole address can't be seen, so the person is asked before it opens
    case name(String)  // a link to anything but the web is its words
    case picture(String, String)
    case newLine
}

// A block read to the end
nonisolated indirect enum Passage: Equatable, Sendable {
    case head(Int, [Inline]), code(String), plain(String), rule, quote([Passage]), list(Listed), table([[[Inline]]]), p([Inline])
}

nonisolated struct Listed: Equatable, Sendable {
    nonisolated struct Item: Equatable, Sendable {
        nonisolated enum Part: Equatable, Sendable { case words([Inline]), more([Inline]), list(Listed) }
        var did: Bool?  // a task, and whether it is done
        var parts: [Part]
    }
    var numbered: Bool
    var start = 1
    var items: [Item] = []
}

// An address of the web as it will be opened
nonisolated struct WebAddress: Equatable, Sendable {
    let url: URL
    let host: String  // with its port
    var href: String { url.absoluteString }
    var origin: String { "\(url.scheme ?? "")://\(host)" }

    init?(_ to: String) {
        let cut = to.firstIndex { $0 == "?" || $0 == "#" } ?? to.endIndex
        let trimmed = Like.trim(to[..<cut].replacingOccurrences(of: "\\", with: "/") + to[cut...])
        guard var c = URLComponents(string: trimmed), let scheme = c.scheme?.lowercased(), ["http", "https"].contains(scheme) else { return nil }
        guard let name = c.encodedHost?.lowercased(), !name.isEmpty else { return nil }
        c.scheme = scheme
        c.encodedHost = name
        if c.port == (scheme == "http" ? 80 : 443) { c.port = nil }
        if c.percentEncodedPath.isEmpty { c.percentEncodedPath = "/" }
        guard let url = c.url else { return nil }
        self.url = url
        host = name + (c.port.map { ":\($0)" } ?? "")
    }
}

// The patterns, with a browser's idea of a letter, a digit, a space and a line's end
nonisolated enum Like {
    private static let s = #"\t\n\x0B\f\r \u00A0\u1680\u2000-\u200A\u2028\u2029\u202F\u205F\u3000\uFEFF"#
    private static func re(_ pattern: String, _ options: NSRegularExpression.Options = []) -> NSRegularExpression {
        let p = pattern.replacingOccurrences(of: "§s", with: s).replacingOccurrences(of: "§w", with: "A-Za-z0-9_").replacingOccurrences(of: "§.", with: #"[^\n\r\u2028\u2029]"#)
        return try! NSRegularExpression(pattern: p, options: options)
    }
    static let fence = re("^[§s]*(```|~~~)")
    static let head = re("^(#{1,6})[§s]+(§.*)")
    static let headEnd = re(#"[§s]#+\z"#)
    static let rule = re(#"^[§s]*([-*_])([§s]*\1){2,}[§s]*\z"#)
    static let quote = re("^[§s]*>")
    static let quoteMark = re("^[§s]*>[§s]?")
    static let table = re(#"^[§s]*\|§.*\|[§s]*\z"#)
    static let tableLine = re(#"^[§s|:-]+\z"#)
    static let item = re("^[§s]*([-*+]|[0-9]+[.)])[§s]+")
    static let itemParts = re("^([§s]*)([-*+]|[0-9]+[.)])[§s]+(§.*)")
    static let task = re(#"^\[([ xX])\][§s]+(§.*)"#)
    static let endsList = re("^(#{1,6}[§s]|```)")
    static let endsWords = re("^(#{1,6}[§s]|[§s]*```|[§s]*>)")
    static let inline = re(#"(?<!`)(`+)(?!`)(§.+?)(?<!`)\1(?!`)|\*\*(§.+?)\*\*|__(§.+?)__|(?<![§w*])\*(?![§s])(§.+?)\*(?![§w])|(?<![§w_])_(?![§s])(§.+?)_(?![§w])|~~(§.+?)~~|!?\[([^\]]*)\]\(([^)§s]+)(?:[§s][^)]*)?\)|(https?://[^§s<>)\]]+[^§s<>)\].,;:!?])"#)
    static let picture = re(#"^(?![§w]+:|//)§.*\.(png|jpe?g|webp|gif|svg|avif)\z"#, .caseInsensitive)
    static let site = re(#"^(?:https?://)?(?:[§w-]+\.)+[a-z]{2,}(?:[/:?#]|\z)"#, .caseInsensitive)

    static func has(_ re: NSRegularExpression, _ text: String) -> Bool { re.firstMatch(in: text, range: whole(text)) != nil }
    static func parts(_ re: NSRegularExpression, _ text: String) -> [String]? {
        guard let m = re.firstMatch(in: text, range: whole(text)) else { return nil }
        let t = text as NSString
        return (0..<m.numberOfRanges).map { m.range(at: $0).location == NSNotFound ? "" : t.substring(with: m.range(at: $0)) }
    }
    static func without(_ re: NSRegularExpression, _ text: String) -> String { re.stringByReplacingMatches(in: text, range: whole(text), withTemplate: "") }
    static func whole(_ text: String) -> NSRange { NSRange(location: 0, length: text.utf16.count) }

    private static let space = CharacterSet(charactersIn: "\t\n\u{B}\u{C}\r \u{A0}\u{1680}\u{2028}\u{2029}\u{202F}\u{205F}\u{3000}\u{FEFF}").union(CharacterSet(charactersIn: "\u{2000}"..."\u{200A}"))
    static func trim(_ text: String) -> String { text.trimmingCharacters(in: space) }
}

// The text in blocks, each with the line it begins at. While an answer grows only its end is read again: a block is over as soon as
// another one has begun on a line that is whole.
nonisolated struct Blocks: Sendable {
    private(set) var all: [Block] = []
    private var text = ""
    private var over = 0  // how many of `all` can't change any more
    private var at = (byte: 0, line: 0)  // where the first that can begins
    private(set) var read = 0  // lines looked at so far, for the trial

    init(_ text: String = "") { take(text) }

    mutating func take(_ next: String) {
        let next = next.utf8.contains(13) ? String(decoding: next.utf8.filter { $0 != 13 }, as: UTF8.self) : next
        if next == text { return }
        // Byte by byte: `hasPrefix` goes letter by letter as soon as one of them isn't ASCII, and this runs for each change of a text that grows
        if !next.utf8.starts(with: text.utf8) || next.hasPrefix("---\n") { (over, at) = (0, (0, 0)) }
        text = next
        var lines = next.utf8.dropFirst(at.byte).split(separator: 10, omittingEmptySubsequences: false).map { String(Substring($0)) }
        var bytes = [at.byte]
        for l in lines { bytes.append(bytes.last! + l.utf8.count + 1) }
        if at.line == 0, lines[0] == "---", let end = lines.dropFirst().firstIndex(of: "---") {
            for i in 0...end { lines[i] = "" }
        }
        read += lines.count
        let new = Self.read(lines).map { b in var b = b; b.from += at.line; return b }
        all = all.prefix(over) + new
        if let last = new.lastIndex(where: { $0.from - at.line < lines.count - 1 }), last > 0 {
            over += last
            at = (bytes[new[last].from - at.line], new[last].from)
        }
    }

    private static func read(_ lines: [String]) -> [Block] {
        var out: [Block] = []
        var i = 0
        nonisolated func body(_ more: (Int) -> Bool) -> [String] {
            let from = i
            while i < lines.count, more(i) { i += 1 }
            return Array(lines[from..<i])
        }
        nonisolated func put(_ kind: Block.Kind, _ text: String, level: Int = 0, from: Int) { out.append(Block(kind: kind, text: text, level: level, from: from)) }
        while i < lines.count {
            let from = i
            let l = lines[i]
            if Like.trim(l).isEmpty {
                i += 1
            } else if let m = Like.parts(Like.fence, l) {
                i += 1
                let text = body { !Like.trim(lines[$0]).hasPrefix(m[1]) }
                i += 1
                put(.code, text.joined(separator: "\n"), from: from)
            } else if let m = Like.parts(Like.head, l) {
                i += 1
                put(.head, Like.without(Like.headEnd, m[2]), level: m[1].count, from: from)
            } else if Like.has(Like.rule, l) {
                i += 1
                put(.rule, "", from: from)
            } else if Like.has(Like.quote, l) {
                put(.quote, body { Like.has(Like.quote, lines[$0]) }.map { Like.without(Like.quoteMark, $0) }.joined(separator: "\n"), from: from)
            } else if Like.has(Like.table, l), i + 1 < lines.count, Like.has(Like.tableLine, lines[i + 1]) {
                put(.table, body { lines[$0].utf8.contains(124) }.joined(separator: "\n"), from: from)
            } else if Like.has(Like.item, l) {
                put(.list, body { !Like.trim(lines[$0]).isEmpty && !Like.has(Like.endsList, lines[$0]) }.joined(separator: "\n"), from: from)
            } else {
                // The first line is taken whatever it is, so a text always comes to its end
                put(.p, body { n in n == from || (!Like.trim(lines[n]).isEmpty && !Like.has(Like.endsWords, lines[n]) && !Like.has(Like.item, lines[n])) }.joined(separator: "\n"), from: from)
            }
        }
        return out
    }
}

// A list while it is read, since a list inside an item is found after the item
private nonisolated final class Making {
    var numbered = false
    var start = 1
    var items: [Item] = []
    nonisolated final class Item {
        enum Part { case words([Inline]), more([Inline]), list(Making) }
        let did: Bool?
        var parts: [Part]
        init(_ did: Bool?, _ words: [Inline]) { (self.did, parts) = (did, [.words(words)]) }
    }
    nonisolated func done() -> Listed {
        Listed(numbered: numbered, start: start, items: items.map { i in
            Listed.Item(did: i.did, parts: i.parts.map { part in
                switch part {
                case .words(let w): .words(w)
                case .more(let w): .more(w)
                case .list(let l): .list(l.done())
                }
            })
        })
    }
}

nonisolated enum Reading {
    // Cut where a sentence ends, else between words, so that hardly a mark is cut in two
    private static func pieces(_ text: String) -> [String] {
        var rest = text as NSString
        var out: [String] = []
        while rest.length > Limit.piece {
            let part = rest.substring(to: Limit.piece) as NSString
            let dot = part.range(of: ". ", options: .backwards).location
            let space = part.range(of: " ", options: .backwards).location
            let end = dot != NSNotFound ? dot + 1 : space == NSNotFound ? -1 : space
            let at = end > Limit.piece / 3 ? end : rest.rangeOfComposedCharacterSequence(at: Limit.piece).location
            out.append(rest.substring(to: max(at, 1)))
            rest = rest.substring(from: max(at, 1)) as NSString
        }
        return out + [rest as String]
    }

    static func inline(_ text: String, own: String? = nil, _ deep: Int = 0) -> [Inline] {
        let length = text.utf16.count
        if text.isEmpty { return [] }
        if deep > Limit.deep || length > Limit.paragraph { return [.text(text)] }
        if length > Limit.piece { return pieces(text).flatMap { inline($0, own: own, deep) } }
        let t = text as NSString
        var out: [Inline] = []
        var at = 0
        while let m = Like.inline.firstMatch(in: text, range: NSRange(location: at, length: length - at)) {
            if m.range.location > at { out.append(.text(t.substring(with: NSRange(location: at, length: m.range.location - at)))) }
            nonisolated func got(_ k: Int) -> String? { m.range(at: k).location == NSNotFound ? nil : t.substring(with: m.range(at: k)) }
            if let code = got(2) {
                out.append(.code(code))
            } else if let b = got(3) ?? got(4) {
                out.append(.strong(inline(b, own: own, deep + 1)))
            } else if let i = got(5) ?? got(6) {
                out.append(.em(inline(i, own: own, deep + 1)))
            } else if let s = got(7) {
                out.append(.struck(inline(s, own: own, deep + 1)))
            } else if let to = got(9) ?? got(10) {
                let label = got(8) ?? ""
                out.append(t.character(at: m.range.location) == 33 && Like.has(Like.picture, to) ? .picture(to, label) : link(to, label, own: own))
            }
            at = m.range.location + m.range.length
        }
        if at < length { out.append(.text(t.substring(from: at))) }
        return out
    }

    // A link only leaves for the web. One whose whole address can be seen goes there at once; any other is `named`, and the person is asked
    // with the address before it opens: what stands behind a site's name can carry something out. The service's own address (`own`) is no
    // place for one to go: it could carry a code.
    private static func link(_ to: String, _ label: String, own: String?) -> Inline {
        guard let a = WebAddress(to), a.origin != own else { return .name(label.isEmpty ? to : label) }
        // "https://" and a lone "/" at the end go unsaid
        nonisolated func short(_ x: String) -> String {
            let x = x.hasPrefix("https://") ? String(x.dropFirst(8)) : x
            return x.hasSuffix("/") && !x.dropLast().isEmpty && !x.dropLast().contains(where: { "/?#".contains($0) }) ? String(x.dropLast()) : x
        }
        let all = short(a.href)
        let says = label.isEmpty ? "" : short(Like.trim(label))
        let site = Like.has(Like.site, says)
        return .link(a, !says.isEmpty && !site ? label : all, named: !((says.isEmpty || says == all) && (a.url.user() ?? "").isEmpty))
    }

    private static func lines(_ text: String, own: String?) -> [Inline] {
        text.components(separatedBy: "\n").enumerated().flatMap { i, l in
            (i == 0 ? [] : [l.hasSuffix("  ") ? .newLine : .text(" ")]) + inline(Like.trim(l), own: own)
        }
    }

    private static func list(_ text: String, own: String?) -> Listed? {
        var root: Making?
        var stack: [(deep: Int, list: Making?)] = [(-1, nil)]
        var item: Making.Item?
        for l in text.components(separatedBy: "\n") {
            guard let m = Like.parts(Like.itemParts, l) else {
                item?.parts.append(.more(inline(Like.trim(l), own: own)))
                continue
            }
            let deep = m[1].utf16.reduce(0) { $0 + ($1 == 9 ? 4 : 1) }
            while stack.count > 1, stack.last!.deep > deep { stack.removeLast() }
            if stack.last!.deep < deep, stack.count <= Limit.deep {
                let new = Making()
                if let n = m[2].first, n.isASCII, n.isNumber { (new.numbered, new.start) = (true, Int(m[2].dropLast()) ?? 1) }
                if let item { item.parts.append(.list(new)) } else { root = new }
                stack.append((deep, new))
            }
            let task = Like.parts(Like.task, m[3])
            let new = Making.Item(task.map { $0[1] != " " }, inline(task?[2] ?? m[3], own: own))
            stack.last!.list?.items.append(new)
            item = new
        }
        return root?.done()
    }

    // Whatever can't be drawn stands there in plain words: it must never stop the rest
    static func passage(_ b: Block, own: String? = nil, _ deep: Int = 0) -> Passage {
        if b.kind != .code, b.text.utf16.count > Limit.long { return .plain(b.text) }
        switch b.kind {
        case .head: return .head(b.level, inline(b.text, own: own))
        case .code: return .code(b.text)
        case .plain: return .plain(b.text)
        case .rule: return .rule
        case .quote: return deep < Limit.deep ? .quote(Blocks(b.text).all.map { passage($0, own: own, deep + 1) }) : .plain(b.text)
        case .list: return list(b.text, own: own).map(Passage.list) ?? .plain(b.text)
        case .table:
            let rows = b.text.components(separatedBy: "\n").map { r in
                var r = Like.trim(r)
                if r.hasPrefix("|") { r.removeFirst() }
                if r.hasSuffix("|") { r.removeLast() }
                return r.components(separatedBy: "|").map { inline(Like.trim($0), own: own) }
            }
            return .table([rows[0]] + rows.dropFirst(2))
        case .p: return .p(lines(b.text, own: own))
        }
    }

    // All of a text; what comes after `most` of it is plain words
    static func passages(_ blocks: [Block], own: String? = nil, most: Int = Limit.long) -> [Passage] {
        var sum = 0
        return blocks.map { b in
            sum += b.text.utf16.count
            return sum > most && b.kind != .code ? .plain(b.text) : passage(b, own: own)
        }
    }
}
