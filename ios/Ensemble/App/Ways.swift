import Observation

/// Where the person is: a place, in each place the pages that were opened one over the other, and over it all the tray, a sheet for what is only visited.
/// In the environment: `@Environment(Ways.self) var ways`, `ways.go(.chat(id))`. Going back is the system's (its button and its swipe), or `ways.back()`.
@Observable final class Ways {
    var place: Place = .inbox
    var paths: [Place: [Way]] = [:]
    /// What rises over the page: a new chat, the workflows, the person and their computers, one page over the other. Nothing while it is closed
    var tray: [Way]?
    /// On which computer the new chat begins that is being written, for the pill about the connection
    var begins: Computer?
    /// The new chat that opens is to be spoken, not typed: it was asked for in Control Center. Who begins to listen takes it back.
    var speaks = false
    /// Those that came out of a picture, and go back into it (Look/Grow.swift)
    private(set) var grown: Set<Way> = []
    /// The places' bar, and what falls into its pill
    let dock = Dock()
    /// Counts what was opened from outside: whatever lies over a page gives way to it (`givesWayToOther`)
    private(set) var opened = 0
    /// Somebody looks around with an example, over whatever is open here (App/LookingAround.swift)
    var example: Phone?
    #if DEBUG
    /// The pages that are drawn, also those under the tray, for who photographs them (App/Sampled.swift)
    @ObservationIgnored var drawn: Set<Way> = []
    /// The page in front is, and nothing is left of a tray that was closed
    var isDrawn: Bool { drawn.contains(here) && (tray != nil || !drawn.contains(where: Self.rises)) }
    #endif

    var here: Way { tray?.last ?? under }
    /// The page under the tray
    var under: Way { paths[place]?.last ?? Self.root(place) }
    /// One of the places itself is in front, with nothing over it but the tray
    var atRoot: Bool { paths[place]?.isEmpty ?? true }

    /// `grows`: out of the picture that was pressed, which has said so (`.grows(to: way)`)
    func go(_ way: Way, grows: Bool = false) {
        if Self.rises(way) {
            if tray?.last != way { tray = (tray ?? []) + [way] }
            return
        }
        tray = nil
        if let place = Self.place(way) {
            self.place = place
            paths[place] = nil
        } else if under != way {
            if grows { grown.insert(way) } else { grown.remove(way) }
            paths[place, default: []].append(way)
        }
    }
    func back() {
        if let up = tray?.dropLast() { tray = up.isEmpty ? nil : Array(up) } else if paths[place]?.isEmpty == false { paths[place]?.removeLast() }
    }
    /// This page gives its place to another: a new chat that has begun, so that back leads to where the person came from
    func instead(_ way: Way) {
        back()
        go(way)
    }
    /// From outside, a notification or a link: in the Inbox, over what the page belongs to. The other places stay as they were left.
    ///
    /// Any app and any page can open a link. "Add a device" lets one in as soon as it is open, so from outside it goes only as far as the button for it.
    func open(_ way: Way) {
        opened += 1
        guard here != way else { return }
        if way == .join { return open(.computer) }
        if Self.rises(way) { return tray = way == .account ? [.computer, way] : [way] }
        if Self.place(way) != nil { return go(way) }
        (tray, place) = (nil, .inbox)
        grown.remove(way)
        paths[.inbox] = if case .step(let chat, _) = way { [.chat(chat), way] } else { [way] }
    }
    /// The phone belongs to no computer any more: what was opened is on none that the next one has
    func forget() { (place, paths, tray, begins, grown) = (.inbox, [:], nil, nil, []) }

    /// Whether it is a page of the tray
    static func rises(_ way: Way) -> Bool {
        switch way {
        case .new, .run, .workflows, .workflow, .computer, .join, .account: true
        default: false
        }
    }
    static func place(_ way: Way) -> Place? {
        switch way {
        case .inbox: .inbox
        case .chats: .chats
        case .projects: .projects
        default: nil
        }
    }
    static func root(_ place: Place) -> Way {
        switch place {
        case .inbox: .inbox
        case .chats: .chats
        case .projects: .projects
        }
    }
}
