import AppKit
import Foundation

struct NotchPanelPlugin: Identifiable, Equatable, Codable {
    enum Action: String, Codable {
        case url
        case shell
        case muteAll
        case expand
        case openModule
    }

    var id: String { name.lowercased().replacingOccurrences(of: " ", with: "-") }
    var name: String
    var symbol: String
    var action: Action
    var url: String?
    var command: String?
    var module: String?
}

@available(macOS 14.2, *)
@MainActor
final class PluginStore: ObservableObject {
    static let shared = PluginStore()

    @Published private(set) var plugins: [NotchPanelPlugin] = []

    private var folderURL: URL {
        let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return root.appendingPathComponent("NotchPanel/Plugins", isDirectory: true)
    }

    func start() {
        ensureSamples()
        reload()
    }

    func stop() {}

    func reload() {
        ensureFolder()
        var loaded: [NotchPanelPlugin] = []
        let files = (try? FileManager.default.contentsOfDirectory(
            at: folderURL,
            includingPropertiesForKeys: nil
        )) ?? []
        for file in files where file.pathExtension.lowercased() == "json" {
            guard let data = try? Data(contentsOf: file),
                  let plugin = try? JSONDecoder().decode(NotchPanelPlugin.self, from: data) else { continue }
            loaded.append(plugin)
        }
        plugins = loaded.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func revealFolder() {
        ensureFolder()
        NSWorkspace.shared.open(folderURL)
    }

    func run(_ plugin: NotchPanelPlugin, engine: MixerEngine) {
        switch plugin.action {
        case .url:
            if let text = plugin.url, let url = URL(string: text) {
                NSWorkspace.shared.open(url)
            }
        case .shell:
            guard let command = plugin.command, !command.isEmpty else { return }
            let task = Process()
            task.executableURL = URL(fileURLWithPath: "/bin/zsh")
            task.arguments = ["-lc", command]
            try? task.run()
        case .muteAll:
            engine.muteAllApps()
        case .expand:
            engine.isExpanded = true
        case .openModule:
            if let raw = plugin.module, let module = IslandModule(rawValue: raw) {
                IslandChrome.shared.activeModule = module
                engine.isExpanded = true
            }
        }
    }

    private func ensureFolder() {
        try? FileManager.default.createDirectory(at: folderURL, withIntermediateDirectories: true)
    }

    private func ensureSamples() {
        ensureFolder()
        let marker = folderURL.appendingPathComponent(".seeded")
        guard !FileManager.default.fileExists(atPath: marker.path) else { return }
        let samples: [NotchPanelPlugin] = [
            NotchPanelPlugin(
                name: "NotchPanel site",
                symbol: "safari",
                action: .url,
                url: "https://notchpanel.com/",
                command: nil,
                module: nil
            ),
            NotchPanelPlugin(
                name: "Mute all apps",
                symbol: "speaker.slash",
                action: .muteAll,
                url: nil,
                command: nil,
                module: nil
            ),
            NotchPanelPlugin(
                name: "Open Files tray",
                symbol: "tray",
                action: .openModule,
                url: nil,
                command: nil,
                module: "files"
            )
        ]
        for plugin in samples {
            let url = folderURL.appendingPathComponent("\(plugin.id).json")
            if let data = try? JSONEncoder().encode(plugin) {
                try? data.write(to: url, options: .atomic)
            }
        }
        try? Data().write(to: marker)
    }
}
