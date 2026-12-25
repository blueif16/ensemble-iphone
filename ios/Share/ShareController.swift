#if os(iOS)
import SwiftUI
import UIKit

/// What iOS opens when the person picks this app in another one's share menu (`NSExtensionPrincipalClass` in the Info.plist)
final class ShareController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        let given = (extensionContext?.inputItems ?? []).compactMap { $0 as? NSExtensionItem }.flatMap { $0.attachments ?? [] }
        let sheet = UIHostingController(rootView: ShareSheet(sharing: Sharing(given)) { [weak self] in self?.close(sent: $0) })
        addChild(sheet)
        sheet.view.frame = view.bounds
        sheet.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(sheet.view)
        sheet.didMove(toParent: self)
    }

    private func close(sent: Bool) {
        if sent { extensionContext?.completeRequest(returningItems: nil) } else { extensionContext?.cancelRequest(withError: CocoaError(.userCancelled)) }
    }
}
#endif
