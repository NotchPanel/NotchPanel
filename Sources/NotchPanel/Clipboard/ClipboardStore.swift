import AppKit
import Foundation

struct ClipboardItem: Identifiable, Equatable, Codable {
    enum Kind: String, Codable {
        case text
        case url
        case image
    }

    let id: String
    let kind: Kind
    let preview: String
    let text: String?
    let urlString: String?
    let imageFileName: String?
    let createdAt: Date

    var displayTitle: String {
        switch kind {
        case .text, .url:
            let line = preview.trimmingCharacters(in: .whitespacesAndNewlines)
            return line.isEmpty ? "Empty" : line
        case .image:
            return preview.isEmpty ? "Image" : preview
        }
    }
}

@MainActor
final class ClipboardStore: ObservableObject {
    static let shared = ClipboardStore()

    @Published private(set) var items: [ClipboardItem] = []
    /// Which history row should show a brief “Copied” confirmation.
    @Published private(set) var copiedItemID: String?
    /// Bumps on every successful pasteboard capture (including duplicates). Used by onboarding.
    @Published private(set) var ingestTick: Int = 0

    private var timer: Timer?
    private var copiedClear: DispatchWorkItem?
    private var lastChangeCount = NSPasteboard.general.changeCount
    private let limit = 50
    private let folderName = "Clipboard"

    private var supportURL: URL {
        let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return root.appendingPathComponent("NotchPanel", isDirectory: true)
            .appendingPathComponent(folderName, isDirectory: true)
    }

    private var indexURL: URL {
        supportURL.appendingPathComponent("history.json")
    }

    func start() {
        ensureFolder()
        load()
        lastChangeCount = NSPasteboard.general.changeCount
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.45, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
        timer?.tolerance = 0.25
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    func clearAll() {
        for item in items {
            removeImageFile(item.imageFileName)
        }
        items = []
        copiedItemID = nil
        copiedClear?.cancel()
        save()
    }

    func remove(_ id: String) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        removeImageFile(items[index].imageFileName)
        items.remove(at: index)
        if copiedItemID == id { copiedItemID = nil }
        save()
    }

    func copy(_ item: ClipboardItem) {
        let board = NSPasteboard.general
        board.clearContents()
        switch item.kind {
        case .text:
            board.setString(item.text ?? item.preview, forType: .string)
        case .url:
            if let string = item.urlString, let url = URL(string: string) {
                board.writeObjects([url as NSURL])
                board.setString(string, forType: .string)
            } else {
                board.setString(item.preview, forType: .string)
            }
        case .image:
            if let name = item.imageFileName,
               let data = try? Data(contentsOf: supportURL.appendingPathComponent(name)),
               let image = NSImage(data: data) {
                board.writeObjects([image])
            }
        }
        lastChangeCount = board.changeCount
        flashCopied(item.id)
    }

    private func flashCopied(_ id: String) {
        copiedClear?.cancel()
        copiedItemID = id
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.copiedItemID == id else { return }
            self.copiedItemID = nil
        }
        copiedClear = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: work)
    }

    func image(for item: ClipboardItem) -> NSImage? {
        guard let name = item.imageFileName else { return nil }
        return NSImage(contentsOf: supportURL.appendingPathComponent(name))
    }

    private func poll() {
        let board = NSPasteboard.general
        let count = board.changeCount
        guard count != lastChangeCount else { return }
        lastChangeCount = count
        guard let captured = capture(from: board) else { return }
        // Always signal a capture — duplicates skip the list but still count for tours.
        ingestTick &+= 1
        if let first = items.first, first.isDuplicate(of: captured) { return }
        items.insert(captured, at: 0)
        while items.count > limit {
            let dropped = items.removeLast()
            removeImageFile(dropped.imageFileName)
        }
        save()
    }

    private func capture(from board: NSPasteboard) -> ClipboardItem? {
        if isSensitive(board) { return nil }

        if let urls = board.readObjects(forClasses: [NSURL.self], options: nil) as? [URL],
           let url = urls.first,
           url.isFileURL == false {
            let string = url.absoluteString
            return ClipboardItem(
                id: UUID().uuidString,
                kind: .url,
                preview: string,
                text: string,
                urlString: string,
                imageFileName: nil,
                createdAt: Date()
            )
        }

        if let images = board.readObjects(forClasses: [NSImage.self], options: nil) as? [NSImage],
           let image = images.first,
           let fileName = storeImage(image) {
            let size = image.size
            let preview = "Image \(Int(size.width))×\(Int(size.height))"
            return ClipboardItem(
                id: UUID().uuidString,
                kind: .image,
                preview: preview,
                text: nil,
                urlString: nil,
                imageFileName: fileName,
                createdAt: Date()
            )
        }

        if let text = board.string(forType: .string)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
           !text.isEmpty {
            let preview = text.count > 160 ? String(text.prefix(160)) + "…" : text
            return ClipboardItem(
                id: UUID().uuidString,
                kind: .text,
                preview: preview,
                text: text,
                urlString: nil,
                imageFileName: nil,
                createdAt: Date()
            )
        }

        return nil
    }

    private func isSensitive(_ board: NSPasteboard) -> Bool {
        let types = Set(board.types?.map(\.rawValue) ?? [])
        let blocked: Set<String> = [
            "org.nspasteboard.ConcealedType",
            "org.nspasteboard.TransientType",
            "org.nspasteboard.AutoGeneratedType",
            "com.apple.is-remote-clipboard",
            "com.apple.security.password",
            "PasswordPboardType"
        ]
        return !types.isDisjoint(with: blocked)
    }

    private func storeImage(_ image: NSImage) -> String? {
        ensureFolder()
        let name = "\(UUID().uuidString).png"
        let url = supportURL.appendingPathComponent(name)
        guard let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let data = rep.representation(using: .png, properties: [:]) else { return nil }
        do {
            try data.write(to: url, options: .atomic)
            return name
        } catch {
            return nil
        }
    }

    private func removeImageFile(_ name: String?) {
        guard let name else { return }
        try? FileManager.default.removeItem(at: supportURL.appendingPathComponent(name))
    }

    private func ensureFolder() {
        try? FileManager.default.createDirectory(at: supportURL, withIntermediateDirectories: true)
    }

    private func load() {
        ensureFolder()
        guard let data = try? Data(contentsOf: indexURL),
              let decoded = try? JSONDecoder().decode([ClipboardItem].self, from: data) else {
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

private extension ClipboardItem {
    func isDuplicate(of other: ClipboardItem) -> Bool {
        guard kind == other.kind else { return false }
        switch kind {
        case .text:
            return text == other.text
        case .url:
            return urlString == other.urlString
        case .image:
            return preview == other.preview
        }
    }
}
