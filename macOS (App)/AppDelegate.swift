//
//  AppDelegate.swift
//  macOS (App)
//

import Cocoa
import Combine
import SafariServices
import SwiftUI
import Sparkle

@main
class AppDelegate: NSObject, NSApplicationDelegate {

    private var updaterController: SPUStandardUpdaterController?

    func applicationDidFinishLaunching(_ notification: Notification) {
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
                onCheckUpdates: { [weak self] in _ = self?.checkForUpdates() },
                onAutomaticChecksChanged: { [weak self] enabled in
                    self?.setAutomaticChecks(enabled)
                },
                onOpenSafariSettings: { [weak self] in self?.openSafariSettings() }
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

    private func openSafariSettings() {
        SFSafariApplication.showPreferencesForExtension(
            withIdentifier: "dancha-s-apps.CRM-Notificator.Extension"
        ) { _ in }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

private enum SettingsPage: String, CaseIterable, Identifiable {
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
    let onCheckUpdates: () -> Void
    let onAutomaticChecksChanged: (Bool) -> Void
    let onOpenSafariSettings: () -> Void

    @State private var selectedPage: SettingsPage? = .connection
    @State private var extensionEnabled: Bool?
    @State private var extensionCheckFailed = false
    @State private var updateStatus = "Канал обновлений пока не настроен."
    @State private var checksEnabled: Bool

    init(
        updaterConfigured: Bool,
        version: String,
        automaticChecks: Bool,
        onCheckUpdates: @escaping () -> Void,
        onAutomaticChecksChanged: @escaping (Bool) -> Void,
        onOpenSafariSettings: @escaping () -> Void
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
        NavigationView {
            sidebar

            detailView
                .frame(minWidth: 500, maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(nsColor: .windowBackgroundColor))
        }
        .navigationViewStyle(DoubleColumnNavigationViewStyle())
        .task { refreshExtensionState() }
        .onReceive(Timer.publish(every: 5, on: .main, in: .common).autoconnect()) { _ in
            guard selectedPage == .connection else { return }
            refreshExtensionState()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refreshExtensionState()
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(spacing: 3) {
                ForEach(SettingsPage.allCases) { page in
                    Button {
                        selectedPage = page
                    } label: {
                        HStack(spacing: 9) {
                            Image(systemName: page.symbol)
                                .frame(width: 17)
                            Text(page.title)
                            Spacer(minLength: 0)
                        }
                        .font(.system(size: 12))
                        .foregroundStyle(selectedPage == page ? Color.accentColor : Color.primary)
                        .padding(.horizontal, 9)
                        .frame(height: 31)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background {
                            if selectedPage == page {
                                RoundedRectangle(cornerRadius: 7)
                                    .fill(Color.accentColor.opacity(0.14))
                            }
                        }
                        .contentShape(RoundedRectangle(cornerRadius: 7))
                    }
                    .buttonStyle(.plain)
                }
            }

            Spacer(minLength: 10)
        }
        .padding(.horizontal, 11)
        .padding(.top, 22)
        .padding(.bottom, 12)
        .frame(minWidth: 205, idealWidth: 238, maxWidth: 270, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(nsColor: .controlBackgroundColor))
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
                        Button("Открыть настройки расширений Safari…", action: onOpenSafariSettings)
                            .buttonStyle(.borderedProminent)
                        Button {
                            refreshExtensionState()
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                        .buttonStyle(.bordered)
                        .help("Обновить состояние расширения")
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

            GroupBox("Подключение ntfy") {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Тема ntfy связывает расширение Safari с приложением notif на iPhone. Введи одну и ту же тему в обоих местах.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    Button("Открыть настройки расширения Safari…", action: onOpenSafariSettings)
                        .buttonStyle(.borderedProminent)

                    Text("После открытия настроек Safari включи расширение. Затем нажми его значок на панели Safari, введи тему ntfy и сохрани её.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(4)
            }

            GroupBox("Тестовое уведомление") {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Открой значок CRM Notificator на панели Safari и нажми «Тестовое уведомление». Пуш должен появиться в приложении notif на iPhone.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    instructionRow("1", title: "В Safari", detail: "Открой меню расширения CRM Notificator.")
                    instructionRow("2", title: "В расширении", detail: "Нажми «Тестовое уведомление».")
                    instructionRow("3", title: "На iPhone", detail: "Проверь, что notif подписан на эту же тему ntfy и показывает пуш.")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(4)
            }

            GroupBox("Уведомления на этом Mac") {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Системные уведомления Easy-MO на Mac показывает Safari. Здесь можно настроить баннеры, звук и отображение уведомлений Safari.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    Button("Настроить уведомления Safari в macOS…") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=com.apple.Safari") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    .buttonStyle(.bordered)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(4)
            }

            Text("Новое сообщение из Easy-MO будет отправлено на эту тему автоматически, пока Safari открыт на CRM и расширение включено.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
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
                        updateStatus = "Проверяю обновления…"
                        onCheckUpdates()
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
                    faq("Как настроить уведомления на iPhone?", answer: "Открой раздел «Уведомления» и следуй шагам подключения ntfy и тестирования.")
                    Divider()
                    faq("Когда приходит уведомление?", answer: "Когда в Easy-MO появляется новое сообщение во вкладке «Без ответа». Safari должен быть открыт и авторизован в CRM.")
                    Divider()
                    faq("Что проверить, если уведомление не пришло?", answer: "Проверь, что расширение включено, Safari открыт на Easy-MO, а в приложении notif указана та же тема ntfy. Затем отправь тестовое уведомление из расширения Safari.")
                }
                .padding(.horizontal, 4)
            }

            GroupBox("Обратная связь") {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Есть вопрос или идея? Напиши разработчику.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Button("Написать отзыв") {
                        if let url = URL(string: "mailto:?subject=CRM%20Notificator%20%E2%80%94%20обратная%20связь") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    .buttonStyle(.bordered)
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
        case .some(true): "Safari разрешено запускать расширение. Чтобы проверить пуш на iPhone, отправь тестовое уведомление из окна расширения."
        case .some(false): "Включи расширение в Safari. После изменения состояние здесь обновится автоматически."
        case .none: extensionCheckFailed
            ? "Открой Safari и попробуй обновить состояние ещё раз."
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
        DisclosureGroup(question) {
            Text(answer)
                .font(.callout)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 7)
                .padding(.bottom, 9)
        }
        .font(.body.weight(.medium))
        .padding(.vertical, 10)
    }

    private func refreshExtensionState() {
        SFSafariExtensionManager.getStateOfSafariExtension(
            withIdentifier: "dancha-s-apps.CRM-Notificator.Extension"
        ) { state, error in
            DispatchQueue.main.async {
                guard error == nil, let state else {
                    extensionCheckFailed = true
                    extensionEnabled = nil
                    return
                }
                extensionCheckFailed = false
                extensionEnabled = state.isEnabled
            }
        }
    }
}
