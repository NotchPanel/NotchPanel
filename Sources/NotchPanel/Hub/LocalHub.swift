import AppKit
import Darwin
import Foundation
import Network

/// Tiny LAN HTTP server for companion web UI and tray share links.
@available(macOS 14.2, *)
@MainActor
final class LocalHub: ObservableObject {
    static let shared = LocalHub()

    @Published private(set) var isRunning = false
    @Published private(set) var baseURL: URL?
    @Published private(set) var lastError: String?
    @Published var shareLinks: [ShareLink] = []

    struct ShareLink: Identifiable, Equatable {
        let id: String
        let fileName: String
        let token: String
        let url: URL
        let createdAt: Date
    }

    private var listener: NWListener?
    private var shareFiles: [String: URL] = [:]
    private let queue = DispatchQueue(label: "app.notchpanel.local-hub")
    private weak var engine: MixerEngine?
    private let server = HubServer()

    var companionURL: URL? { baseURL }

    func attach(engine: MixerEngine) {
        self.engine = engine
        server.engineProvider = { [weak self] in self?.engine }
        server.shareFileProvider = { [weak self] token in self?.shareFiles[token] }
    }

    func start() {
        guard listener == nil else { return }
        start(on: 18787)
    }

    func stop() {
        listener?.cancel()
        listener = nil
        isRunning = false
        baseURL = nil
        shareFiles = [:]
        shareLinks = []
    }

    @discardableResult
    func share(fileURL: URL, displayName: String) -> ShareLink? {
        start()
        guard let base = baseURL else { return nil }
        let token = randomToken()
        shareFiles[token] = fileURL
        let encoded = displayName.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? displayName
        let link = ShareLink(
            id: token,
            fileName: displayName,
            token: token,
            url: base.appendingPathComponent("share/\(token)/\(encoded)"),
            createdAt: Date()
        )
        shareLinks.insert(link, at: 0)
        if shareLinks.count > 20 { shareLinks = Array(shareLinks.prefix(20)) }
        return link
    }

    func revokeShare(_ id: String) {
        shareFiles.removeValue(forKey: id)
        shareLinks.removeAll { $0.id == id }
    }

    func clearShares() {
        shareFiles = [:]
        shareLinks = []
    }

    func copyCompanionURL() {
        guard let url = companionURL else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(url.absoluteString, forType: .string)
    }

    func copyShareURL(_ link: ShareLink) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(link.url.absoluteString, forType: .string)
    }

    private func start(on port: UInt16) {
        do {
            let listener = try NWListener(using: .tcp, on: NWEndpoint.Port(rawValue: port)!)
            wire(listener, preferredPort: port)
            listener.start(queue: queue)
            self.listener = listener
        } catch {
            if port == 18787 {
                startEphemeral()
            } else {
                lastError = error.localizedDescription
            }
        }
    }

    private func startEphemeral() {
        do {
            let listener = try NWListener(using: .tcp, on: .any)
            wire(listener, preferredPort: nil)
            listener.start(queue: queue)
            self.listener = listener
        } catch {
            lastError = error.localizedDescription
        }
    }

    private func wire(_ listener: NWListener, preferredPort: UInt16?) {
        listener.stateUpdateHandler = { [weak self] state in
            Task { @MainActor in
                guard let self else { return }
                switch state {
                case .ready:
                    let port = preferredPort ?? listener.port?.rawValue ?? 0
                    self.isRunning = true
                    self.lastError = nil
                    self.baseURL = self.makeBaseURL(port: port)
                case .failed(let error):
                    self.lastError = error.localizedDescription
                    self.isRunning = false
                    self.baseURL = nil
                    if preferredPort == 18787 {
                        self.listener?.cancel()
                        self.listener = nil
                        self.startEphemeral()
                    }
                case .cancelled:
                    self.isRunning = false
                    self.baseURL = nil
                default:
                    break
                }
            }
        }
        listener.newConnectionHandler = { [weak self] connection in
            self?.server.handle(connection)
        }
    }

    private func makeBaseURL(port: UInt16) -> URL? {
        let host = lanIPv4() ?? "127.0.0.1"
        return URL(string: "http://\(host):\(port)/")
    }

    private func lanIPv4() -> String? {
        var ranked: [(rank: Int, ip: String)] = []
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return nil }
        defer { freeifaddrs(first) }
        var ptr: UnsafeMutablePointer<ifaddrs>? = first
        while let iface = ptr {
            defer { ptr = iface.pointee.ifa_next }
            let flags = Int32(iface.pointee.ifa_flags)
            guard flags & IFF_UP != 0, flags & IFF_RUNNING != 0 else { continue }
            guard iface.pointee.ifa_addr.pointee.sa_family == UInt8(AF_INET) else { continue }
            let name = String(cString: iface.pointee.ifa_name)
            guard name.hasPrefix("en") || name.hasPrefix("bridge") else { continue }
            var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            getnameinfo(
                iface.pointee.ifa_addr,
                socklen_t(iface.pointee.ifa_addr.pointee.sa_len),
                &hostname,
                socklen_t(hostname.count),
                nil,
                0,
                NI_NUMERICHOST
            )
            let ip = String(cString: hostname)
            if ip.hasPrefix("127.") || ip.hasPrefix("169.254.") { continue }
            let rank: Int
            if name == "en0" {
                rank = 0
            } else if name == "en1" {
                rank = 1
            } else if name.hasPrefix("en") {
                rank = 2
            } else {
                rank = 3
            }
            ranked.append((rank, ip))
        }
        return ranked.sorted { $0.rank < $1.rank }.first?.ip
    }

    private func randomToken() -> String {
        let bytes = (0..<12).map { _ in UInt8.random(in: 0...255) }
        return Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "")
            .replacingOccurrences(of: "/", with: "")
            .replacingOccurrences(of: "=", with: "")
    }
}

/// Network I/O off the main actor.
@available(macOS 14.2, *)
final class HubServer: @unchecked Sendable {
    var engineProvider: (@MainActor () -> MixerEngine?)?
    var shareFileProvider: (@MainActor (String) -> URL?)?

    func handle(_ connection: NWConnection) {
        connection.start(queue: .global(qos: .userInitiated))
        receive(on: connection, buffer: Data())
    }

    private func receive(on connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [weak self] data, _, isComplete, error in
            guard let self else {
                connection.cancel()
                return
            }
            var buf = buffer
            if let data { buf.append(data) }
            if let headerEnd = buf.range(of: Data("\r\n\r\n".utf8)) {
                let headerData = buf.subdata(in: buf.startIndex..<headerEnd.lowerBound)
                let header = String(data: headerData, encoding: .utf8) ?? ""
                let bodyStart = headerEnd.upperBound
                let contentLength = Self.contentLength(from: header)
                if buf.count >= bodyStart + contentLength || contentLength == 0 {
                    let body = contentLength == 0
                        ? Data()
                        : buf.subdata(in: bodyStart..<(bodyStart + contentLength))
                    self.respond(to: connection, header: header, body: body)
                    return
                }
            }
            if isComplete || error != nil {
                connection.cancel()
                return
            }
            self.receive(on: connection, buffer: buf)
        }
    }

    private static func contentLength(from header: String) -> Int {
        for line in header.split(separator: "\r\n") {
            let parts = line.split(separator: ":", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            if parts.count == 2, parts[0].lowercased() == "content-length" {
                return Int(parts[1]) ?? 0
            }
        }
        return 0
    }

    private func respond(to connection: NWConnection, header: String, body: Data) {
        let lines = header.split(separator: "\r\n")
        let requestLine = lines.first.map(String.init) ?? ""
        let parts = requestLine.split(separator: " ")
        let method = parts.count > 0 ? String(parts[0]) : "GET"
        let path = parts.count > 1 ? String(parts[1]) : "/"

        Task { @MainActor in
            let response = self.buildResponse(method: method, path: path, body: body)
            connection.send(content: response, completion: .contentProcessed { _ in
                connection.cancel()
            })
        }
    }

    @MainActor
    private func buildResponse(method: String, path: String, body: Data) -> Data {
        let route = path.split(separator: "?").first.map(String.init) ?? path
        if route == "/" || route == "/index.html" {
            return http(200, contentType: "text/html; charset=utf-8", body: Data(Self.companionHTML.utf8))
        }
        if route == "/api/status" {
            return http(200, contentType: "application/json", body: Data(statusJSON().utf8))
        }
        if route == "/api/volume", method == "POST" {
            applyVolume(from: body)
            return http(200, contentType: "application/json", body: Data("{\"ok\":true}".utf8))
        }
        if route == "/api/mute", method == "POST" {
            applyMute(from: body)
            return http(200, contentType: "application/json", body: Data("{\"ok\":true}".utf8))
        }
        if route.hasPrefix("/share/") {
            return shareResponse(route: route)
        }
        return http(404, contentType: "text/plain", body: Data("Not found".utf8))
    }

    @MainActor
    private func shareResponse(route: String) -> Data {
        let bits = route.split(separator: "/").map(String.init)
        guard bits.count >= 2, bits[0] == "share" else {
            return http(404, contentType: "text/plain", body: Data("Not found".utf8))
        }
        let token = bits[1]
        guard let fileURL = shareFileProvider?(token),
              let data = try? Data(contentsOf: fileURL) else {
            return http(404, contentType: "text/plain", body: Data("Expired".utf8))
        }
        let name = bits.count >= 3 ? bits[2] : fileURL.lastPathComponent
        return http(
            200,
            contentType: "application/octet-stream",
            body: data,
            extraHeaders: ["Content-Disposition: attachment; filename=\"\(name)\""]
        )
    }

    @MainActor
    private func statusJSON() -> String {
        guard let engine = engineProvider?() else { return "{\"apps\":[],\"system\":1}" }
        let apps = engine.apps.map { app -> String in
            let name = app.name.replacingOccurrences(of: "\"", with: "\\\"")
            return "{\"id\":\"\(app.id)\",\"name\":\"\(name)\",\"volume\":\(app.volume),\"muted\":\(app.isMuted)}"
        }.joined(separator: ",")
        return "{\"system\":\(engine.systemVolume),\"systemMuted\":\(engine.systemMuted),\"apps\":[\(apps)]}"
    }

    @MainActor
    private func applyVolume(from body: Data) {
        guard let json = try? JSONSerialization.jsonObject(with: body) as? [String: Any],
              let engine = engineProvider?() else { return }
        if let id = json["id"] as? String, let value = json["volume"] as? Double {
            engine.applyVolume(Float(value), for: id)
        } else if let value = json["system"] as? Double {
            engine.applySystemVolume(Float(value))
        }
    }

    @MainActor
    private func applyMute(from body: Data) {
        guard let json = try? JSONSerialization.jsonObject(with: body) as? [String: Any],
              let engine = engineProvider?() else { return }
        if let id = json["id"] as? String {
            engine.toggleMute(for: id)
        } else if json["system"] != nil {
            engine.toggleSystemMute()
        }
    }

    private func http(_ code: Int, contentType: String, body: Data, extraHeaders: [String] = []) -> Data {
        let reason = code == 200 ? "OK" : (code == 404 ? "Not Found" : "Error")
        var header = "HTTP/1.1 \(code) \(reason)\r\nContent-Type: \(contentType)\r\nContent-Length: \(body.count)\r\nConnection: close\r\nAccess-Control-Allow-Origin: *\r\n"
        for line in extraHeaders { header += line + "\r\n" }
        header += "\r\n"
        var data = Data(header.utf8)
        data.append(body)
        return data
    }

    private static let companionHTML = """
    <!doctype html>
    <html lang="en">
    <meta charset="utf-8"/>
    <meta name="viewport" content="width=device-width,initial-scale=1"/>
    <title>NotchPanel</title>
    <style>
      :root { color-scheme: dark; }
      body { margin: 0; font: 15px/1.4 -apple-system, system-ui, sans-serif; background: #0b0b0c; color: #f2f2f2; }
      header { padding: 20px 18px 8px; }
      h1 { font-size: 22px; margin: 0; letter-spacing: -0.03em; }
      p { margin: 6px 0 0; color: #9a9aa0; font-size: 13px; }
      .row { display: flex; gap: 12px; align-items: center; padding: 14px 18px; border-top: 1px solid #222; }
      .name { flex: 1; min-width: 0; }
      .name strong { display: block; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
      input[type=range] { width: 100%; }
      button { background: #1c1c1f; color: #fff; border: 0; border-radius: 10px; padding: 8px 12px; }
    </style>
    <header>
      <h1>NotchPanel</h1>
      <p>Phone companion on your local network. Audio stays on the Mac.</p>
    </header>
    <div id="list"></div>
    <script>
      async function refresh() {
        const res = await fetch('/api/status');
        const data = await res.json();
        const list = document.getElementById('list');
        list.innerHTML = '';
        list.appendChild(row('System', null, data.system, data.systemMuted));
        for (const app of data.apps || []) {
          list.appendChild(row(app.name, app.id, app.volume, app.muted));
        }
      }
      function row(name, id, volume, muted) {
        const el = document.createElement('div');
        el.className = 'row';
        el.innerHTML = `<div class="name"><strong>${name}</strong></div>
          <button>${muted ? 'Unmute' : 'Mute'}</button>
          <input type="range" min="0" max="1" step="0.01" value="${volume}" style="flex:1.4"/>`;
        const btn = el.querySelector('button');
        const slider = el.querySelector('input');
        btn.onclick = async () => {
          await fetch('/api/mute', { method: 'POST', headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify(id ? { id } : { system: true }) });
          refresh();
        };
        slider.onchange = async () => {
          const body = id ? { id, volume: +slider.value } : { system: +slider.value };
          await fetch('/api/volume', { method: 'POST', headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify(body) });
        };
        return el;
      }
      refresh();
      setInterval(refresh, 1500);
    </script>
    </html>
    """
}
