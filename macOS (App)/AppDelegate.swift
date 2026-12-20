//
//  AppDelegate.swift
//  macOS (App)
//
//  Created by Данила Канаков on 18.12.2026.
//

import Cocoa
import Sparkle

@main
class AppDelegate: NSObject, NSApplicationDelegate {

    private var updaterController: SPUStandardUpdaterController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let window = NSApp.windows.first {
            window.styleMask.insert(.resizable)
            window.minSize = NSSize(width: 700, height: 480)
        }

        guard let info = Bundle.main.infoDictionary,
              let feed = info["SUFeedURL"] as? String,
              URL(string: feed)?.scheme == "https",
              let publicKey = info["SUPublicEDKey"] as? String,
              !publicKey.isEmpty else {
            return
        }

        updaterController = SPUStandardUpdaterController(
            startingUpdater: true,
            updaterDelegate: nil,
            userDriverDelegate: nil
        )
    }

    func updaterState() -> [String: Any] {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        return [
            "version": version,
            "configured": updaterController != nil,
            "automaticChecks": updaterController?.updater.automaticallyChecksForUpdates ?? false
        ]
    }

    @discardableResult
    func checkForUpdates() -> Bool {
        guard let updaterController else { return false }
        updaterController.checkForUpdates(nil)
        return true
    }

    func setAutomaticChecks(_ enabled: Bool) {
        updaterController?.updater.automaticallyChecksForUpdates = enabled
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return true
    }

}
