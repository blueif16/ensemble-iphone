import Foundation

extension StepDesk {
    /// There is the button: over a film or pictures that wait for the person. A text is read, and not talked over
    var takesVoice: Bool {
        guard saying.can, case .answer? = foot else { return false }
        return switch subject {
        case .film, .pictures: true
        case .text, .none: false
        }
    }
    /// What the button is good for here
    var saysHow: String { isFilm ? W.holdOnce : W.holdPicture }

    /// What the person says now becomes a note where they began: at the film's second, on the picture in front, on the draft that is there. The film goes on.
    func says() -> SaysTo? {
        guard takesNotes, var one = note() else { return nil }
        /// The words that stand in it, from here
        var stood = ""
        let at = self.where(one), its = one.id
        return SaysTo(
            id: its, at: at, called: at.map { one.at == nil ? W.noteOn($0) : W.noteAt($0) }, second: one.at,
            stands: { [self] words in
                if !stood.isEmpty {
                    // They have changed it already, or taken it away: then the last words come too late
                    guard let now = notes.list.first(where: { $0.id == its }), now.words == stood else { return }
                    one = now
                }
                (one.words, stood) = (words, words)
                put(one)
            },
            falls: { [self] in if let now = notes.list.first(where: { $0.id == its }), now.words == stood { remove(its) } })
    }
}
