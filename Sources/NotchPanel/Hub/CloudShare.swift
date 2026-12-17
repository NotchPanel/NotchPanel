import AppKit
import Foundation

struct CloudShareResult: Equatable, Codable, Identifiable {
    let id: String
    let url: URL
    let fileName: String
    let expiresAt: Date
    var emailed: [String] = []
    var emailErrors: [String] = []
    /// Tray item that produced this share, when known.
    var trayItemID: String? = nil
    /// Byte size of the uploaded file (for local quota UI).
    var size: Int64 = 0
}

@available(macOS 14.2, *)
@MainActor
final class CloudShare: ObservableObject {
    static let shared = CloudShare()

    /// Public API host. Override with UserDefaults key `notchpanelShareBase` if needed.
    static var baseURL: URL {
        if let custom = UserDefaults.standard.string(forKey: "notchpanelShareBase"),
           let url = URL(string: custom) {
            return url
        }
        return URL(string: "https://notchpanel.com")!
    }

    /// Upload gate shared with the Worker `UPLOAD_SECRET`.
    static var uploadSecret: String {
        if let custom = UserDefaults.standard.string(forKey: "notchpanelUploadSecret"), !custom.isEmpty {
            return custom
        }
        // Filled at build/deploy time from /tmp or Secrets.plist when present.
        if let url = Bundle.main.url(forResource: "ShareSecret", withExtension: "txt"),
           let value = try? String(contentsOf: url, encoding: .utf8) {
            return value.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return Self.embeddedSecret
    }

    /// Set by Scripts/embed-share-secret.sh during local install.
    private static var embeddedSecret = ""

    @Published private(set) var lastError: String?
    @Published private(set) var busy = false
    @Published private(set) var links: [CloudShareResult] = []

    private var didLoad = false

    private var supportURL: URL {
        let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return root.appendingPathComponent("NotchPanel", isDirectory: true)
            .appendingPathComponent("CloudShares", isDirectory: true)
    }

    private var indexURL: URL {
        supportURL.appendingPathComponent("index.json")
    }

    static func setEmbeddedSecret(_ value: String) {
        embeddedSecret = value
    }

    /// Bytes in active worldwide links (local index).
    var usedBytes: Int64 {
        let now = Date()
        return links.reduce(0) { sum, link in
            guard link.expiresAt > now else { return sum }
            return sum + max(0, link.size)
        }
    }

    var poolBytes: Int64 { LicenseCenter.sharePoolBytes }

    var remainingBytes: Int64 { max(0, poolBytes - usedBytes) }

    var tierLabel: String { LicenseCenter.isLicensed ? "Paid" : "Free" }

    var usageLine: String {
        "\(Self.formatBytes(usedBytes)) of \(Self.formatBytes(poolBytes)) · \(tierLabel)"
    }

    func start() {
        guard !didLoad else { return }
        didLoad = true
        load()
    }

    func upload(
        fileURL: URL,
        password: String,
        days: Int = 7,
        emails: String = "",
        trayItemID: String? = nil
    ) async -> CloudShareResult? {
        busy = true
        lastError = nil
        defer { busy = false }

        let secret = Self.uploadSecret
        guard !secret.isEmpty else {
            lastError = "Share is not configured on this build."
            return nil
        }
        guard password.count >= 4 else {
            lastError = "Password must be at least 4 characters."
            return nil
        }

        let accessed = fileURL.startAccessingSecurityScopedResource()
        defer { if accessed { fileURL.stopAccessingSecurityScopedResource() } }

        let fileSize: Int64
        if let values = try? fileURL.resourceValues(forKeys: [.fileSizeKey]),
           let size = values.fileSize {
            fileSize = Int64(size)
        } else if let attrs = try? FileManager.default.attributesOfItem(atPath: fileURL.path),
                  let size = attrs[.size] as? NSNumber {
            fileSize = size.int64Value
        } else {
            fileSize = 0
        }

        let maxFile = LicenseCenter.shareMaxFileBytes
        let pool = LicenseCenter.sharePoolBytes
        let used = usedBytes
        let remaining = max(0, pool - used)

        if fileSize <= 0 {
            lastError = "Could not read the file size."
            return nil
        }
        if fileSize > maxFile {
            if LicenseCenter.isLicensed {
                lastError = "File is larger than your remaining Share storage (\(Self.formatBytes(remaining)) of \(Self.formatBytes(pool)))."
            } else {
                lastError = "Free Share allows up to \(Self.formatBytes(maxFile)) per file. Buy a license for 2 GB."
            }
            return nil
        }
        if fileSize > remaining {
            if LicenseCenter.isLicensed {
                lastError = "Worldwide Share is full (\(Self.formatBytes(used)) of \(Self.formatBytes(pool))). Delete a link to free space."
            } else {
                lastError = "Free Share is \(Self.formatBytes(pool)) total. Delete a link or buy a license for 2 GB."
            }
            return nil
        }

        guard let fileData = try? Data(contentsOf: fileURL) else {
            lastError = "Could not read the file."
            return nil
        }

        let tier = LicenseCenter.shareTier
        let account = LicenseCenter.shareAccountId
        let boundary = "np-\(UUID().uuidString)"
        var body = Data()
        func append(_ string: String) { body.append(Data(string.utf8)) }
        let name = fileURL.lastPathComponent

        append("--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"password\"\r\n\r\n\(password)\r\n")
        append("--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"days\"\r\n\r\n\(days)\r\n")
        append("--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"tier\"\r\n\r\n\(tier)\r\n")
        append("--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"account\"\r\n\r\n\(account)\r\n")
        if !emails.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            append("--\(boundary)\r\n")
            append("Content-Disposition: form-data; name=\"emails\"\r\n\r\n\(emails)\r\n")
        }
        append("--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"file\"; filename=\"\(name)\"\r\n")
        append("Content-Type: application/octet-stream\r\n\r\n")
        body.append(fileData)
        append("\r\n--\(boundary)--\r\n")

        var request = URLRequest(url: Self.baseURL.appendingPathComponent("api/share/upload"))
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.setValue(secret, forHTTPHeaderField: "x-notchpanel-upload")
        request.setValue(tier, forHTTPHeaderField: "x-notchpanel-tier")
        request.setValue(account, forHTTPHeaderField: "x-notchpanel-account")
        request.httpBody = body
        request.timeoutInterval = 300

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            if code >= 200, code < 300,
               let id = json?["id"] as? String,
               let urlString = json?["url"] as? String,
               let url = URL(string: urlString) {
                let expires = (json?["expiresAt"] as? Double).map { Date(timeIntervalSince1970: $0 / 1000) } ?? Date().addingTimeInterval(TimeInterval(days * 86400))
                let emailed = json?["emailed"] as? [String] ?? []
                let emailErrors = json?["emailErrors"] as? [String] ?? []
                let remoteSize = (json?["size"] as? NSNumber)?.int64Value ?? Int64(fileData.count)
                let result = CloudShareResult(
                    id: id,
                    url: url,
                    fileName: name,
                    expiresAt: expires,
                    emailed: emailed,
                    emailErrors: emailErrors,
                    trayItemID: trayItemID,
                    size: remoteSize
                )
                links.insert(result, at: 0)
                save()
                if !emailErrors.isEmpty {
                    lastError = emailErrors.joined(separator: " · ")
                }
                let bodyText: String
                if emailed.isEmpty {
                    bodyText = url.absoluteString
                } else {
                    bodyText = "Emailed \(emailed.joined(separator: ", ")) · \(url.absoluteString)"
                }
                NotchInboxStore.shared.post(
                    kind: .system,
                    title: "Worldwide share ready",
                    body: bodyText,
                    banner: true
                )
                return result
            }
            lastError = Self.errorMessage(from: json, code: code)
            return nil
        } catch {
            lastError = error.localizedDescription
            return nil
        }
    }

    func copy(_ result: CloudShareResult) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(result.url.absoluteString, forType: .string)
    }

    /// Cloud shares tied to a tray file (by id, then by file name).
    func links(forTrayItem item: TrayFile) -> [CloudShareResult] {
        let byID = links.filter { $0.trayItemID == item.id }
        if !byID.isEmpty { return byID }
        return links.filter { $0.fileName == item.displayName || $0.fileName == item.originalName }
    }

    /// Removes the share from this Mac and deletes the objects from R2.
    func delete(_ result: CloudShareResult) async {
        busy = true
        lastError = nil
        defer { busy = false }

        let ok = await wipeRemote(result.id)
        links.removeAll { $0.id == result.id }
        save()
        if ok {
            NotchInboxStore.shared.post(
                kind: .system,
                title: "Worldwide share deleted",
                body: result.fileName,
                banner: false
            )
        }
    }

    /// Deletes every cloud share for a tray file, then returns whether R2 wipe succeeded for all.
    @discardableResult
    func deleteLinks(forTrayItem item: TrayFile) async -> Bool {
        let targets = links(forTrayItem: item)
        guard !targets.isEmpty else { return true }
        busy = true
        lastError = nil
        defer { busy = false }

        var allOK = true
        for link in targets {
            let ok = await wipeRemote(link.id)
            if !ok { allOK = false }
            links.removeAll { $0.id == link.id }
        }
        save()
        return allOK
    }

    private func wipeRemote(_ id: String) async -> Bool {
        let secret = Self.uploadSecret
        guard !secret.isEmpty else {
            lastError = "Share is not configured on this build."
            return false
        }

        var request = URLRequest(url: Self.baseURL.appendingPathComponent("api/share/\(id)"))
        request.httpMethod = "DELETE"
        request.setValue(secret, forHTTPHeaderField: "x-notchpanel-upload")
        request.timeoutInterval = 30

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            if code >= 200, code < 300 { return true }
            if code == 404 { return true }
            let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            lastError = (json?["error"] as? String) ?? "Delete failed (\(code))."
            return false
        } catch {
            lastError = error.localizedDescription
            return false
        }
    }

    private func load() {
        guard let data = try? Data(contentsOf: indexURL),
              let decoded = try? JSONDecoder().decode([CloudShareResult].self, from: data) else {
            links = []
            return
        }
        let now = Date()
        links = decoded.filter { $0.expiresAt > now }
        if links.count != decoded.count { save() }
    }

    private func save() {
        try? FileManager.default.createDirectory(at: supportURL, withIntermediateDirectories: true)
        guard let data = try? JSONEncoder().encode(links) else { return }
        try? data.write(to: indexURL, options: .atomic)
    }

    private static func errorMessage(from json: [String: Any]?, code: Int) -> String {
        if let error = json?["error"] as? String, !error.isEmpty {
            return error
        }
        if let codeName = json?["code"] as? String {
            switch codeName {
            case "file_too_large":
                return "File is too large for your Share plan."
            case "quota_exceeded":
                return "Worldwide Share storage is full."
            default:
                break
            }
        }
        return "Upload failed (\(code))."
    }

    static func formatBytes(_ value: Int64) -> String {
        let v = Double(max(0, value))
        if v < 1024 { return "\(Int(v)) B" }
        if v < 1024 * 1024 { return String(format: "%.0f KB", v / 1024) }
        if v < 1024 * 1024 * 1024 { return String(format: "%.1f MB", v / (1024 * 1024)) }
        return String(format: "%.1f GB", v / (1024 * 1024 * 1024))
    }
}
