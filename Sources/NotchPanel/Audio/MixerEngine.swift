import AppKit
import AudioToolbox
import CoreAudio
import Foundation

struct AudioApp: Identifiable, Equatable {
    let id: String
    var name: String
    var iconPath: String?
    var processObjectIDs: [AudioObjectID]
    var isPlaying: Bool
    var volume: Float
    var isMuted: Bool
}

@available(macOS 14.2, *)
@MainActor
final class MixerEngine: ObservableObject {
    @Published var apps: [AudioApp] = []
    @Published var meters: [String: Float] = [:]
    @Published var outputName = "Output"
    @Published var systemVolume: Float = 1
    @Published var systemMuted = false
    @Published var isExpanded = false {
        didSet {
            guard isExpanded != oldValue else { return }
            updateMeterTimer()
        }
    }
    @Published var anchoredToNotch = true
    @Published var captureWarning: String?
    @Published var notice: String?
    @Published var launchesAtLogin = false

    var symbolName: String {
        if systemMuted || systemVolume <= 0.001 { return "speaker.slash.fill" }
        if apps.contains(where: { $0.isMuted || $0.volume < 0.98 }) { return "speaker.wave.1.fill" }
        return "speaker.wave.2.fill"
    }

    private let store = LevelStore()
    private let audioQueue = DispatchQueue(label: "app.notchpanel.audio-control")
    /// Process discovery hits CoreAudio; keep it off the main thread so TCC / permission
    /// flips cannot beachball the shelf.
    private let discoveryQueue = DispatchQueue(label: "app.notchpanel.audio-discovery", qos: .userInitiated)
    private var sessions: [String: TapSession] = [:]
    private var pending: Set<String> = []
    private var generations: [String: Int] = [:]
    private var lastAudible: [String: Date] = [:]
    /// After a tap create fails (often permission), wait before retrying that app.
    private var tapFailUntil: [String: Date] = [:]
    /// Brief global pause so permission flips do not stampede CreateProcessTap.
    private var tapCooldownUntil: Date?
    private var discoveryBusy = false
    private var dragging: Set<String> = []
    private var draggingSystem = false
    private var acceptLoginToggle = false
    private var refreshTimer: Timer?
    private var meterTimer: Timer?
    private var deviceListener = false
    private var volumeListenerDevice: AudioDeviceID = 0
    private var storedDeviceBlock: AudioObjectPropertyListenerBlock?
    private var storedVolumeBlock: AudioObjectPropertyListenerBlock?
    private var becomeActiveObserver: NSObjectProtocol?

    func start() {
        launchesAtLogin = LaunchAtLogin.isEnabled
        DispatchQueue.main.async { [weak self] in
            self?.acceptLoginToggle = true
        }
        installListeners()
        readSystemOutput()
        refreshApps()
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshApps() }
        }
        // Let the system coalesce this wakeup with others.
        refreshTimer?.tolerance = 0.5
        updateMeterTimer()

        becomeActiveObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.handleAppBecameActive() }
        }
    }

    /// Returning from System Settings after toggling audio permission: clear backoff,
    /// wait a beat for TCC to settle, then rediscover — never block the UI thread.
    private func handleAppBecameActive() {
        tapFailUntil.removeAll()
        tapCooldownUntil = Date().addingTimeInterval(0.75)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            self?.refreshApps(force: true)
        }
    }

    /// Level meters only draw in the open shelf, so the 12 Hz timer runs only then.
    private func updateMeterTimer() {
        if isExpanded {
            guard meterTimer == nil else { return }
            let timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 12.0, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.pullMeters() }
            }
            timer.tolerance = 0.02
            meterTimer = timer
        } else {
            meterTimer?.invalidate()
            meterTimer = nil
            if !meters.isEmpty { meters = [:] }
        }
    }

    func stop() {
        refreshTimer?.invalidate()
        meterTimer?.invalidate()
        meterTimer = nil
        if let becomeActiveObserver {
            NotificationCenter.default.removeObserver(becomeActiveObserver)
            self.becomeActiveObserver = nil
        }
        removeListeners()
        let taps = sessions.values.map(\.tap)
        sessions.removeAll()
        pending.removeAll()
        // Never sync from the main actor — CreateProcessTap / Destroy can block for
        // seconds during privacy prompts and would beachball the cursor.
        audioQueue.async {
            for tap in taps {
                tap.stop()
            }
        }
    }

    func toggleExpanded() {
        isExpanded.toggle()
    }

    func setSystemSliderEditing(_ editing: Bool) {
        draggingSystem = editing
    }

    func setSystemVolume(_ value: Float) {
        // SwiftUI sliders report a value when they appear. A real drag is the
        // only time the left button is held.
        guard draggingSystem, mouseIsDown else { return }
        systemVolume = min(max(value, 0), 1)
        if systemVolume > 0.001 { systemMuted = false }
        guard let device = OutputDevice.current() else { return }
        if systemVolume > 0.001, device.isMuted() { device.setMuted(false) }
        device.setVolume(systemVolume)
    }

    func toggleSystemMute() {
        guard let device = OutputDevice.current() else { return }
        systemMuted.toggle()
        device.setMuted(systemMuted)
    }

    func setSliderEditing(_ editing: Bool, for id: String) {
        if editing {
            dragging.insert(id)
        } else {
            dragging.remove(id)
        }
    }

    func setVolume(_ value: Float, for id: String) {
        // SwiftUI can write the slider once as it appears, sometimes with
        // editing already flagged. Only a real drag should take over audio.
        guard dragging.contains(id), mouseIsDown else { return }
        applyVolume(value, for: id)
    }

    /// Companion / plugins can set levels without a mouse drag.
    func applyVolume(_ value: Float, for id: String) {
        guard let index = apps.firstIndex(where: { $0.id == id }) else { return }
        let clamped = min(max(value, 0), 1)
        apps[index].volume = clamped
        if clamped > 0.001 { apps[index].isMuted = false }
        store.set(volume: apps[index].volume, muted: apps[index].isMuted, for: id)
        reconcile()
    }

    func applySystemVolume(_ value: Float) {
        systemVolume = min(max(value, 0), 1)
        if systemVolume > 0.001 { systemMuted = false }
        guard let device = OutputDevice.current() else { return }
        if systemVolume > 0.001, device.isMuted() { device.setMuted(false) }
        device.setVolume(systemVolume)
    }

    func muteAllApps() {
        for app in apps {
            guard let index = apps.firstIndex(where: { $0.id == app.id }) else { continue }
            apps[index].isMuted = true
            store.set(volume: apps[index].volume, muted: true, for: app.id)
        }
        reconcile()
    }

    func toggleMute(for id: String) {
        guard let index = apps.firstIndex(where: { $0.id == id }) else { return }
        apps[index].isMuted.toggle()
        store.set(volume: apps[index].volume, muted: apps[index].isMuted, for: id)
        reconcile()
    }

    func reset(id: String) {
        guard let index = apps.firstIndex(where: { $0.id == id }) else { return }
        apps[index].volume = 1
        apps[index].isMuted = false
        store.set(volume: 1, muted: false, for: id)
        reconcile()
    }

    func openPrivacySettings() {
        // Prefer System Audio Recording Only — that is what process taps need on modern macOS.
        let urls = [
            "x-apple.systempreferences:com.apple.preference.security?Privacy_SystemAudioRecording",
            "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_SystemAudioRecording",
            "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_AudioCapture",
            "x-apple.systempreferences:com.apple.preference.security?Privacy_AudioCapture",
            "x-apple.systempreferences:com.apple.preference.security",
        ]
        for text in urls {
            if let url = URL(string: text), NSWorkspace.shared.open(url) { return }
        }
    }

    private var mouseIsDown: Bool {
        NSEvent.pressedMouseButtons & 1 == 1
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        guard acceptLoginToggle, enabled != launchesAtLogin else { return }
        do {
            try LaunchAtLogin.setEnabled(enabled)
            launchesAtLogin = LaunchAtLogin.isEnabled
            if LaunchAtLogin.needsApproval {
                notice = "macOS still needs you to approve NotchPanel in System Settings → General → Login Items."
                NotchInboxStore.shared.post(
                    kind: .system,
                    title: "Login Items",
                    body: notice ?? "",
                    banner: true
                )
            } else {
                notice = nil
            }
        } catch {
            launchesAtLogin = LaunchAtLogin.isEnabled
            notice = "Launch at login needs NotchPanel in the Applications folder. \(error.localizedDescription)"
            NotchInboxStore.shared.post(
                kind: .system,
                title: "Login Items",
                body: notice ?? "",
                banner: true
            )
        }
    }

    private func refreshApps(force: Bool = false) {
        if discoveryBusy, !force { return }
        discoveryBusy = true
        discoveryQueue.async { [weak self] in
            let discovered = ProcessCatalog.snapshot()
            DispatchQueue.main.async {
                guard let self else { return }
                self.discoveryBusy = false
                self.applyDiscovered(discovered)
            }
        }
    }

    private func applyDiscovered(_ discovered: [DiscoveredApp]) {
        let now = Date()
        var seen = Set<String>()
        var next: [AudioApp] = []

        for item in discovered {
            seen.insert(item.id)
            if item.isPlaying { lastAudible[item.id] = now }
            let recent = lastAudible[item.id].map { now.timeIntervalSince($0) < 8 } ?? false
            let saved = store.level(for: item.id)
            let existing = apps.first { $0.id == item.id }
            let volume = existing?.volume ?? saved.volume
            let muted = existing?.isMuted ?? saved.muted
            let adjusted = muted || volume < 0.995
            guard item.isPlaying || recent || (adjusted && !item.processObjectIDs.isEmpty) else { continue }
            next.append(AudioApp(
                id: item.id,
                name: item.name,
                iconPath: item.iconPath,
                processObjectIDs: item.processObjectIDs,
                isPlaying: item.isPlaying,
                volume: volume,
                isMuted: muted
            ))
        }

        for id in Array(lastAudible.keys) where !seen.contains(id) {
            lastAudible[id] = nil
        }

        next.sort { lhs, rhs in
            if lhs.isPlaying != rhs.isPlaying { return lhs.isPlaying && !rhs.isPlaying }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
        if next != apps { apps = next }
        reconcile()
        watchSilence()
    }

    private func pullMeters() {
        // Level bars only exist in the open Volume tab. Publishing them while the
        // shelf is closed would re-render a view nobody can see, 12 times a second.
        guard isExpanded, IslandChrome.shared.activeModule == .volume else {
            if !meters.isEmpty { meters = [:] }
            return
        }
        var next: [String: Float] = [:]
        for app in apps {
            let peak = sessions[app.id]?.tap.blockPeak ?? 0
            let previous = meters[app.id] ?? 0
            next[app.id] = max(peak, previous * 0.72)
        }
        if next != meters { meters = next }
    }

    private func watchSilence() {
        for (id, session) in sessions {
            let playing = apps.first { $0.id == id }?.isPlaying ?? false
            if session.tap.blockPeak > 0.0008 {
                session.heardAudio = true
                session.silentSince = nil
                continue
            }
            guard playing, session.heardAudio, session.rebuilds < 3 else { continue }
            if session.silentSince == nil {
                session.silentSince = Date()
            } else if let since = session.silentSince, Date().timeIntervalSince(since) > 8 {
                session.rebuilds += 1
                session.silentSince = nil
                session.heardAudio = false
                restart(id)
            }
        }
    }

    private func restart(_ id: String) {
        generations[id, default: 0] += 1
        guard let session = sessions.removeValue(forKey: id) else { return }
        let tap = session.tap
        audioQueue.async { tap.stop() }
        reconcile()
    }

    private func reconcile() {
        guard LicenseCenter.isUnlocked else { return }
        guard let device = OutputDevice.current() else { return }
        if device.name != outputName { outputName = device.name }

        let now = Date()
        let cooling = tapCooldownUntil.map { $0 > now } ?? false

        var wanted = Set<String>()
        for app in apps {
            let wants = wantsTap(app)
            guard wants, !app.processObjectIDs.isEmpty else { continue }
            wanted.insert(app.id)
            let gain: Float = app.isMuted ? 0 : app.volume
            if let session = sessions[app.id],
               session.processIDs == app.processObjectIDs,
               session.deviceUID == device.uid {
                session.tap.setGain(gain)
                continue
            }
            if pending.contains(app.id) { continue }
            if cooling { continue }
            if let until = tapFailUntil[app.id], until > now { continue }
            beginTap(app, device: device, gain: gain)
            // Only start one new tap per reconcile pass — CreateProcessTap is heavy
            // and can stall while System Audio Recording permission settles.
            break
        }

        for id in Array(sessions.keys) where !wanted.contains(id) {
            endTap(id)
        }
    }

    private func wantsTap(_ app: AudioApp) -> Bool {
        if app.isMuted || app.volume < 0.98 { return true }
        if !app.isMuted && app.volume > 0.995 { return false }
        return sessions[app.id] != nil || pending.contains(app.id)
    }

    private func beginTap(_ app: AudioApp, device: OutputDevice, gain: Float) {
        if let existing = sessions.removeValue(forKey: app.id) {
            let old = existing.tap
            audioQueue.async { old.stop() }
        }
        generations[app.id, default: 0] += 1
        let generation = generations[app.id] ?? 0
        let processIDs = app.processObjectIDs
        let name = app.name
        let id = app.id
        pending.insert(id)

        audioQueue.async { [weak self] in
            do {
                let tap = try AppTap(processIDs: processIDs, device: device, gain: gain, name: name)
                DispatchQueue.main.async {
                    guard let self else {
                        tap.stop()
                        return
                    }
                    self.pending.remove(id)
                    guard self.generations[id] == generation else {
                        self.audioQueue.async { tap.stop() }
                        return
                    }
                    guard let current = self.apps.first(where: { $0.id == id }), self.wantsTap(current) else {
                        self.audioQueue.async { tap.stop() }
                        return
                    }
                    let session = TapSession(tap: tap, processIDs: processIDs, deviceUID: device.uid)
                    session.tap.setGain(current.isMuted ? 0 : current.volume)
                    self.sessions[id] = session
                    self.tapFailUntil[id] = nil
                    self.captureWarning = nil
                    NotchInboxStore.shared.noteCaptureWarning(nil)
                }
            } catch {
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.pending.remove(id)
                    guard self.generations[id] == generation else { return }
                    // Back off so a denied / mid-prompt create does not spin every second.
                    self.tapFailUntil[id] = Date().addingTimeInterval(12)
                    self.tapCooldownUntil = Date().addingTimeInterval(2)
                    let message = "\(error.localizedDescription) Allow NotchPanel under System Settings → Privacy & Security → Screen & System Audio Recording → System Audio Recording Only."
                    self.captureWarning = message
                    NotchInboxStore.shared.noteCaptureWarning(message)
                }
            }
        }
    }

    private func endTap(_ id: String) {
        generations[id, default: 0] += 1
        pending.remove(id)
        guard let session = sessions.removeValue(forKey: id) else { return }
        let tap = session.tap
        audioQueue.async { tap.stop() }
    }

    private func readSystemOutput() {
        guard let device = OutputDevice.current() else { return }
        outputName = device.name
        if let volume = device.volume() { systemVolume = volume }
        systemMuted = device.isMuted()
        listenToVolume(of: device.id)
    }

    private func installListeners() {
        var address = AudioObjects.address(kAudioHardwarePropertyDefaultOutputDevice)
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            DispatchQueue.main.async {
                self?.readSystemOutput()
                self?.reconcile()
            }
        }
        storedDeviceBlock = block
        deviceListener = AudioObjectAddPropertyListenerBlock(AudioObjects.system, &address, .main, block) == noErr
    }

    private func listenToVolume(of device: AudioDeviceID) {
        if volumeListenerDevice != 0, let storedVolumeBlock {
            var old = AudioObjects.address(
                kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
                scope: kAudioDevicePropertyScopeOutput
            )
            AudioObjectRemovePropertyListenerBlock(volumeListenerDevice, &old, .main, storedVolumeBlock)
            volumeListenerDevice = 0
        }
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            DispatchQueue.main.async { self?.readSystemOutputSkippingListenerReset() }
        }
        storedVolumeBlock = block
        var address = AudioObjects.address(
            kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            scope: kAudioDevicePropertyScopeOutput
        )
        if AudioObjectAddPropertyListenerBlock(device, &address, .main, block) == noErr {
            volumeListenerDevice = device
        }
    }

    private func readSystemOutputSkippingListenerReset() {
        guard let device = OutputDevice.current() else { return }
        if device.name != outputName { outputName = device.name }
        // A hardware-volume callback mid-drag would fight the slider.
        guard !draggingSystem else { return }
        if let volume = device.volume(), abs(volume - systemVolume) > 0.004 {
            systemVolume = volume
        }
        let muted = device.isMuted()
        if muted != systemMuted { systemMuted = muted }
    }

    private func removeListeners() {
        if deviceListener, let storedDeviceBlock {
            var address = AudioObjects.address(kAudioHardwarePropertyDefaultOutputDevice)
            AudioObjectRemovePropertyListenerBlock(AudioObjects.system, &address, .main, storedDeviceBlock)
        }
        if volumeListenerDevice != 0, let storedVolumeBlock {
            var address = AudioObjects.address(
                kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
                scope: kAudioDevicePropertyScopeOutput
            )
            AudioObjectRemovePropertyListenerBlock(volumeListenerDevice, &address, .main, storedVolumeBlock)
        }
    }
}

@available(macOS 14.2, *)
private final class TapSession {
    let tap: AppTap
    let processIDs: [AudioObjectID]
    let deviceUID: String
    var heardAudio = false
    var silentSince: Date?
    var rebuilds = 0

    init(tap: AppTap, processIDs: [AudioObjectID], deviceUID: String) {
        self.tap = tap
        self.processIDs = processIDs
        self.deviceUID = deviceUID
    }
}

private final class LevelStore {
    private let key = "appLevels"

    struct Level {
        var volume: Float
        var muted: Bool
    }

    func level(for id: String) -> Level {
        guard let all = UserDefaults.standard.dictionary(forKey: key),
              let entry = all[id] as? [String: Any]
        else { return Level(volume: 1, muted: false) }
        let volume = entry["v"] as? Float ?? (entry["v"] as? Double).map(Float.init) ?? 1
        let muted = entry["m"] as? Bool ?? false
        return Level(volume: min(max(volume, 0), 1), muted: muted)
    }

    func set(volume: Float, muted: Bool, for id: String) {
        var all = UserDefaults.standard.dictionary(forKey: key) ?? [:]
        if !muted && volume > 0.995 {
            all.removeValue(forKey: id)
        } else {
            all[id] = ["v": volume, "m": muted]
        }
        UserDefaults.standard.set(all, forKey: key)
    }
}
