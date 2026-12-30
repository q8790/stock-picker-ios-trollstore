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
        var code: String = ""
        if let dict = message.body as? [String: Any] {
            urls = dict["urls"] as? [String] ?? []
            code = dict["code"] as? String ?? ""
        } else if let list = message.body as? [String] {
            urls = list
        }
        openCandidates(urls, index: 0, code: code)
    }

    /// 依次尝试候选链接；https 走 Universal Link（不能做 canOpenURL 预检），
    /// scheme 先做 canOpenURL 预检，且根据 open 的完成回调判断是否真正唤起成功。
    private func openCandidates(_ urls: [String], index: Int, code: String) {
        guard index < urls.count else {
            // 全部失败：复制代码并唤起同花顺，便于用户手动搜索
            if !code.isEmpty {
                UIPasteboard.general.string = code
            }
            if let fallback = URL(string: "amihexin://"), UIApplication.shared.canOpenURL(fallback) {
                UIApplication.shared.open(fallback, options: [:], completionHandler: nil)
            }
            return
        }
        guard let url = URL(string: urls[index]) else {
            openCandidates(urls, index: index + 1, code: code)
            return
        }
        let isHttp = (url.scheme == "https" || url.scheme == "http")
        if !isHttp && !UIApplication.shared.canOpenURL(url) {
            openCandidates(urls, index: index + 1, code: code)
            return
        }
        let options: [UIApplication.OpenExternalURLOptionsKey: Any] = isHttp ? [.universalLinksOnly: true] : [:]
        UIApplication.shared.open(url, options: options) { [weak self] success in
            if success { return }
            if isHttp {
                // Universal Link 被系统拒绝时，退回 Safari 打开同花顺个股网页
                UIApplication.shared.open(url, options: [:], completionHandler: nil)
            } else {
                self?.openCandidates(urls, index: index + 1, code: code)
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
