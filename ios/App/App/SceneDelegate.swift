import UIKit
import Capacitor
import WebKit

class SceneDelegate: UIResponder, UIWindowSceneDelegate, WKScriptMessageHandler {
    var window: UIWindow?
    private var nativeOpenAttached = false

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }

        window = UIWindow(windowScene: windowScene)
        window?.rootViewController = CAPBridgeViewController()
        window?.makeKeyAndVisible()

        // 页面里的按钮点击股票后通过 window.webkit.messageHandlers.nativeOpen 交给原生拉起同花顺
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            self?.attachNativeOpenHandler()
        }

        SceneDelegateProxy.shared.scene(scene, willConnectTo: session, options: connectionOptions)
    }

    private func findWebView(in view: UIView) -> WKWebView? {
        if let webView = view as? WKWebView { return webView }
        for subview in view.subviews {
            if let webView = findWebView(in: subview) { return webView }
        }
        return nil
    }

    private func attachNativeOpenHandler() {
        guard !nativeOpenAttached, let root = window?.rootViewController else { return }
        guard let webView = findWebView(in: root.view) else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                self?.attachNativeOpenHandler()
            }
            return
        }
        webView.configuration.userContentController.add(self, name: "nativeOpen")
        nativeOpenAttached = true
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == "nativeOpen" else { return }
        var urls: [String] = []
        if let dict = message.body as? [String: Any], let list = dict["urls"] as? [String] {
            urls = list
        } else if let list = message.body as? [String] {
            urls = list
        }
        // 依次尝试：同花顺官方 client:// 分时页 -> amihexin:// -> hexin:// -> 同花顺网页兜底
        for candidate in urls {
            guard let url = URL(string: candidate) else { continue }
            if UIApplication.shared.canOpenURL(url) {
                UIApplication.shared.open(url, options: [:], completionHandler: nil)
                return
            }
        }
    }

    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
        SceneDelegateProxy.shared.scene(scene, openURLContexts: URLContexts)
    }

    func scene(_ scene: UIScene, continue userActivity: NSUserActivity) {
        SceneDelegateProxy.shared.scene(scene, continue: userActivity)
    }
}
