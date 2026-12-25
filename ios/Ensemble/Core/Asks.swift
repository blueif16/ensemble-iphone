import Foundation

/// The reviews agents wait on (`watch asks`), until somebody answers them, here or anywhere else, or the agent stops waiting. The answer is
/// `window.answer`; the first one counts.
@Observable
final class Asks {
    /// One that was answered here is over, also while the answer waits to go out
    private(set) var list: [Asked] = []

    @ObservationIgnored weak var phone: Phone?
    @ObservationIgnored private var standing: [Asked] = []
    @ObservationIgnored private var timer: Task<Void, Never>?
    @ObservationIgnored private var follows = false

    func get(_ id: String) -> Asked? { list.first { $0.id == id } }

    /// Whether this card of the Inbox is one of these: its chat keeps the review from the start, and it stands there once
    func has(_ x: InboxItem) -> Bool {
        x.kind == .card && standing.contains { $0.deadline_ms > milliseconds() && $0.msg.card == x.offer }
    }

    /// Only a phone that may take part is asked.
    func follow() {
        guard let phone, follows != phone.account.may else { return }
        follows = phone.account.may
        if follows { phone.watch(.asks) } else { phone.unwatch(.asks) }
    }

    /// It was answered, or the agent no longer waits.
    func drop(_ id: String) { take(standing.filter { $0.id != id }) }

    func take(_ all: [Asked]) {
        standing = all
        changed()
        phone?.recount()
    }

    /// Looked at again when the next one is past its deadline
    func changed() {
        timer?.cancel()
        let now = milliseconds()
        let answered = Set((phone?.outbox.list ?? []).filter { $0.what == "window.answer" }.compactMap { $0.with["id"]?.string })
        let still = standing.filter { $0.deadline_ms > now && !answered.contains($0.id) }
        if list != still { list = still }
        guard let next = standing.map(\.deadline_ms).filter({ $0 > now }).min() else { return }
        timer = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(min(next - now + 50, 1e10)))
            guard !Task.isCancelled, let self else { return }
            take(standing)
        }
    }
}
