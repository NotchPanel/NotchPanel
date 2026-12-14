import AppKit
import Foundation
import QuickLookThumbnailing
import UniformTypeIdentifiers

struct TrayFile: Identifiable, Equatable, Codable {
    let id: String
    let originalName: String
    let storedName: String
    let createdAt: Date

    var displayName: String { originalName }
}

@MainActor
final class FileTrayStore: ObservableObject {
    static let shared = FileTrayStore()

    @Published private(set) var items: [TrayFile] = []
    @Published private(set) var thumbnails: [String: NSImage] = [:]

    private let folderName = "Tray"
    private var thumbnailPending: Set<String> = []
    private let thumbnailPointSize = CGSize(width: 40, height: 40)

    private var supportURL: URL {
        let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return root.appendingPathComponent("NotchPanel", isDirectory: true)
            .appendingPathComponent(folderName, isDirectory: true)
    }

    private var indexURL: URL {
        supportURL.appendingPathComponent("index.json")
    }

    func start() {
        ensureFolder()
        load()
    }

    func stop() {}

    func ingest(_ urls: [URL]) {
        ensureFolder()
        var added: [TrayFile] = []
        for url in urls {
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            guard let item = copyIntoTray(url) else { continue }
            added.append(item)
        }
        guard !added.isEmpty else { return }
        items.insert(contentsOf: added, at: 0)
        for item in added {
            requestThumbnail(for: item)
        }
        save()
        NotchInboxStore.shared.noteTrayAdded(
            count: added.count,
            names: added.map(\.originalName)
        )
    }

    /// Shared by tray, share, and notch drag destinations.
    @discardableResult
    func ingestProviders(_ providers: [NSItemProvider]) -> Bool {
        guard !providers.isEmpty else { return false }
        var urls: [URL] = []
        let group = DispatchGroup()
        for provider in providers {
            group.enter()
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                defer { group.leave() }
                if let data = item as? Data,
                   let url = URL(dataRepresentation: data, relativeTo: nil) {
                    urls.append(url)
                } else if let url = item as? URL {
                    urls.append(url)
                } else if let string = item as? String, let url = URL(string: string) {
                    urls.append(url)
                }
            }
        }
        group.notify(queue: .main) { [weak self] in
            self?.ingest(urls)
        }
        return true
    }

    func ingestPasteboard(_ pasteboard: NSPasteboard) -> Bool {
        let options: [NSPasteboard.ReadingOptionKey: Any] = [
            .urlReadingFileURLsOnly: true
        ]
        guard let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: options) as? [URL],
              !urls.isEmpty else { return false }
        ingest(urls)
        return true
    }

    func open(_ item: TrayFile) {
        NSWorkspace.shared.open(fileURL(for: item))
    }

    func reveal(_ item: TrayFile) {
        NSWorkspace.shared.activateFileViewerSelecting([fileURL(for: item)])
    }

    /// Puts the tray file on the pasteboard so Finder and other apps can paste a copy.
    func copy(_ item: TrayFile) {
        let url = fileURL(for: item)
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        let board = NSPasteboard.general
        board.clearContents()
        board.writeObjects([url as NSURL])
    }

    func remove(_ id: String) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        let item = items.remove(at: index)
        try? FileManager.default.removeItem(at: fileURL(for: item))
        thumbnails.removeValue(forKey: id)
        thumbnailPending.remove(id)
        save()
    }

    func clearAll() {
        for item in items {
            try? FileManager.default.removeItem(at: fileURL(for: item))
        }
        items = []
        thumbnails = [:]
        thumbnailPending = []
        save()
    }

    func fileURL(for item: TrayFile) -> URL {
        supportURL.appendingPathComponent(item.storedName)
    }

    /// QuickLook / image preview when available; otherwise the Finder file icon.
    func preview(for item: TrayFile) -> NSImage {
        if let cached = thumbnails[item.id] { return cached }
        let fallback = fileIcon(for: item)
        requestThumbnail(for: item)
        return fallback
    }

    private func fileIcon(for item: TrayFile) -> NSImage {
        let image = NSWorkspace.shared.icon(forFile: fileURL(for: item).path)
        image.size = thumbnailPointSize
        return image
    }

    private func requestThumbnail(for item: TrayFile) {
        guard !thumbnailPending.contains(item.id), thumbnails[item.id] == nil else { return }
        thumbnailPending.insert(item.id)
        let url = fileURL(for: item)
        let size = thumbnailPointSize
        let scale = NSScreen.main?.backingScaleFactor ?? 2

        if let type = UTType(filenameExtension: url.pathExtension), type.conforms(to: .image),
           let image = NSImage(contentsOf: url) {
            thumbnails[item.id] = scaledImage(image, to: size)
            thumbnailPending.remove(item.id)
            return
        }

        let request = QLThumbnailGenerator.Request(
            fileAt: url,
            size: size,
            scale: scale,
            representationTypes: .thumbnail
        )
        QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { [weak self] rep, _ in
            Task { @MainActor in
                guard let self else { return }
                self.thumbnailPending.remove(item.id)
                if let image = rep?.nsImage {
                    self.thumbnails[item.id] = image
                }
            }
        }
    }

    private func scaledImage(_ image: NSImage, to size: CGSize) -> NSImage {
        let out = NSImage(size: size)
        out.lockFocus()
        NSGraphicsContext.current?.imageInterpolation = .high
        let ratio = min(size.width / max(image.size.width, 1), size.height / max(image.size.height, 1))
        let draw = NSSize(width: image.size.width * ratio, height: image.size.height * ratio)
        let origin = NSPoint(x: (size.width - draw.width) / 2, y: (size.height - draw.height) / 2)
        image.draw(in: NSRect(origin: origin, size: draw), from: .zero, operation: .copy, fraction: 1)
        out.unlockFocus()
        return out
    }

    private func copyIntoTray(_ source: URL) -> TrayFile? {
        let name = source.lastPathComponent
        guard !name.isEmpty else { return nil }
        let id = UUID().uuidString
        let stored = "\(id)-\(name)"
        let dest = supportURL.appendingPathComponent(stored)
        do {
            if FileManager.default.fileExists(atPath: dest.path) {
                try FileManager.default.removeItem(at: dest)
            }
            try FileManager.default.copyItem(at: source, to: dest)
            return TrayFile(id: id, originalName: name, storedName: stored, createdAt: Date())
        } catch {
            return nil
        }
    }

    private func ensureFolder() {
        try? FileManager.default.createDirectory(at: supportURL, withIntermediateDirectories: true)
    }

    private func load() {
        ensureFolder()
        guard let data = try? Data(contentsOf: indexURL),
              let decoded = try? JSONDecoder().decode([TrayFile].self, from: data) else {
            items = []
            return
        }
        items = decoded.filter { FileManager.default.fileExists(atPath: fileURL(for: $0).path) }
        if items.count != decoded.count { save() }
        for item in items {
            requestThumbnail(for: item)
        }
    }

    private func save() {
        ensureFolder()
        guard let data = try? JSONEncoder().encode(items) else { return }
        try? data.write(to: indexURL, options: .atomic)
    }
}
