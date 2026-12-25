import AuthenticationServices
import SwiftUI

/// "Continue with …" for every login that the service offers, and what came of the last try. Signing up is the same press. `raised`: on the sky
struct Logins: View {
    var raised = false
    /// No wider than on a phone
    static let width: CGFloat = 400
    @Environment(SignedIn.self) private var signedIn
    @Environment(\.webAuthenticationSession) private var browser
    @Environment(\.authorizationController) private var apple

    var body: some View {
        VStack(spacing: Space.card) {
            if let failed = signedIn.failed { Happened(failed.words, raised: raised) { start(failed.login) } }
            ForEach(signedIn.logins ?? [], id: \.self) { login in
                Button { start(login) } label: { Text(A.with(login)) }.buttonStyle(LoginButton(login: login, busy: signedIn.trying == login, raised: raised))
                    .accessibilityLabel(A.with(login)).accessibilityValue(signedIn.trying == login ? W.oneMoment : "")
                    .opacity(signedIn.trying == nil || signedIn.trying == login ? 1 : 0.45)
            }
        }
        .frame(maxWidth: Self.width)
        .animation(.ease, value: signedIn.trying).animation(.ease, value: signedIn.failed)
        .sensoryFeedback(.error, trigger: signedIn.failed) { $1 != nil }
        .sensoryFeedback(.success, trigger: signedIn.person != nil) { $1 }
    }

    private func start(_ login: Login) {
        guard signedIn.trying == nil else { return }
        Task {
            if login == .apple { await signedIn.signInWithApple(asksApple) } else { await signedIn.signIn(with: login, opens) }
        }
    }

    // The browser's own session: somebody who is signed in on our website on this phone has nothing to fill in
    private func opens(_ page: URL) async throws -> URL {
        let back = signedIn.service.back
        do {
            return try await browser.authenticate(using: page, callback: .https(host: back.host() ?? "", path: back.path()), preferredBrowserSession: .shared, additionalHeaderFields: [:])
        } catch let e as ASWebAuthenticationSessionError where e.code == .canceledLogin {
            throw CancellationError()
        } catch { throw AccountService.Fault.said(A.noPage) }
    }

    private func asksApple(_ nonce: String) async throws -> AppleAccount {
        let request = ASAuthorizationAppleIDProvider().createRequest()
        request.requestedScopes = [.fullName, .email]
        request.nonce = nonce
        let its = try await apple.asks(request)
        guard let token = its.identityToken else { throw AccountService.Fault.said(A.noApple) }
        let name = its.fullName?.formatted(.name(style: .long)) ?? ""
        return AppleAccount(user: its.user, token: String(decoding: token, as: UTF8.self), name: name.isEmpty ? nil : name)
    }
}

extension AuthorizationController {
    /// Apple's own sheet. `CancellationError`: the person has closed it.
    fileprivate func asks(_ request: ASAuthorizationAppleIDRequest) async throws -> ASAuthorizationAppleIDCredential {
        do {
            if case .appleID(let its) = try await performRequest(request) { return its }
        } catch let e as ASAuthorizationError where e.code == .canceled { throw CancellationError() } catch {}
        throw AccountService.Fault.said(A.noApple)
    }
    /// What the service needs to take its authorization at Apple back. It counts for five minutes.
    func newCode() async throws -> String {
        guard let code = try await asks(ASAuthorizationAppleIDProvider().createRequest()).authorizationCode else { throw AccountService.Fault.said(A.noApple) }
        return String(decoding: code, as: UTF8.self)
    }
}

/// A login's button, and the one beside them for the way without. Apple's is drawn by the system: its logo, its words and their sizes are then as its rules
/// want them (Human Interface Guidelines, "Sign in with Apple"), black on white in the light and in the dark, and only the corners are ours. Its words are
/// 43 % as high as the button, and so are the others', so that they stay one group. `raised`: on the sky
struct LoginButton: ButtonStyle {
    var login: Login?
    var busy = false
    var raised = false

    func makeBody(configuration: Configuration) -> some View {
        Ground(login: login, busy: busy, raised: raised) { configuration.label }
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge).accessibilityShowsLargeContentViewer { configuration.label }
            .scaleEffect(configuration.isPressed ? 0.95 : 1).animation(.ease, value: configuration.isPressed)
    }

    private struct Ground<Words: View>: View {
        let login: Login?
        let busy, raised: Bool
        @ViewBuilder let words: Words
        @Environment(\.colorScheme) private var scheme
        /// 44 is what Apple recommends on an iPhone
        @ScaledMetric(relativeTo: .body) private var high = Size.touch

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: Radius.button, style: .continuous)
            if login == .apple {
                apples.frame(maxWidth: .infinity).background(.white).clipShape(shape).contentShape(shape)
                    // On white paper it would be lost. On a coloured ground, as the sky's, Apple wants no line
                    .overlay { if !raised, scheme == .light { shape.strokeBorder(.black, lineWidth: 1) } }
            } else {
                HStack(spacing: 8) {
                    if busy { ProgressView().controlSize(.small).frame(width: 20, height: 20) } else if let login { LoginMark(login: login) }
                    words
                }
                .font(.custom(Face.medium.rawValue, fixedSize: 0.43 * high)).foregroundStyle(.ink).multilineTextAlignment(.center)
                .padding(.horizontal, Space.edge).padding(.vertical, Space.card).frame(maxWidth: .infinity, minHeight: high)
                .background(raised ? Color.raised : .wash, in: shape).contentShape(shape)
            }
        }

        // Only its picture: the press is the button's around it. It makes itself no wider than 375
        private var apples: some View {
            SignInWithAppleButton(.continue) { _ in } onCompletion: { _ in }.signInWithAppleButtonStyle(.white)
                .frame(maxWidth: 375).frame(height: high).allowsHitTesting(false).accessibilityHidden(true)
                .overlay(alignment: .leading) { if busy { ProgressView().controlSize(.small).tint(.black).padding(.leading, Space.inside) } }
        }
    }
}

/// What has happened here, or why something didn't work, and then "Try again". `raised`: on the sky
struct Happened: View {
    let words: String
    let raised: Bool
    let again: (() -> Void)?
    init(_ words: String, raised: Bool = false, again: (() -> Void)? = nil) { (self.words, self.raised, self.again) = (words, raised, again) }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.picture, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            Text(words).type(.body).foregroundStyle(again == nil ? Color.ink : .fail).announced(words)
            if let again { Button(W.tryAgain, action: again).buttonStyle(LinkButton()) }
        }
        .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Space.inside).padding(.top, 12).padding(.bottom, again == nil ? 12 : 4)
        .background { if raised { shape.fill(.raised) } else { Color.clear.washed(in: shape) } }
    }
}
