import AuthenticationServices

/// What Apple says of the person after Sign in with Apple. `name` comes only the first time that they use it for this app.
nonisolated struct AppleAccount: Sendable {
    /// Apple's own name for the person, the same for all of our apps
    let user: String
    /// Signed by Apple, for the service to read
    let token: String
    let name: String?
}

nonisolated extension AppleAccount {
    /// The person has withdrawn it in the phone's Settings.
    static func isWithdrawn(_ user: String) async -> Bool {
        (try? await ASAuthorizationAppleIDProvider().credentialState(forUserID: user)) == .revoked
    }
    /// Rings when they do so while the app runs
    static var withdrawals: some AsyncSequence<Void, Never> {
        NotificationCenter.default.notifications(named: ASAuthorizationAppleIDProvider.credentialRevokedNotification).map { _ in }
    }
}
