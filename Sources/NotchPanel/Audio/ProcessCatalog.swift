import AppKit
import CoreAudio
import Darwin
import Foundation

struct DiscoveredApp: Equatable {
    var id: String
    var name: String
    var iconPath: String?
    var processObjectIDs: [AudioObjectID]
    var isPlaying: Bool
}

enum ProcessCatalog {
    private static let blockedNames: Set<String> = [
        "coreaudiod", "audioanalyticsd", "usbaudiod", "bluetoothaudiod", "NotchPanel",
    ]

    static func snapshot() -> [DiscoveredApp] {
        let selfPID = ProcessInfo.processInfo.processIdentifier
        let objectIDs = AudioObjects.objectIDs(AudioObjects.system, kAudioHardwarePropertyProcessObjectList)
        var groups: [String: DiscoveredApp] = [:]

        for objectID in objectIDs {
            guard let pid: pid_t = AudioObjects.get(objectID, kAudioProcessPropertyPID, default: 0),
                  pid > 1,
                  pid != selfPID
            else { continue }

            let playing = (AudioObjects.get(objectID, kAudioProcessPropertyIsRunningOutput, default: UInt32(0)) ?? 0) != 0
            let audioBundle = AudioObjects.copyString(objectID, kAudioProcessPropertyBundleID) ?? ""
            let owner = owner(of: pid, audioBundleID: audioBundle)
            if blockedNames.contains(owner.name) || owner.id == Bundle.main.bundleIdentifier { continue }
            if owner.id == "com.apple.audio.coreaudiod" { continue }

            if var existing = groups[owner.id] {
                if !existing.processObjectIDs.contains(objectID) {
                    existing.processObjectIDs.append(objectID)
                }
                existing.isPlaying = existing.isPlaying || playing
                if existing.iconPath == nil { existing.iconPath = owner.iconPath }
                groups[owner.id] = existing
            } else {
                groups[owner.id] = DiscoveredApp(
                    id: owner.id,
                    name: owner.name,
                    iconPath: owner.iconPath,
                    processObjectIDs: [objectID],
                    isPlaying: playing
                )
            }
        }

        return groups.values.map { app in
            var copy = app
            copy.processObjectIDs.sort()
            return copy
        }
    }

    private struct Owner {
        var id: String
        var name: String
        var iconPath: String?
    }

    private static func owner(of pid: pid_t, audioBundleID: String) -> Owner {
        let path = executablePath(pid)
        let toolName = path.isEmpty ? "Process \(pid)" : URL(fileURLWithPath: path).lastPathComponent

        // A process that lives inside an app bundle belongs to that app.
        // Chrome Helper.app is nested in Chrome.app, so this is one row per app.
        if let url = bundleURL(for: pid) {
            let outer = outermostApp(containing: url) ?? url
            if !isSystemLocation(outer), path.isEmpty || path.hasPrefix(outer.path) || url.path.hasPrefix(outer.path) {
                return owner(forAppAt: outer, fallbackName: NSRunningApplication(processIdentifier: pid)?.localizedName)
            }
        }

        // WebKit and GPU helpers often live under /System and are reparented to
        // launchd. The responsible app is the browser or host, not the helper.
        // Only helpers take this path, so a terminal tool stays a tool.
        if looksLikeHelper(audioBundleID: audioBundleID, path: path, name: toolName) {
            if let adopted = responsibleOwner(of: pid) {
                return adopted
            }
            var current = pid
            var seen = Set<pid_t>()
            for _ in 0..<8 {
                guard seen.insert(current).inserted, let parent = parentPID(current), parent > 1 else { break }
                current = parent
                guard let url = bundleURL(for: current) else { continue }
                let outer = outermostApp(containing: url) ?? url
                guard !isSystemLocation(outer) else { continue }
                let app = NSRunningApplication(processIdentifier: current)
                if app?.activationPolicy == .regular || path.hasPrefix(outer.path) {
                    return owner(forAppAt: outer, fallbackName: app?.localizedName)
                }
            }
        }

        return Owner(
            id: path.isEmpty ? "pid:\(pid)" : "path:\(path)",
            name: toolName,
            iconPath: nil
        )
    }

    private static func looksLikeHelper(audioBundleID: String, path: String, name: String) -> Bool {
        let haystack = (audioBundleID + " " + path + " " + name).lowercased()
        return haystack.contains("helper") || haystack.contains("webkit") || haystack.contains("renderer") || haystack.contains("gpu process")
    }

    private static func isSystemLocation(_ url: URL) -> Bool {
        let path = url.path
        return path.hasPrefix("/System/") || path.hasPrefix("/usr/") || path.hasPrefix("/Library/")
    }

    private static func bundleURL(for pid: pid_t) -> URL? {
        NSRunningApplication(processIdentifier: pid)?.bundleURL
    }

    private static func owner(forAppAt url: URL, fallbackName: String?) -> Owner {
        let bundle = Bundle(url: url)
        let id = bundle?.bundleIdentifier ?? "path:\(url.path)"
        let name = (bundle?.localizedInfoDictionary?["CFBundleDisplayName"] as? String)
            ?? (bundle?.infoDictionary?["CFBundleDisplayName"] as? String)
            ?? (bundle?.infoDictionary?["CFBundleName"] as? String)
            ?? fallbackName
            ?? FileManager.default.displayName(atPath: url.path)
        return Owner(id: id, name: name, iconPath: url.path)
    }

    private static func outermostApp(containing url: URL) -> URL? {
        var current = url.standardizedFileURL
        var found: URL?
        while current.path != "/" {
            if current.pathExtension == "app" { found = current }
            let parent = current.deletingLastPathComponent()
            if parent.path == current.path { break }
            current = parent
        }
        return found
    }

    /// XPC helpers such as `com.apple.WebKit.GPU` report launchd as their parent.
    /// This returns the regular app that owns the helper.
    private static func responsibleOwner(of pid: pid_t) -> Owner? {
        typealias Responsible = @convention(c) (pid_t) -> pid_t
        guard let symbol = dlsym(dlopen(nil, RTLD_LAZY), "responsibility_get_pid_responsible_for_pid") else {
            return nil
        }
        let responsiblePID = unsafeBitCast(symbol, to: Responsible.self)(pid)
        guard responsiblePID > 1, responsiblePID != pid else { return nil }
        guard let app = NSRunningApplication(processIdentifier: responsiblePID),
              app.activationPolicy == .regular,
              let url = app.bundleURL
        else { return nil }
        let outer = outermostApp(containing: url) ?? url
        return owner(forAppAt: outer, fallbackName: app.localizedName)
    }

    private static func parentPID(_ pid: pid_t) -> pid_t? {
        var info = proc_bsdinfo()
        let size = proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, Int32(MemoryLayout<proc_bsdinfo>.stride))
        guard size == MemoryLayout<proc_bsdinfo>.stride else { return nil }
        let parent = pid_t(info.pbi_ppid)
        return parent > 1 ? parent : nil
    }

    private static func executablePath(_ pid: pid_t) -> String {
        var buffer = [CChar](repeating: 0, count: Int(MAXPATHLEN))
        let length = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        guard length > 0 else { return "" }
        return String(cString: buffer)
    }
}
