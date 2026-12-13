import AppKit
import Foundation
import UserNotifications

struct NotchAlert: Identifiable, Equatable, Codable {
    enum Kind: String, Codable {
        case tray
        case clipboard
        case audio
        case system
    }

    let id: String
    let kind: Kind
    let title: String
    let body: String
    let createdAt: Date
    var isRead: Bool
}

@MainActor
final class NotchInboxStore: ObservableObject {
    static let shared = NotchInboxStore()

    @Published private(set) var items: [NotchAlert] = []
    @Published private(set) var authorization: UNAuthorizationStatus = .notDetermined

    /// When true, new alerts also post a system banner (typically while the shelf is closed).
    var shouldBanner: () -> Bool = { true }

    private let limit = 40
    private let folderName = "Alerts"
    private var lastCaptureWarning: String?
    private var askedAuth = false

    private var supportURL: URL {
        let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return root.appendingPathComponent("NotchPanel", isDirectory: true)
            .appendingPathComponent(folderName, isDirectory: true)
    }

    private var indexURL: URL {
        supportURL.appendingPathComponent("inbox.json")
    }

    var unreadCount: Int { items.filter { !$0.isRead }.count }

    func start() {
        ensureFolder()
        load()
        refreshAuthorization()
        UNUserNotificationCenter.current().delegate = NotchNotificationDelegate.shared
    }

    func stop() {}

    func requestAuthorizationIfNeeded() {
        guard !askedAuth else { return }
        askedAuth = true
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { [weak self] _, _ in
            Task { @MainActor in
                self?.refreshAuthorization()
            }
        }
    }

    func refreshAuthorization() {
        UNUserNotificationCenter.current().getNotificationSettings { [weak self] settings in
            Task { @MainActor in
                self?.authorization = settings.authorizationStatus
            }
        }
    }

    func post(kind: NotchAlert.Kind, title: String, body: String, banner: Bool = true) {
        let alert = NotchAlert(
            id: UUID().uuidString,
            kind: kind,
            title: title,
            body: body,
            createdAt: Date(),
            isRead: false
        )
        items.insert(alert, at: 0)
        while items.count > limit {
            items.removeLast()
        }
        save()

        if banner, shouldBanner() {
            deliverSystemBanner(alert)
        }
    }

    func noteCaptureWarning(_ text: String?) {
        guard let text, !text.isEmpty else {
            lastCaptureWarning = nil
            return
        }
        guard text != lastCaptureWarning else { return }
        lastCaptureWarning = text
        post(kind: .audio, title: "Audio permission", body: text, banner: true)
    }

    func noteTrayAdded(count: Int, names: [String]) {
        guard count > 0 else { return }
        let title = count == 1 ? "File added to tray" : "\(count) files added to tray"
        let body = names.prefix(3).joined(separator: ", ")
            + (names.count > 3 ? "…" : "")
        post(kind: .tray, title: title, body: body.isEmpty ? "Ready in the Files tab." : body, banner: true)
    }

    func noteClipboard(_ preview: String, kind: ClipboardItem.Kind) {
        let title: String
        switch kind {
        case .text: title = "Copied text"
        case .url: title = "Copied link"
        case .image: title = "Copied image"
        }
        let body = preview.trimmingCharacters(in: .whitespacesAndNewlines)
        post(
            kind: .clipboard,
            title: title,
            body: body.isEmpty ? "Saved to Clipboard history." : String(body.prefix(120)),
            banner: false
        )
    }

    func markRead(_ id: String) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        guard !items[index].isRead else { return }
        items[index].isRead = true
        save()
    }

    func markAllRead() {
        var changed = false
        for index in items.indices where !items[index].isRead {
            items[index].isRead = true
            changed = true
        }
        if changed { save() }
    }

    func remove(_ id: String) {
        items.removeAll { $0.id == id }
        save()
    }

    func clearAll() {
        items = []
        save()
    }

    private func deliverSystemBanner(_ alert: NotchAlert) {
        requestAuthorizationIfNeeded()
        let content = UNMutableNotificationContent()
        content.title = alert.title
        content.body = alert.body
        content.sound = .default
        let request = UNNotificationRequest(
            identifier: alert.id,
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request, withCompletionHandler: nil)
    }

    private func ensureFolder() {
        try? FileManager.default.createDirectory(at: supportURL, withIntermediateDirectories: true)
    }

    private func load() {
        ensureFolder()
        guard let data = try? Data(contentsOf: indexURL),
              let decoded = try? JSONDecoder().decode([NotchAlert].self, from: data) else {
            items = []
            return
        }
        items = decoded
    }

    private func save() {
        ensureFolder()
        guard let data = try? JSONEncoder().encode(items) else { return }
        try? data.write(to: indexURL, options: .atomic)
    }
}

/// Keep banners visible while NotchPanel is a menu-bar agent.
final class NotchNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotchNotificationDelegate()

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound, .list])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        Task { @MainActor in
            IslandChrome.shared.activeModule = .alerts
            // Expand if the mixer engine is reachable via a soft notification.
            NotificationCenter.default.post(name: .macSoundOpenAlerts, object: nil)
        }
        completionHandler()
    }
}

extension Notification.Name {
    static let macSoundOpenAlerts = Notification.Name("app.notchpanel.openAlerts")
}
