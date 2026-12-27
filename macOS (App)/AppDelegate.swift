//
//  AppDelegate.swift
//  macOS (App)
//

import Cocoa
import Combine
import SafariServices
import Security
import SwiftUI
import Sparkle
import UserNotifications

@main
class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {

    private var updaterController: SPUStandardUpdaterController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        UNUserNotificationCenter.current().delegate = self

        guard let window = NSApp.windows.first else { return }

        window.title = "CRM Notificator"
        window.styleMask.insert(.resizable)
        window.styleMask.insert(.miniaturizable)
        window.minSize = NSSize(width: 760, height: 500)

        if let info = Bundle.main.infoDictionary,
           let feed = info["SUFeedURL"] as? String,
           URL(string: feed)?.scheme == "https",
           let publicKey = info["SUPublicEDKey"] as? String,
           !publicKey.isEmpty {
            updaterController = SPUStandardUpdaterController(
                startingUpdater: true,
                updaterDelegate: nil,
                userDriverDelegate: nil
            )
        }

        window.contentViewController = NSHostingController(
            rootView: MacSettingsView(
                updaterConfigured: updaterController != nil,
                version: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0",
                automaticChecks: updaterController?.updater.automaticallyChecksForUpdates ?? false,
                onCheckUpdates: { [weak self] in self?.checkForUpdates() ?? false },
                onAutomaticChecksChanged: { [weak self] enabled in
                    self?.setAutomaticChecks(enabled)
                },
                onOpenSafariSettings: { [weak self] completion in
                    guard let self else {
                        completion("Приложение уже закрывается.")
                        return
                    }
                    self.openSafariSettings(completion: completion)
                }
            )
        )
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

    func updaterState() -> [String: Any] {
        [
            "version": Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0",
            "configured": updaterController != nil,
            "automaticChecks": updaterController?.updater.automaticallyChecksForUpdates ?? false
        ]
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let shouldOpenCRM = response.notification.request.content.userInfo[
            "crmNotificatorOpenCRM"
        ] as? Bool == true

        guard shouldOpenCRM else {
            completionHandler()
            return
        }

        SFSafariApplication.dispatchMessage(
            withName: "crmNotificator.openExistingCRMTab",
            toExtensionWithIdentifier: extensionBundleIdentifier,
            userInfo: nil
        ) { _ in
            completionHandler()
        }
    }

    private func openSafariSettings(completion: @escaping (String?) -> Void) {
        SFSafariApplication.showPreferencesForExtension(
            withIdentifier: "dancha-s-apps.CRM-Notificator.Extension"
        ) { error in
            DispatchQueue.main.async {
                completion(error?.localizedDescription)
            }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

private enum SettingsPage: String, CaseIterable, Identifiable, Hashable {
    case connection
    case notifications
    case updates
    case help

    var id: String { rawValue }

    var title: String {
        switch self {
        case .connection: return "Подключение"
        case .notifications: return "Уведомления"
        case .updates: return "Обновление"
        case .help: return "Помощь"
        }
    }

    var symbol: String {
        switch self {
        case .connection: return "link"
        case .notifications: return "bell.badge"
        case .updates: return "arrow.clockwise"
        case .help: return "questionmark.circle"
        }
    }
}

private struct MacSettingsView: View {
    let updaterConfigured: Bool
    let version: String
    let automaticChecks: Bool
    let onCheckUpdates: () -> Bool
    let onAutomaticChecksChanged: (Bool) -> Void
    let onOpenSafariSettings: (@escaping (String?) -> Void) -> Void

    @State private var selectedPage: SettingsPage? = .connection
    @State private var extensionEnabled: Bool?
    @State private var extensionCheckFailed = false
    @State private var extensionErrorMessage = ""
    @State private var safariSettingsStatus = ""
    @State private var topicInput = ""
    @State private var topicConfigured = false
    @State private var topicStatus = ""
    @State private var testStatus = ""
    @State private var testSending = false
    @State private var settingsStatus = ""
    @State private var expandedFAQ: String?
    @State private var tutorialExpanded = false
    @State private var phonePushEnabled = true
    @State private var macAlertsEnabled = true
    @State private var macSoundEnabled = true
    @State private var updateStatus = "Канал обновлений пока не настроен."
    @State private var checksEnabled: Bool

    init(
        updaterConfigured: Bool,
        version: String,
        automaticChecks: Bool,
        onCheckUpdates: @escaping () -> Bool,
        onAutomaticChecksChanged: @escaping (Bool) -> Void,
        onOpenSafariSettings: @escaping (@escaping (String?) -> Void) -> Void
    ) {
        self.updaterConfigured = updaterConfigured
        self.version = version
        self.automaticChecks = automaticChecks
        self.onCheckUpdates = onCheckUpdates
        self.onAutomaticChecksChanged = onAutomaticChecksChanged
        self.onOpenSafariSettings = onOpenSafariSettings
        _checksEnabled = State(initialValue: automaticChecks)
    }

    var body: some View {
        Group {
            if #available(macOS 13.0, *) {
                modernLayout
            } else {
                legacyLayout
            }
        }
        .task {
            refreshExtensionState()
            refreshNotificationSettings()
        }
        .onReceive(Timer.publish(every: 5, on: .main, in: .common).autoconnect()) { _ in
            guard selectedPage == .connection else { return }
            refreshExtensionState()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refreshExtensionState()
        }
    }

    @available(macOS 13.0, *)
    private var modernLayout: some View {
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 195, ideal: 230, max: 280)
        } detail: {
            detailView
                .frame(minWidth: 500, maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(nsColor: .windowBackgroundColor))
        }
        .navigationSplitViewStyle(.balanced)
        .tint(.accentColor)
    }

    private var legacyLayout: some View {
        NavigationView {
            legacySidebar
            detailView
                .frame(minWidth: 500, maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(nsColor: .windowBackgroundColor))
        }
        .navigationViewStyle(DoubleColumnNavigationViewStyle())
    }

    @available(macOS 13.0, *)
    private var sidebar: some View {
        List(selection: $selectedPage) {
            Section("Настройка") {
                navigationRow(.connection)
                navigationRow(.notifications)
            }

            Section("Приложение") {
                navigationRow(.updates)
            }

            Section("Поддержка") {
                navigationRow(.help)
            }
        }
        .listStyle(.sidebar)
        .scrollDisabled(true)
        .accessibilityLabel("Разделы CRM Notificator")
    }

    @available(macOS 13.0, *)
    private func navigationRow(_ page: SettingsPage) -> some View {
        NavigationLink(value: page) {
            Label(page.title, systemImage: page.symbol)
        }
    }

    private var legacySidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            legacySection("Настройка", pages: [.connection, .notifications])
            legacySection("Приложение", pages: [.updates])
            legacySection("Поддержка", pages: [.help])
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.top, 16)
        .frame(minWidth: 195, idealWidth: 230, maxWidth: 280, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(nsColor: .controlBackgroundColor))
    }

    private func legacySection(_ title: String, pages: [SettingsPage]) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title.uppercased())
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 9)
                .padding(.top, 12)
                .padding(.bottom, 4)

            ForEach(pages) { page in
                Button {
                    selectedPage = page
                } label: {
                    Label(page.title, systemImage: page.symbol)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 9)
                        .frame(height: 30)
                        .background {
                            if selectedPage == page {
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(Color.primary.opacity(0.09))
                            }
                        }
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder
    private var detailView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                switch selectedPage ?? .connection {
                case .connection: connectionPage
                case .notifications: notificationsPage
                case .updates: updatesPage
                case .help: helpPage
                }
            }
            .frame(maxWidth: 650, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.horizontal, 42)
            .padding(.top, 38)
            .padding(.bottom, 44)
        }
    }

    private var connectionPage: some View {
        VStack(alignment: .leading, spacing: 20) {
            pageHeading("Подключение", subtitle: "Настрой уведомления о новых сообщениях Easy-MO.")

            GroupBox {
                VStack(alignment: .leading, spacing: 15) {
                    Label {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Расширение Safari").font(.headline)
                            Text("Следит за вкладкой «Без ответа» в CRM.")
                                .foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: "safari.fill")
                            .font(.title2)
                            .foregroundStyle(.blue)
                            .frame(width: 36, height: 36)
                    }

                    HStack(spacing: 8) {
                        Circle()
                            .fill(extensionEnabled == true ? Color.green : extensionEnabled == false ? Color.orange : Color.gray)
                            .frame(width: 8, height: 8)
                        Text(extensionStatus)
                            .font(.callout.weight(.medium))
                    }

                    Text(extensionStatusExplanation)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 10) {
                        Button("Открыть настройки расширений Safari…") {
                            safariSettingsStatus = "Открываю настройки Safari…"
                            onOpenSafariSettings { error in
                                safariSettingsStatus = error.map { "Не удалось открыть настройки Safari: \($0)" }
                                    ?? "Настройки Safari открыты."
                            }
                        }
                            .buttonStyle(.borderedProminent)
                        Button {
                            refreshExtensionState()
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                        .buttonStyle(.bordered)
                        .help("Обновить состояние расширения")
                    }
                    if !safariSettingsStatus.isEmpty {
                        Text(safariSettingsStatus)
                            .font(.footnote)
                            .foregroundStyle(safariSettingsStatus.hasPrefix("Не удалось") ? Color.red : Color.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(4)
            }

            Text("Этот статус показывает, включено ли расширение. Настройка ntfy и проверка доставки находятся в разделе «Уведомления».")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var notificationsPage: some View {
        VStack(alignment: .leading, spacing: 20) {
            pageHeading("Уведомления", subtitle: "Подключи ntfy и проверь доставку на iPhone.")

            GroupBox("Уведомления на iPhone") {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Укажи личную тему, на которую подписано notif. Тема хранится в Связке ключей macOS и скрывается после сохранения.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    SecureField("Тема ntfy", text: $topicInput)
                        .textFieldStyle(.roundedBorder)
                        .onChange(of: topicInput) { _ in topicStatus = "" }

                    HStack(spacing: 12) {
                        Button("Сохранить тему") {
                            saveTopic()
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(topicInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                        Text(topicConfigured ? "Тема сохранена" : "Сначала добавь тему")
                            .font(.callout)
                            .foregroundStyle(topicConfigured ? Color.green : Color.gray)
                    }

                    if !topicStatus.isEmpty {
                        Text(topicStatus)
                            .font(.callout)
                            .foregroundStyle(topicStatus.hasPrefix("Ошибка") ? Color.red : Color.secondary)
                    }

                    Divider()

                    Text("Отправь тестовый пуш, чтобы проверить доставку на iPhone.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    Button(testSending ? "Отправляю…" : "Тестовое уведомление") {
                        sendTestNotification()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(testSending || !topicConfigured)

                    if !testStatus.isEmpty {
                        Text(testStatus)
                            .font(.callout)
                            .foregroundStyle(testStatus.hasPrefix("Ошибка") ? Color.red : Color.gray)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(4)
            }

            GroupBox("Настройки уведомлений") {
                VStack(alignment: .leading, spacing: 14) {
                    Toggle("Отправлять уведомления на iPhone", isOn: $phonePushEnabled)
                        .onChange(of: phonePushEnabled) { value in
                            savePreference("notifyOnIphone", value: value)
                        }

                    Divider()

                    Toggle("Показывать уведомления на этом Mac", isOn: $macAlertsEnabled)
                        .onChange(of: macAlertsEnabled) { value in
                            savePreference("notifyOnMac", value: value)
                        }

                    Toggle("Воспроизводить звук", isOn: $macSoundEnabled)
                        .disabled(!macAlertsEnabled)
                        .onChange(of: macSoundEnabled) { value in
                            savePreference("notifySoundOnMac", value: value)
                        }

                    if !settingsStatus.isEmpty {
                        Text(settingsStatus)
                            .font(.callout)
                            .foregroundStyle(.red)
                    }

                    Text("Тестовое уведомление отправляется напрямую и не зависит от переключателя iPhone. Сообщения из CRM учитывают этот переключатель.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    Text("Если переключатель включён, но баннеры не появляются, проверь системное разрешение macOS.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)

                    Button("Открыть настройки уведомлений macOS…") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    .buttonStyle(.bordered)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(4)
            }

            GroupBox {
                DisclosureGroup(isExpanded: $tutorialExpanded) {
                VStack(alignment: .leading, spacing: 14) {
                    Link(destination: URL(string: "https://apps.apple.com/us/app/notif-ntfy-client/id6787782178")!) {
                        Label("Скачать notif — NTFY Client из App Store", systemImage: "arrow.down.app")
                    }
                    .padding(.bottom, 2)
                    Divider()
                    instructionRow("1", title: "Создай личную тему", detail: "В notif открой Topics → +. В строке Topic name нажми Random. Сохрани имя темы или скопируй его в буфер — оно понадобится на Mac.")
                    Divider()
                    instructionRow("2", title: "Добавь сервер проекта", detail: "В поле Server нажми Add server и укажи адрес https://ntf-ai.app. Сохрани сервер. Для этого приложения нужен именно ntf-ai.app; ntfy.sh — другой сервер.")
                    Divider()
                    instructionRow("3", title: "Подпишись на тему", detail: "В форме новой темы выбери сервер ntf-ai.app и нажми Subscribe. Проверь, что тема появилась в списке Topics.")
                    Divider()
                    instructionRow("4", title: "Подключи ту же тему на Mac", detail: "Вернись сюда, вставь сохранённое имя темы в поле «Тема ntfy» и нажми «Сохранить тему». Вставляй только имя, без адреса сервера, слэшей, заголовков и токена.")
                    Divider()
                    instructionRow("5", title: "Проверь доставку", detail: "Нажми «Отправить тестовое уведомление». Пуш должен прийти на iPhone. После этого новые сообщения Easy-MO будут приходить в эту тему.")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 12)
                } label: {
                    Label("Настройка по шагам", systemImage: "list.number")
                        .font(.headline)
                }
                .padding(4)
            }

            Text("Автоматические уведомления работают, когда Safari открыт на Easy-MO и расширение включено.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func refreshNotificationSettings() {
        topicConfigured = KeychainNotificationStore.loadTopic() != nil
        phonePushEnabled = KeychainNotificationStore.loadBoolean("notifyOnIphone", defaultValue: true)
        macAlertsEnabled = KeychainNotificationStore.loadBoolean("notifyOnMac", defaultValue: true)
        macSoundEnabled = KeychainNotificationStore.loadBoolean("notifySoundOnMac", defaultValue: true)
    }

    private func saveTopic() {
        let topic = topicInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard topic.range(of: "^[A-Za-z0-9_-]{8,200}$", options: .regularExpression) != nil else {
            topicStatus = "Ошибка: используй 8–200 латинских букв, цифр, _ или -."
            return
        }

        guard KeychainNotificationStore.save(topic: topic) else {
            topicStatus = "Ошибка: не удалось сохранить тему в Связку ключей macOS."
            return
        }

        topicInput = ""
        topicConfigured = true
        topicStatus = "Тема сохранена в Связку ключей macOS."
        testStatus = ""
    }

    private func sendTestNotification() {
        guard let topic = KeychainNotificationStore.loadTopic() else {
            topicConfigured = false
            testStatus = "Ошибка: сначала сохрани тему ntfy."
            return
        }

        guard let url = URL(string: "https://ntf-ai.app/\(topic)") else {
            testStatus = "Ошибка: тема ntfy некорректна."
            return
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = "Тестовое уведомление из CRM Notificator".data(using: .utf8)
        request.timeoutInterval = 15
        request.setValue("text/plain; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.setValue("CRM Notificator", forHTTPHeaderField: "Title")
        request.setValue("3", forHTTPHeaderField: "Priority")

        testSending = true
        testStatus = "Отправляю тестовое уведомление…"
        URLSession.shared.dataTask(with: request) { _, response, error in
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            let succeeded = error == nil && (200..<300).contains(code)
            DispatchQueue.main.async {
                testSending = false
                testStatus = succeeded
                    ? "Тестовое уведомление отправлено. Проверь notif на iPhone."
                    : "Ошибка: не получилось отправить пуш. Проверь адрес сервера и тему ntfy."
            }
        }.resume()
    }

    private func savePreference(_ account: String, value: Bool) {
        guard KeychainNotificationStore.saveBoolean(account, value: value) else {
            settingsStatus = "Не удалось сохранить настройку в общий контейнер приложения."
            return
        }
        settingsStatus = ""
    }

    private func instructionRow(_ number: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 11) {
            Text(number)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(width: 21, height: 21)
                .background(Color.gray.opacity(0.13), in: Circle())
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.callout.weight(.medium))
                Text(detail)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var updatesPage: some View {
        VStack(alignment: .leading, spacing: 20) {
            pageHeading("Обновление", subtitle: "Версия приложения и новые выпуски.")

            GroupBox {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(alignment: .center) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("CRM Notificator").font(.headline)
                            Text("Установленная версия").foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(version)
                            .font(.system(.body, design: .rounded).monospacedDigit())
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Color.secondary.opacity(0.12))
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                    }

                    Divider()

                    Text(updaterConfigured ? updateStatus : "Канал обновлений пока не настроен.")
                        .font(.callout)
                        .foregroundStyle(.secondary)

                    Button("Проверить обновления") {
                        updateStatus = onCheckUpdates()
                            ? "Проверяю обновления… Если установлена последняя версия, отдельное окно может не появиться."
                            : "Проверка обновлений не запущена: настройки Sparkle отсутствуют в этой сборке."
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!updaterConfigured)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(4)
            }

            GroupBox {
                Toggle("Проверять обновления при запуске", isOn: $checksEnabled)
                    .disabled(!updaterConfigured)
                    .onChange(of: checksEnabled) { value in onAutomaticChecksChanged(value) }
            }

            Text("Автоматическая загрузка и установка будут настраиваться отдельно.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private var helpPage: some View {
        VStack(alignment: .leading, spacing: 20) {
            pageHeading("Помощь", subtitle: "Ответы на частые вопросы по настройке.")

            GroupBox {
                VStack(alignment: .leading, spacing: 0) {
                    faq("Как включить расширение?", answer: "Включи CRM Notificator в настройках расширений Safari. На Mac можно перейти туда кнопкой на вкладке «Подключение».")
                    Divider()
                    faq("Как настроить уведомления на iPhone?", answer: "Открой раздел «Уведомления». Там введи тему из notif, сохрани её и нажми «Отправить тестовое уведомление».")
                    Divider()
                    faq("Когда приходит уведомление?", answer: "Когда в Easy-MO появляется новое сообщение во вкладке «Без ответа». Safari должен быть открыт и авторизован в CRM.")
                    Divider()
                    faq("Что проверить, если уведомление не пришло?", answer: "Проверь, что расширение включено, Safari открыт на Easy-MO, а тема из notif сохранена в разделе «Уведомления». Затем нажми там «Отправить тестовое уведомление».")
                }
                .padding(.horizontal, 4)
            }

            GroupBox("Обратная связь") {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Если возникла проблема, отправь обращение через Telegram-бот поддержки. Он создаст тикет и передаст его разработчику.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Label("Telegram-бот поддержки подключается", systemImage: "paperplane")
                        .font(.callout.weight(.medium))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 4)
            }
        }
    }

    private var extensionStatus: String {
        switch extensionEnabled {
        case .some(true): "Расширение включено"
        case .some(false): "Расширение выключено"
        case .none: extensionCheckFailed ? "Не удалось проверить состояние" : "Проверяем состояние…"
        }
    }

    private var extensionStatusExplanation: String {
        switch extensionEnabled {
        case .some(true): "Safari разрешено запускать расширение. Настрой ntfy и тестовый пуш в разделе «Уведомления»."
        case .some(false): "Включи расширение в Safari. После изменения состояние здесь обновится автоматически."
        case .none: extensionCheckFailed
            ? "Ошибка Safari: \(extensionErrorMessage). Проверь, что приложение и расширение установлены из одной сборки."
            : "Проверяем, разрешено ли Safari запускать расширение."
        }
    }

    private func pageHeading(_ title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.largeTitle.weight(.bold))
                .tracking(-0.5)
            Text(subtitle)
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .padding(.bottom, 2)
    }

    private func faq(_ question: String, answer: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.18)) {
                    expandedFAQ = expandedFAQ == question ? nil : question
                }
            } label: {
                HStack(spacing: 12) {
                    Text(question)
                        .font(.body.weight(.medium))
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 8)
                    Image(systemName: expandedFAQ == question ? "chevron.up" : "chevron.down")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
                .padding(.vertical, 12)
            }
            .buttonStyle(.plain)

            if expandedFAQ == question {
                Text(answer)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 1)
                    .padding(.bottom, 12)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    private func refreshExtensionState() {
        SFSafariExtensionManager.getStateOfSafariExtension(
            withIdentifier: "dancha-s-apps.CRM-Notificator.Extension"
        ) { state, error in
            DispatchQueue.main.async {
                guard error == nil, let state else {
                    extensionCheckFailed = true
                    extensionEnabled = nil
                    extensionErrorMessage = error?.localizedDescription ?? "Safari не вернул состояние расширения."
                    return
                }
                extensionCheckFailed = false
                extensionErrorMessage = ""
                extensionEnabled = state.isEnabled
            }
        }
    }
}

private enum KeychainNotificationStore {
    private static let topicService = "CRM_Notificator.ntfy"
    private static let topicAccount = "topic"
    private static let settingsService = "CRM_Notificator.settings"
    private static let settingsSuiteName = "ZG56ASH4H9.CRM_Notificator.shared"

    private static var sharedGroup: String? {
        Bundle.main.infoDictionary?["CRMSharedKeychainAccessGroup"] as? String
    }

    private static var legacyExtensionGroup: String? {
        Bundle.main.infoDictionary?["CRMLegacyExtensionKeychainAccessGroup"] as? String
    }

    static func loadTopic() -> String? {
        if let sharedGroup, let topic = readString(service: topicService, account: topicAccount, group: sharedGroup) {
            return topic
        }

        guard let legacyExtensionGroup,
              let topic = readString(service: topicService, account: topicAccount, group: legacyExtensionGroup) else {
            return nil
        }

        _ = save(topic: topic)
        return topic
    }

    static func save(topic: String) -> Bool {
        saveString(topic, service: topicService, account: topicAccount, group: sharedGroup)
    }

    static func loadBoolean(_ account: String, defaultValue: Bool) -> Bool {
        guard let defaults = UserDefaults(suiteName: settingsSuiteName) else {
            return defaultValue
        }

        if defaults.object(forKey: account) != nil {
            return defaults.bool(forKey: account)
        }

        // Migrate the previous value once. Only the ntfy topic remains in Keychain.
        let legacyQuery = query(service: settingsService, account: account, group: sharedGroup)
        var result: CFTypeRef?
        let status = SecItemCopyMatching(legacyQuery.merging([
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]) { _, new in new } as CFDictionary, &result)

        if status == errSecSuccess,
           let data = result as? Data,
           let value = String(data: data, encoding: .utf8) {
            let enabled = value == "1"
            defaults.set(enabled, forKey: account)
            SecItemDelete(legacyQuery as CFDictionary)
            return enabled
        }

        if status == errSecItemNotFound {
            defaults.set(defaultValue, forKey: account)
        }
        return defaultValue
    }

    static func saveBoolean(_ account: String, value: Bool) -> Bool {
        guard let defaults = UserDefaults(suiteName: settingsSuiteName) else { return false }
        defaults.set(value, forKey: account)
        return true
    }

    private static func query(service: String, account: String, group: String?) -> [String: Any] {
        var result: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        if let group {
            result[kSecAttrAccessGroup as String] = group
        }
        return result
    }

    private static func readString(service: String, account: String, group: String?) -> String? {
        var item = query(service: service, account: account, group: group)
        item[kSecReturnData as String] = true
        item[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: CFTypeRef?
        guard SecItemCopyMatching(item as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private static func saveString(_ value: String, service: String, account: String, group: String?) -> Bool {
        let itemQuery = query(service: service, account: account, group: group)
        let data = Data(value.utf8)
        let status = SecItemCopyMatching(itemQuery as CFDictionary, nil)

        if status == errSecSuccess {
            let changes = [kSecValueData as String: data] as CFDictionary
            return SecItemUpdate(itemQuery as CFDictionary, changes) == errSecSuccess
        }
        guard status == errSecItemNotFound else { return false }

        var item = itemQuery
        item[kSecValueData as String] = data
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }
}
