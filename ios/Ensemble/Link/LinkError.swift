/// What went wrong, by the page's codes. `left`: how many tries a number still has.
nonisolated struct LinkError: Error {
    let code: String
    var words = ""
    var left: Int?
}
