import UserNotifications
import CryptoKit
import Foundation
import SafariServices
import Security

final class SafariWebExtensionHandler: NSObject, NSExtensionRequestHandling {
    private let keychainService = "CRM_Notificator.ntfy"
    private let keychainAccount = "topic"
    private let ntfyServer = "https://ntf-ai.app"
    private let settingsSuiteName = "ZG56ASH4H9.CRM_Notificator.shared"

    func beginRequest(with context: NSExtensionContext) {
        guard
            let item = context.inputItems.first as? NSExtensionItem,
            let message = item.userInfo?[SFExtensionMessageKey] as? [String: Any],
            let action = message["action"] as? String
        else {
            reply(to: context, with: ["ok": false, "error": "Bad request"])
            return
        }

        switch action {
        case "setTopic":
            guard
                let topic = message["topic"] as? String,
                topic.range(of: "^[A-Za-z0-9_-]{8,200}$", options: .regularExpression) != nil
            else {
                reply(to: context, with: ["ok": false, "error": "Invalid topic"])
                return
            }

            let saved = saveTopic(topic)
            reply(to: context, with: [
                "ok": saved,
                "error": saved ? "" : "Keychain error"
            ])

        case "hasTopic":
            reply(to: context, with: [
                "ok": true,
                "hasTopic": loadTopic() != nil
            ])

        case "test":
            sendNotification(to: context, sender: nil, text: nil, isTest: true)

        case "notify":
            sendNotification(
                to: context,
                sender: message["sender"] as? String,
                text: message["text"] as? String,
                time: message["time"] as? String,
                isTest: false
            )

        default:
            reply(to: context, with: ["ok": false, "error": "Unknown action"])
        }
    }

    private var sharedKeychainGroup: String? {
        Bundle.main.infoDictionary?["CRMSharedKeychainAccessGroup"] as? String
    }

    private var legacyKeychainGroup: String? {
        Bundle.main.infoDictionary?["CRMLegacyExtensionKeychainAccessGroup"] as? String
    }

    private func keychainQuery(
        service: String = "CRM_Notificator.ntfy",
        account: String,
        group: String?
    ) -> [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        if let group {
            query[kSecAttrAccessGroup as String] = group
        }
        return query
    }

    private func saveTopic(_ topic: String) -> Bool {
        let query = keychainQuery(account: keychainAccount, group: sharedKeychainGroup)
        let data = Data(topic.utf8)
        let status = SecItemCopyMatching(query as CFDictionary, nil)

        if status == errSecSuccess {
            let changes = [kSecValueData as String: data] as CFDictionary
            return SecItemUpdate(query as CFDictionary, changes) == errSecSuccess
        }

        guard status == errSecItemNotFound else {
            return false
        }

        var item = query
        item[kSecValueData as String] = data
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }

    private func loadTopic() -> String? {
        if let sharedKeychainGroup,
           let topic = readString(service: keychainService, account: keychainAccount, group: sharedKeychainGroup) {
            return topic
        }

        guard let legacyKeychainGroup,
              let topic = readString(service: keychainService, account: keychainAccount, group: legacyKeychainGroup) else {
            return sharedKeychainGroup == nil
                ? readString(service: keychainService, account: keychainAccount, group: nil)
                : nil
        }

        _ = saveTopic(topic)
        return topic
    }

    private func readString(service: String, account: String, group: String?) -> String? {
        var query = keychainQuery(service: service, account: account, group: group)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: CFTypeRef?
        guard
            SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
            let data = result as? Data
        else {
            return nil
        }

        return String(data: data, encoding: .utf8)
    }

    private func loadBoolean(_ account: String, defaultValue: Bool = true) -> Bool {
        guard let defaults = UserDefaults(suiteName: settingsSuiteName),
              defaults.object(forKey: account) != nil else { return defaultValue }
        return defaults.bool(forKey: account)
    }

    private func sendNotification(
        to context: NSExtensionContext,
        sender: String?,
        text: String?,
        time: String? = nil,
        isTest: Bool
    ) {
        guard let topic = loadTopic() else {
            reply(to: context, with: [
                "ok": false,
                "error": "Сначала сохраните тему"
            ])
            return
        }

        guard let url = URL(string: "\(ntfyServer)/\(topic)") else {
            reply(to: context, with: ["ok": false, "error": "Invalid URL"])
            return
        }

        let cleanSender = sender?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let cleanText = text?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        if !isTest,
           shouldSuppressDuplicate(sender: cleanSender, text: cleanText, time: time) {
            reply(to: context, with: ["ok": true, "duplicate": true, "error": ""])
            return
        }

        if loadBoolean("notifyOnMac") {
            showMacNotification(
                sender: cleanSender,
                text: cleanText,
                soundEnabled: loadBoolean("notifySoundOnMac")
            )
        }

        if !isTest && !loadBoolean("notifyOnIphone") {
            reply(to: context, with: ["ok": true, "error": ""])
            return
        }

        var messageParts: [String] = []

        if !cleanSender.isEmpty {
            messageParts.append("От: \(cleanSender)")
        }

        if !cleanText.isEmpty {
            messageParts.append(cleanText)
        }

        let body = messageParts.isEmpty
            ? "В Easy-MO появилось новое сообщение"
            : messageParts.joined(separator: "\n")

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = body.data(using: .utf8)
        request.timeoutInterval = 15
        request.setValue("text/plain; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.setValue("Easy-MO", forHTTPHeaderField: "Title")
        request.setValue("3", forHTTPHeaderField: "Priority")

        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        configuration.httpShouldSetCookies = false

        let session = URLSession(
            configuration: configuration,
            delegate: NoRedirectDelegate(),
            delegateQueue: nil
        )

        session.dataTask(with: request) { [weak self] _, response, error in
            let statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0
            let succeeded = error == nil && (200..<300).contains(statusCode)

            self?.reply(
                to: context,
                with: [
                    "ok": succeeded,
                    "error": succeeded ? "" : "Не удалось отправить уведомление"
                ]
            )

            session.finishTasksAndInvalidate()
        }.resume()
    }

    /// Dedupe across Safari tabs and separate content-script instances.
    /// Keychain add is atomic across extension processes; the same CRM event
    /// is ignored for five seconds, keyed by sender, CRM time, and preview.
    private func shouldSuppressDuplicate(sender: String, text: String, time: String?) -> Bool {
        guard !sender.isEmpty, !text.isEmpty else { return false }

        let fingerprint = [sender, time ?? "", text].joined(separator: "\u{1f}")
        let digest = SHA256.hash(data: Data(fingerprint.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
        let service = "CRM_Notificator.dedupe"
        let query = keychainQuery(service: service, account: digest, group: sharedKeychainGroup)

        var existing: CFTypeRef?
        let lookup = SecItemCopyMatching(query.merging([
            kSecReturnAttributes as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]) { _, new in new } as CFDictionary, &existing)

        if lookup == errSecSuccess,
           let attributes = existing as? [String: Any],
           let created = attributes[kSecAttrCreationDate as String] as? Date,
           Date().timeIntervalSince(created) <= 5 {
            return true
        }

        if lookup == errSecSuccess {
            SecItemDelete(query as CFDictionary)
        } else if lookup != errSecItemNotFound {
            // If Keychain is temporarily unavailable, continue delivery.
            return false
        }

        var item = query
        item[kSecValueData as String] = Data("1".utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let addStatus = SecItemAdd(item as CFDictionary, nil)
        if addStatus == errSecSuccess {
            pruneOldDuplicateMarkers()
        }
        if addStatus == errSecDuplicateItem {
            return true
        }
        return false
    }

    private func pruneOldDuplicateMarkers() {
        let service = "CRM_Notificator.dedupe"
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecReturnAttributes as String: true,
            kSecMatchLimit as String: kSecMatchLimitAll
        ]
        if let sharedKeychainGroup {
            query[kSecAttrAccessGroup as String] = sharedKeychainGroup
        }

        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let items = result as? [[String: Any]] else { return }

        let cutoff = Date().addingTimeInterval(-60)
        for item in items {
            guard let created = item[kSecAttrCreationDate as String] as? Date,
                  created < cutoff,
                  let account = item[kSecAttrAccount as String] as? String else { continue }
            let expiredQuery = keychainQuery(
                service: service,
                account: account,
                group: sharedKeychainGroup
            )
            SecItemDelete(expiredQuery as CFDictionary)
        }
    }

    private func showMacNotification(sender: String, text: String, soundEnabled: Bool) {
        let center = UNUserNotificationCenter.current()

        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }

            let content = UNMutableNotificationContent()
            content.title = sender.isEmpty ? "Easy-MO" : "Easy-MO — \(sender)"
            content.body = text.isEmpty ? "Появилось новое сообщение" : text
            content.sound = soundEnabled ? .default : nil
            content.userInfo = ["crmNotificatorOpenCRM": true]

            let trigger = UNTimeIntervalNotificationTrigger(
                timeInterval: 1,
                repeats: false
            )

            let request = UNNotificationRequest(
                identifier: UUID().uuidString,
                content: content,
                trigger: trigger
            )

            center.add(request)
        }
    }
    
    private func reply(to context: NSExtensionContext, with result: [String: Any]) {
        let response = NSExtensionItem()
        response.userInfo = [SFExtensionMessageKey: result]
        context.completeRequest(returningItems: [response], completionHandler: nil)
    }
}

private final class NoRedirectDelegate: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}
