import SwiftUI
import UIKit

/// Point d'entrée de l'extension « Ajouter à Pinpin » (feuille de partage d'iOS).
@objc(ShareViewController)
final class ShareViewController: UIViewController {
    private var model: ShareModel?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0xEF / 255, green: 0xF0 / 255, blue: 0xF6 / 255, alpha: 1)

        let model = ShareModel(
            close: { [weak self] in self?.finish() },
            openApp: { [weak self] url in self?.openApp(url) }
        )
        self.model = model
        let host = UIHostingController(rootView: ShareSheet(model: model))
        host.view.backgroundColor = .clear
        addChild(host)
        view.addSubview(host.view)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        host.didMove(toParent: self)

        let items = extensionContext?.inputItems.compactMap { $0 as? NSExtensionItem } ?? []
        Task { await model.load(from: items) }
    }

    private func finish() {
        extensionContext?.completeRequest(returningItems: nil)
    }

    /// Une extension ne peut pas ouvrir d'app directement : on passe par l'application hôte,
    /// trouvée dans la chaîne des répondeurs. Si iOS refuse, la feuille se ferme simplement.
    private func openApp(_ url: URL) {
        let selector = NSSelectorFromString("openURL:options:completionHandler:")
        var responder: UIResponder? = self
        while let current = responder {
            if current is UIApplication, current.responds(to: selector) {
                typealias Open = @convention(c) (NSObject, Selector, NSURL, NSDictionary, Any?) -> Void
                let open = unsafeBitCast(current.method(for: selector), to: Open.self)
                open(current, selector, url as NSURL, NSDictionary(), nil)
                break
            }
            responder = current.next
        }
        finish()
    }
}
