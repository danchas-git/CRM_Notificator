//
//  ViewController.swift
//  Shared (App)
//

import WebKit

#if os(iOS)
import UIKit
typealias PlatformViewController = UIViewController
#elseif os(macOS)
import Cocoa
import SafariServices
typealias PlatformViewController = NSViewController
#endif

let extensionBundleIdentifier = "dancha-s-apps.CRM-Notificator.Extension"

class ViewController: PlatformViewController, WKNavigationDelegate, WKScriptMessageHandler {

    @IBOutlet var webView: WKWebView!

    override func viewDidLoad() {
        super.viewDidLoad()

        webView.navigationDelegate = self

#if os(iOS)
        webView.scrollView.isScrollEnabled = false
#endif

        webView.configuration.userContentController.add(self, name: "controller")
        webView.loadFileURL(
            Bundle.main.url(forResource: "Main", withExtension: "html")!,
            allowingReadAccessTo: Bundle.main.resourceURL!
        )
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
#if os(iOS)
        webView.evaluateJavaScript("show('ios')")
#elseif os(macOS)
        webView.evaluateJavaScript("show('mac')")
        sendUpdaterState(to: webView)

        SFSafariExtensionManager.getStateOfSafariExtension(withIdentifier: extensionBundleIdentifier) { state, error in
            guard let state, error == nil else { return }

            DispatchQueue.main.async {
                let usesSettingsLabel: Bool
                if #available(macOS 13, *) {
                    usesSettingsLabel = true
                } else {
                    usesSettingsLabel = false
                }
                webView.evaluateJavaScript("show('mac', \(state.isEnabled), \(usesSettingsLabel))")
                self.sendUpdaterState(to: webView)
            }
        }
#endif
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
#if os(macOS)
        if let action = message.body as? String {
            handle(action: action, value: nil)
            return
        }

        guard let body = message.body as? [String: Any],
              let action = body["action"] as? String else { return }
        handle(action: action, value: body["value"])
#endif
    }

#if os(macOS)
    private func handle(action: String, value: Any?) {
        guard let appDelegate = NSApp.delegate as? AppDelegate else { return }

        switch action {
        case "open-preferences":
            SFSafariApplication.showPreferencesForExtension(withIdentifier: extensionBundleIdentifier) { error in
                guard error == nil else { return }
                DispatchQueue.main.async { NSApp.terminate(self) }
            }
        case "get-updater-state":
            sendUpdaterState(to: webView)
        case "check-updates":
            let started = appDelegate.checkForUpdates()
            let status = started ? "Проверяю обновления…" : "Канал обновлений пока не настроен."
            webView.evaluateJavaScript("setUpdateStatus('\(status)')")
        case "set-automatic-checks":
            guard let enabled = value as? Bool else { return }
            appDelegate.setAutomaticChecks(enabled)
            sendUpdaterState(to: webView)
        case "feedback":
            if let url = URL(string: "mailto:?subject=CRM%20Notificator%20%E2%80%94%20обратная%20связь") {
                NSWorkspace.shared.open(url)
            }
        default:
            break
        }
    }

    private func sendUpdaterState(to webView: WKWebView) {
        guard let appDelegate = NSApp.delegate as? AppDelegate,
              let data = try? JSONSerialization.data(withJSONObject: appDelegate.updaterState()),
              let json = String(data: data, encoding: .utf8) else { return }
        webView.evaluateJavaScript("setUpdaterState(\(json))")
    }
#endif
}
