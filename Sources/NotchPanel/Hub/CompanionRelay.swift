import Foundation

/// Outbound poll relay: Mac posts mixer status to notchpanel.com and applies
/// commands from the public companion page. No inbound ports required.
@available(macOS 14.2, *)
@MainActor
final class CompanionRelay: ObservableObject {
    static let shared = CompanionRelay()

    @Published private(set) var isLive = false
    @Published private(set) var publicURL: URL?
    @Published private(set) var lastError: String?
    @Published private(set) var sessionID: String?

    private weak var engine: MixerEngine?
    private var timer: Timer?
    private var starting = false
    private var syncing = false
    private var lastCommandAt = Date.distantPast

    func attach(engine: MixerEngine) {
        self.engine = engine
    }

    func start() {
        guard !starting else { return }
        if isLive, sessionID != nil, timer != nil { return }
        starting = true
        Task {
            defer { starting = false }
            await ensureSession()
            startPolling()
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        let id = sessionID
        isLive = false
        publicURL = nil
        sessionID = nil
        guard let id else { return }
        Task { await deleteSession(id) }
    }

    private func ensureSession() async {
        lastError = nil
        let secret = CloudShare.uploadSecret
        guard !secret.isEmpty else {
            lastError = "Companion is not configured on this build."
            isLive = false
            return
        }

        var request = URLRequest(url: CloudShare.baseURL.appendingPathComponent("api/companion/session"))
        request.httpMethod = "POST"
        request.setValue(secret, forHTTPHeaderField: "x-notchpanel-upload")
        request.timeoutInterval = 20

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            if code >= 200, code < 300,
               let id = json?["id"] as? String,
               let urlString = json?["url"] as? String,
               let url = URL(string: urlString) {
                sessionID = id
                publicURL = url
                isLive = true
                lastError = nil
                await sync()
                return
            }
            lastError = (json?["error"] as? String) ?? "Could not start companion (\(code))."
            isLive = false
        } catch {
            lastError = error.localizedDescription
            isLive = false
        }
    }

    private func startPolling() {
        timer?.invalidate()
        guard sessionID != nil else { return }
        scheduleNextSync()
    }

    /// Fast enough that phone volume gestures feel continuous over the relay, but only
    /// while someone is using it. Idle, one request every couple of seconds keeps the
    /// session alive without waking the Mac and the radio 4-5 times a second.
    private var pollInterval: TimeInterval {
        if Date().timeIntervalSince(lastCommandAt) < 20 { return 0.22 }
        if let engine, engine.isExpanded, IslandChrome.shared.activeModule == .companion { return 0.22 }
        return 2.0
    }

    private func scheduleNextSync() {
        timer?.invalidate()
        guard sessionID != nil else { return }
        let interval = pollInterval
        let next = Timer(timeInterval: interval, repeats: false) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                await self.sync()
                self.scheduleNextSync()
            }
        }
        next.tolerance = interval > 1 ? 0.5 : 0.02
        RunLoop.main.add(next, forMode: .common)
        timer = next
    }

    /// One RTT: push current mixer status and apply any queued phone commands.
    private func sync() async {
        guard !syncing else { return }
        guard let id = sessionID, let engine else { return }
        let secret = CloudShare.uploadSecret
        guard !secret.isEmpty else { return }
        syncing = true
        defer { syncing = false }

        let apps: [[String: Any]] = engine.apps.map { app in
            [
                "id": app.id,
                "name": app.name,
                "volume": app.volume,
                "muted": app.isMuted
            ]
        }
        let payload: [String: Any] = [
            "system": engine.systemVolume,
            "systemMuted": engine.systemMuted,
            "apps": apps
        ]
        guard let body = try? JSONSerialization.data(withJSONObject: payload) else { return }

        var request = URLRequest(
            url: CloudShare.baseURL.appendingPathComponent("api/companion/session/\(id)/sync")
        )
        request.httpMethod = "POST"
        request.setValue(secret, forHTTPHeaderField: "x-notchpanel-upload")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        request.timeoutInterval = 8

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            if code == 404 {
                await ensureSession()
                return
            }
            guard code >= 200, code < 300,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
                lastError = (json?["error"] as? String) ?? "Companion sync failed (\(code))."
                isLive = false
                return
            }
            if !isLive { isLive = true }
            if lastError != nil { lastError = nil }
            if let commands = json["commands"] as? [[String: Any]] {
                if !commands.isEmpty { lastCommandAt = Date() }
                for command in commands {
                    apply(command, engine: engine)
                }
            }
        } catch {
            lastError = error.localizedDescription
            isLive = false
        }
    }

    private func apply(_ command: [String: Any], engine: MixerEngine) {
        let type = command["type"] as? String ?? ""
        if type == "mute" {
            if let id = command["id"] as? String, !id.isEmpty {
                engine.toggleMute(for: id)
            } else if command["system"] != nil {
                engine.toggleSystemMute()
            }
            return
        }
        if type == "volume" {
            if let id = command["id"] as? String, !id.isEmpty,
               let volume = number(command["volume"]) {
                engine.applyVolume(Float(volume), for: id)
            } else if let volume = number(command["system"]) {
                engine.applySystemVolume(Float(volume))
            }
        }
    }

    private func number(_ value: Any?) -> Double? {
        if let n = value as? Double { return n }
        if let n = value as? Int { return Double(n) }
        if let n = value as? NSNumber { return n.doubleValue }
        return nil
    }

    private func deleteSession(_ id: String) async {
        let secret = CloudShare.uploadSecret
        guard !secret.isEmpty else { return }
        var request = URLRequest(
            url: CloudShare.baseURL.appendingPathComponent("api/companion/session/\(id)")
        )
        request.httpMethod = "DELETE"
        request.setValue(secret, forHTTPHeaderField: "x-notchpanel-upload")
        request.timeoutInterval = 15
        _ = try? await URLSession.shared.data(for: request)
    }
}
