#if os(iOS)
import ImageIO
import SwiftUI
import UserNotifications
import UserNotificationsUI

/// A notification that was opened: the picture whole, what is asked, a command as what it is, and with a question its own choices as buttons. iOS draws the frame
/// and the buttons, and hands what is pressed to the app (Ensemble/Notify/Answering.swift). All of it was put on the notification by Notices/, or by whoever can
/// send through Apple: there are no keys here to tell the two apart, so the app opens the sealed one again before it takes an answer. One thing is decided here, since
/// nobody else can know it: Allow is there only while all that is asked can be seen (`PermissionRoom`). Nothing is fetched. The extension may have only this one controller, so its page is a view.
final class NoticeController: UIViewController, UNNotificationContentExtension {
    private var shown: UNNotificationContent?
    private var opened = OpenedNotice()
    private var ticked: [String] = []
    private var picture: CGImage?
    private var page: (any UIView & UIContentView)?
    private var drawn: Drawn?
    /// How high the page is with all of it
    private var needs: CGFloat = 0
    /// iOS has had its time to make the page as high as it was asked to
    private var settled = false
    private var settles: Task<Void, Never>?
    /// All of a permission is before the person
    private var seen = false

    private let looked = UILabel()

    /// For what the page was drawn. `grown`: how much larger the person's letters are than usual
    private struct Drawn: Equatable { var width, grown: CGFloat, isShort = false }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(Color.paper)
    }

    /// Also when another one about the same chat comes in behind it. This one stays then, under the finger that is about to answer it.
    func didReceive(_ notification: UNNotification) { if shown == nil { show(notification.request.content) } }

    func didReceive(_ response: UNNotificationResponse, completionHandler done: @escaping @Sendable (UNNotificationContentExtensionResponseOption) -> Void) {
        guard let press = Press(id: response.actionIdentifier) else { return done(.dismissAndForwardAction) }
        let its = response.notification.request.content
        // Nobody answers what they haven't seen
        guard its.userInfo["sealed"] as? String == shown?.userInfo["sealed"] as? String else {
            show(its)
            return done(.doNotDismiss)
        }
        guard case .tick(let id) = press else { return done(.dismissAndForwardAction) }
        if ticked.contains(id) { ticked.removeAll { $0 == id } } else { ticked.append(id) }
        offers()
        done(.doNotDismiss)
    }

    private func show(_ its: UNNotificationContent) {
        (shown, opened, ticked) = (its, OpenedNotice(its.userInfo) ?? OpenedNotice(), [])
        picture = its.attachments.first.flatMap { Self.picture($0.url) }
        settles?.cancel()
        (drawn, settles, settled, seen) = (nil, nil, false, false)
        offers()
        view.setNeedsLayout()
    }

    private var buttons: Buttons? { shown.flatMap { Buttons(rawValue: $0.categoryIdentifier) } }

    private func offers() {
        guard let buttons else { return }
        extensionContext?.notificationActions = buttons.actions(opened.choices, ticked: opened.several ? ticked : nil, seen: seen)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard let shown, let window = view.window, view.bounds.width > 0 else { return }
        var look = Drawn(width: view.bounds.width, grown: UIFontMetrics.default.scaledValue(for: 100, compatibleWith: traitCollection) / 100)
        if drawn?.width != look.width || drawn?.grown != look.grown { needs = draw(shown, look) }
        var (asks, height, whole) = (needs, needs, false)
        if buttons == .allow || buttons == .decline {
            let room = PermissionRoom(needs: needs, has: view.bounds.height, settled: settled, screen: high(window), grown: look.grown)
            look.isShort = room.isShort
            asks = min(draw(shown, look), room.most)
            height = room.isShort && settled ? min(asks, view.bounds.height) : asks
            whole = room.isWhole
        }
        page?.frame = CGRect(x: 0, y: 0, width: look.width, height: height)
        let of = window.screen
        if (looked.text ?? "").count < 9000 { looked.text = (looked.text ?? "") + "[needs \(needs) has \(view.bounds.height) wide \(view.bounds.width) settled \(settled) short \(look.isShort) whole \(whole) asks \(asks) high \(high(window)) grown \(look.grown) screen \(of.bounds) native \(of.nativeBounds) by \(of.nativeScale) main \(UIScreen.main.bounds) window \(window.bounds) scene \(window.windowScene?.coordinateSpace.bounds ?? .zero) way \(window.windowScene?.effectiveGeometry.interfaceOrientation.rawValue ?? -1) class \(traitCollection.verticalSizeClass.rawValue) \(traitCollection.horizontalSizeClass.rawValue) idiom \(traitCollection.userInterfaceIdiom.rawValue) safe \(view.safeAreaInsets) cut \(opened.isCut) kind \(shown.categoryIdentifier)] " }
        looked.accessibilityLabel = looked.text
        looked.font = .systemFont(ofSize: 4)
        looked.frame = CGRect(x: 0, y: 0, width: 60, height: 12)
        looked.isAccessibilityElement = true
        if looked.superview == nil { view.addSubview(looked) }
        if preferredContentSize.height != asks { preferredContentSize = CGSize(width: look.width, height: asks) }
        if seen != whole {
            seen = whole
            offers()
        }
        if settles == nil {
            settles = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(700))
                if Task.isCancelled { return }
                self?.settled = true
                self?.view.setNeedsLayout()
            }
        }
    }

    /// Comes back with how high the page would be
    private func draw(_ shown: UNNotificationContent, _ look: Drawn) -> CGFloat {
        if drawn != look {
            drawn = look
            let its = UIHostingConfiguration {
                NoticePage(title: shown.title, text: shown.body, opened: opened, picture: picture, width: look.width, isShort: look.isShort)
            }.margins(.all, 0)
            if let page { page.configuration = its } else {
                let new = its.makeContentView()
                view.addSubview(new)
                page = new
            }
        }
        return page?.systemLayoutSizeFitting(CGSize(width: look.width, height: 0), withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel).height ?? 0
    }

    /// The screen, as the phone is held: on its side, and with an iPad, the shorter one, whatever the screen says of itself
    private func high(_ window: UIWindow) -> CGFloat {
        let its = window.screen.bounds.size
        let lies = traitCollection.verticalSizeClass == .compact || window.windowScene?.effectiveGeometry.interfaceOrientation.isLandscape == true
        return lies || traitCollection.userInterfaceIdiom == .pad ? min(its.width, its.height) : max(its.width, its.height)
    }

    /// Only as many pixels as are seen: an extension has little memory
    private static func picture(_ file: URL) -> CGImage? {
        let mine = file.startAccessingSecurityScopedResource()
        defer { if mine { file.stopAccessingSecurityScopedResource() } }
        guard let source = CGImageSourceCreateWithURL(file as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                                                               kCGImageSourceShouldCacheImmediately: true, kCGImageSourceThumbnailMaxPixelSize: 1300] as CFDictionary)
    }
}

/// What is ours in it, after the design "Answering where it rings"
private struct NoticePage: View {
    let title, text: String
    let opened: OpenedNotice
    let picture: CGImage?
    let width: CGFloat
    /// There is no room for all of it
    let isShort: Bool

    var body: some View {
        let parts = opened.parts(text)
        VStack(alignment: .leading, spacing: 0) {
            if let picture {
                Image(decorative: picture, scale: 1).resizable().scaledToFit().frame(width: width, height: min(420, width * CGFloat(picture.height) / CGFloat(picture.width)))
                    .background(.stage).overlay {
                        if opened.isFilm { FixedIcon(.play, 28).foregroundStyle(.white).frame(width: 56, height: 56).background(Color.overPicture.opacity(0.7), in: .circle) }
                    }
                    .accessibilityElement().accessibilityLabel(opened.isFilm ? W.filmFirst : W.noPicture).accessibilityAddTraits(.isImage)
            }
            // Where the room ends it is the command that is cut, and never the line that says so
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: title).type(.small).foregroundStyle(.ink2).lineLimit(2).layoutPriority(2)
                if !parts.before.isEmpty { Text(verbatim: parts.before).type(.small).foregroundStyle(.ink2).padding(.top, 2) }
                Text(verbatim: parts.asked).type(parts.asked.count > 120 ? .body : .head).foregroundStyle(.ink).padding(.top, 8).layoutPriority(1)
                if opened.several { Text(verbatim: W.several).type(.small).foregroundStyle(.ink2).padding(.top, 6) }
                if !parts.after.isEmpty { after(parts.after) }
                if isShort || opened.isCut { Text(verbatim: W.commandLonger).type(.small).foregroundStyle(.ink2).padding(.top, 6).layoutPriority(2) }
            }
            .padding(EdgeInsets(top: 16, leading: 20, bottom: 20, trailing: 20))
        }
        .frame(width: width, alignment: .leading).background(.paper)
    }

    @ViewBuilder private func after(_ words: String) -> some View {
        if opened.isCommand {
            // A line ends between two words of it and never at a hyphen, which would look like one that divides a word
            Text(verbatim: words.replacing("-", with: "-\u{2060}")).font(.code).lineSpacing(4).foregroundStyle(.ink)
                .accessibilityLabel(Text(verbatim: "\(W.command): \(words)").speechAlwaysIncludesPunctuation()).padding(.top, 12)
        } else {
            Text(verbatim: words).type(.body).foregroundStyle(.ink).padding(.top, 6)
        }
    }
}
#endif
