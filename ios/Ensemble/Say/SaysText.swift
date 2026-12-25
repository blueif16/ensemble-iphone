import Foundation

/// What the person says goes into a field, behind what is written there. They may say more while the last words of the time before are still on their way:
/// each finds its place. What they type meanwhile stays as they type it.
final class SaysText {
    private let read: () -> String
    private let write: (String) -> Void
    /// What was written there, and what was said since, one after the other
    private var before = ""
    private var said: [(id: Int, words: String)] = []
    private var count = 0
    private var all: String { said.reduce(before) { Spoken.join($0, $1.words) } }

    init(read: @escaping () -> String, write: @escaping (String) -> Void) { (self.read, self.write) = (read, write) }

    func says() -> SaysTo {
        if read() != all { (before, said) = (read(), []) }
        count += 1
        let id = count
        said.append((id, ""))
        return SaysTo(grows: { [self] in put(id, $0) }, stands: { [self] in put(id, $0) }, falls: { [self] in put(id, "") })
    }

    private func put(_ id: Int, _ words: String) {
        guard read() == all, let i = said.firstIndex(where: { $0.id == id }) else { return }
        said[i].words = words
        write(all)
    }
}

extension Saying {
    /// What they say goes into this field. `keep`: once they have let go, also when its page is gone by then
    func writes(read: @escaping () -> String, write: @escaping (String) -> Void, keep: @escaping (String) -> Void) {
        let text = SaysText(read: read) { [weak self] in
            write($0)
            if self?.now == nil { keep($0) }
        }
        goes = { text.says() }
    }
}
