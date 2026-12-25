import SwiftUI

nonisolated extension Path {
    /// A path as SVG writes it (`d`): every command there is, in both kinds of letters
    init(svg d: String) {
        self.init()
        var pen = Pen(d)
        pen.draw(into: &self)
    }
}

nonisolated private struct Pen {
    private let text: [UInt8]
    private var i = 0
    private var at = CGPoint.zero, start = CGPoint.zero
    private var before: (of: Character, point: CGPoint)?   // the last curve's second control point, for `S` and `T`

    init(_ d: String) { text = Array(d.utf8) }

    private mutating func skip() {
        while i < text.count, text[i] == 32 || text[i] == 44 || text[i] == 10 || text[i] == 9 || text[i] == 13 { i += 1 }
    }
    private mutating func command() -> Character? {
        skip()
        guard i < text.count else { return nil }
        let c = Character(UnicodeScalar(text[i]))
        guard c.isLetter else { return nil }
        i += 1
        return c
    }
    private mutating func more() -> Bool {
        skip()
        return i < text.count && !Character(UnicodeScalar(text[i])).isLetter
    }
    // "1.172-2.872" and ".7.3" are two numbers each
    private mutating func number() -> CGFloat {
        skip()
        let from = i
        var point = false, power = false
        while i < text.count {
            let c = text[i]
            if c >= 48 && c <= 57 {} else if c == 46, !point, !power { point = true } else if c == 101 || c == 69, !power { power = true } else if c == 45 || c == 43, i == from || text[i - 1] == 101 || text[i - 1] == 69 {} else { break }
            i += 1
        }
        return CGFloat(Double(String(decoding: text[from..<i], as: UTF8.self)) ?? 0)
    }
    // An arc's two flags may stand with no space after them: "0 01.5 2"
    private mutating func flag() -> Bool {
        skip()
        i += 1
        return i <= text.count && text[i - 1] == 49
    }
    private mutating func point(_ from: CGPoint?) -> CGPoint {
        let x = number(), y = number()
        return CGPoint(x: x + (from?.x ?? 0), y: y + (from?.y ?? 0))
    }
    private func turned(_ kinds: String) -> CGPoint {
        guard let before, kinds.contains(before.of) else { return at }
        return CGPoint(x: 2 * at.x - before.point.x, y: 2 * at.y - before.point.y)
    }

    mutating func draw(into path: inout Path) {
        while let c = command() {
            let from: CGPoint? = c.isLowercase ? at : nil
            var base: CGPoint? { c.isLowercase ? at : nil }
            var kind = Character(c.uppercased())
            if kind == "Z" {
                path.closeSubpath()
                at = start
                before = nil
                continue
            }
            var first = from
            repeat {
                var kept: (Character, CGPoint)?
                switch kind {
                case "M":
                    at = point(first)
                    start = at
                    path.move(to: at)
                    kind = "L"   // what follows a move without a letter are lines
                case "L":
                    at = point(base)
                    path.addLine(to: at)
                case "H":
                    at.x = number() + (base?.x ?? 0)
                    path.addLine(to: at)
                case "V":
                    at.y = number() + (base?.y ?? 0)
                    path.addLine(to: at)
                case "C":
                    let one = point(base), two = point(base), to = point(base)
                    path.addCurve(to: to, control1: one, control2: two)
                    (kept, at) = (("C", two), to)
                case "S":
                    let one = turned("C"), two = point(base), to = point(base)
                    path.addCurve(to: to, control1: one, control2: two)
                    (kept, at) = (("C", two), to)
                case "Q":
                    let one = point(base), to = point(base)
                    path.addQuadCurve(to: to, control: one)
                    (kept, at) = (("Q", one), to)
                case "T":
                    let one = turned("Q"), to = point(base)
                    path.addQuadCurve(to: to, control: one)
                    (kept, at) = (("Q", one), to)
                case "A":
                    let rx = number(), ry = number(), tilt = number(), large = flag(), sweep = flag(), to = point(base)
                    arc(into: &path, to: to, rx: abs(rx), ry: abs(ry), tilt: tilt * .pi / 180, large: large, sweep: sweep)
                    at = to
                default: return
                }
                before = kept.map { (of: $0.0, point: $0.1) }
                first = base
            } while more()
        }
    }

    // SVG gives an arc by its ends; its middle and angles from them, as in the specification's appendix B.2.4
    private func arc(into path: inout Path, to: CGPoint, rx: CGFloat, ry: CGFloat, tilt: CGFloat, large: Bool, sweep: Bool) {
        guard at != to else { return }
        guard rx > 0, ry > 0 else { return path.addLine(to: to) }
        var (rx, ry) = (rx, ry)
        let (s, c) = (sin(tilt), cos(tilt))
        let dx = (at.x - to.x) / 2, dy = (at.y - to.y) / 2
        let x = c * dx + s * dy, y = c * dy - s * dx
        let short = (x * x) / (rx * rx) + (y * y) / (ry * ry)
        if short > 1 { (rx, ry) = (rx * short.squareRoot(), ry * short.squareRoot()) }
        let under = rx * rx * y * y + ry * ry * x * x
        let k = (large == sweep ? -1 : 1) * max(0, (rx * rx * ry * ry - under) / under).squareRoot()
        let mx = k * rx * y / ry, my = -k * ry * x / rx
        let a = atan2((y - my) / ry, (x - mx) / rx), b = atan2((-y - my) / ry, (-x - mx) / rx)
        let place = CGAffineTransform(translationX: c * mx - s * my + (at.x + to.x) / 2, y: s * mx + c * my + (at.y + to.y) / 2).rotated(by: tilt).scaledBy(x: rx, y: ry)
        path.addArc(center: .zero, radius: 1, startAngle: .radians(a), endAngle: .radians(b), clockwise: !sweep, transform: place)
    }
}

/// A drawing made once, in a box of its own, that fills the room it is given and keeps its shape
nonisolated struct Drawn: Shape {
    let path: Path
    let box: CGRect

    func path(in rect: CGRect) -> Path {
        let k = min(rect.width / box.width, rect.height / box.height)
        return path.applying(CGAffineTransform(translationX: rect.midX - box.midX * k, y: rect.midY - box.midY * k).scaledBy(x: k, y: k))
    }
}
