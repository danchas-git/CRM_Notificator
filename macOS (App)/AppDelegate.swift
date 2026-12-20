//
//  AppDelegate.swift
//  macOS (App)
//

import Cocoa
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
        ) { error in
            guard error == nil else { return }
            DispatchQueue.main.async {
                NSApp.terminate(self)
            }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

private enum SettingsPage: String, CaseIterable, Identifiable {
    case connection
    case updates
    case help

    var id: String { rawValue }

    var title: String {
        switch self {
        case .connection: return "Подключение"
        case .updates: return "Обновление"
        case .help: return "Помощь"
        }
    }

    var symbol: String {
        switch self {
        case .connection: return "link"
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
    @State private var searchText = ""
    @State private var extensionEnabled: Bool?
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

    private var visiblePages: [SettingsPage] {
        guard !searchText.isEmpty else { return SettingsPage.allCases }
        return SettingsPage.allCases.filter { $0.title.localizedCaseInsensitiveContains(searchText) }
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
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Image(nsImage: NSImage(named: NSImage.applicationIconName) ?? NSImage())
                    .resizable()
                    .frame(width: 32, height: 32)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                Text("CRM Notificator")
                    .font(.headline)
                    .lineLimit(1)
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 20)

            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Поиск", text: $searchText)
                    .textFieldStyle(.plain)
            }
            .font(.callout)
            .padding(.horizontal, 8)
            .frame(height: 29)
            .background(Color.secondary.opacity(0.11))
            .clipShape(RoundedRectangle(cornerRadius: 7))
            .padding(.bottom, 22)

            Text("CRM NOTIFICATOR")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 9)
                .padding(.bottom, 7)

            VStack(spacing: 3) {
                ForEach(visiblePages) { page in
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

            HStack(spacing: 7) {
                Circle().fill(Color.green).frame(width: 7, height: 7)
                Text("Уведомления Easy-MO")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 9)
            .padding(.bottom, 3)
        }
        .padding(.horizontal, 11)
        .padding(.top, 18)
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
            pageHeading("Подключение", subtitle: "Проверка расширения Safari и уведомлений.")

            GroupBox {
                VStack(alignment: .leading, spacing: 18) {
                    Label {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Расширение Safari").font(.headline)
                            Text("Отслеживает новые сообщения в Easy-MO.")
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
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }

                    Button("Открыть настройки Safari…", action: onOpenSafariSettings)
                        .buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(4)
            }

            GroupBox("Уведомления на iPhone") {
                Text("Открой настройки расширения в Safari, укажи личную тему ntfy и отправь пробное уведомление.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 4)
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
                    faq("Как настроить уведомления на iPhone?", answer: "Открой настройки расширения в Safari, укажи личную тему ntfy и сохрани её. Затем отправь пробное уведомление.")
                    Divider()
                    faq("Когда приходит уведомление?", answer: "Когда в Easy-MO появляется новое сообщение во вкладке «Без ответа». Safari должен быть открыт и авторизован в CRM.")
                    Divider()
                    faq("Что проверить, если уведомление не пришло?", answer: "Проверь, что расширение включено, Safari открыт на Easy-MO, а тема ntfy сохранена. Затем отправь пробное уведомление из настроек расширения.")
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
        case .none: "Проверяем состояние расширения Safari…"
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
                guard error == nil, let state else { return }
                extensionEnabled = state.isEnabled
            }
        }
    }
}
