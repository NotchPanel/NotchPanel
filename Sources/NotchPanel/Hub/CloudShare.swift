import AppKit
import Foundation

struct CloudShareResult: Equatable {
    let id: String
    let url: URL
    let fileName: String
    let expiresAt: Date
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
    @Published var links: [CloudShareResult] = []

    static func setEmbeddedSecret(_ value: String) {
        embeddedSecret = value
    }

    func upload(fileURL: URL, password: String, days: Int = 7) async -> CloudShareResult? {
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

        guard let fileData = try? Data(contentsOf: fileURL) else {
            lastError = "Could not read the file."
            return nil
        }

        let boundary = "np-\(UUID().uuidString)"
        var body = Data()
        func append(_ string: String) { body.append(Data(string.utf8)) }
        let name = fileURL.lastPathComponent

        append("--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"password\"\r\n\r\n\(password)\r\n")
        append("--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"days\"\r\n\r\n\(days)\r\n")
        append("--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"file\"; filename=\"\(name)\"\r\n")
        append("Content-Type: application/octet-stream\r\n\r\n")
        body.append(fileData)
        append("\r\n--\(boundary)--\r\n")

        var request = URLRequest(url: Self.baseURL.appendingPathComponent("api/share/upload"))
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.setValue(secret, forHTTPHeaderField: "x-notchpanel-upload")
        request.httpBody = body
        request.timeoutInterval = 120

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            if code >= 200, code < 300,
               let id = json?["id"] as? String,
               let urlString = json?["url"] as? String,
               let url = URL(string: urlString) {
                let expires = (json?["expiresAt"] as? Double).map { Date(timeIntervalSince1970: $0 / 1000) } ?? Date().addingTimeInterval(TimeInterval(days * 86400))
                let result = CloudShareResult(id: id, url: url, fileName: name, expiresAt: expires)
                links.insert(result, at: 0)
                NotchInboxStore.shared.post(
                    kind: .system,
                    title: "Worldwide share ready",
                    body: url.absoluteString,
                    banner: true
                )
                return result
            }
            lastError = (json?["error"] as? String) ?? "Upload failed (\(code))."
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
}
