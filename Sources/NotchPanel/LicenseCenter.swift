import CryptoKit
import Foundation

/// Polar license keys. The public customer-portal calls need no API token,
/// so none is shipped in the app. Each activation is a device on the Polar dashboard.
///
/// The first launch starts a 30-day trial on this Mac. Nothing is sent.
/// After the trial, volume changes wait for a Polar key for the NotchPanel benefit.
@MainActor
final class LicenseCenter: ObservableObject {
    static let shared = LicenseCenter()

    /// CausQ organization on Polar. The 30-day trial still runs before this is required.
    static let organizationID = "ac1a6177-a39f-4215-80e3-1ada3ca9fdbb"
    /// NotchPanel license-key benefit. A key for another product is refused.
    static let benefitID = "d4665e42-bf41-45cc-aa2e-2822c9ed929c"

    /// Worldwide Share storage for free / trial installs.
    static let freeSharePoolBytes: Int64 = 10 * 1024 * 1024
    /// Worldwide Share storage for a valid Polar license (shared across activations).
    static let paidSharePoolBytes: Int64 = 2 * 1024 * 1024 * 1024

    @Published private(set) var hasKey = false
    @Published private(set) var maskedKey = ""
    @Published private(set) var note = ""

    /// Short label for the mixer. Days left and the key field stay in the info menu.
    var statusLine: String {
        if hasKey, defaults.bool(forKey: validName) { return "Licensed" }
        if Self.trialSecondsLeft <= 0 { return "Trial ended" }
        return "Free trial"
    }

    private let defaults = UserDefaults.standard
    private let keyName = "licenseKey"
    private let instanceName = "licenseInstance"
    private let validName = "licenseValid"
    private static let trialName = "trialStarted"
    private static let installIDName = "shareInstallID"
    private static let trialLength: TimeInterval = 30 * 24 * 60 * 60
    private static let endpoint = "https://api.polar.sh/v1/customer-portal/license-keys/"

    static var enforces: Bool { !organizationID.isEmpty }

    static var isUnlocked: Bool {
        if trialSecondsLeft > 0 { return true }
        let key = UserDefaults.standard.string(forKey: "licenseKey") ?? ""
        return UserDefaults.standard.bool(forKey: "licenseValid") && !key.isEmpty
    }

    /// True only with an activated Polar key (not trial).
    static var isLicensed: Bool {
        let key = UserDefaults.standard.string(forKey: "licenseKey") ?? ""
        return UserDefaults.standard.bool(forKey: "licenseValid") && !key.isEmpty
    }

    /// `free` or `paid` for worldwide Share quotas.
    static var shareTier: String { isLicensed ? "paid" : "free" }

    static var sharePoolBytes: Int64 {
        isLicensed ? paidSharePoolBytes : freeSharePoolBytes
    }

    /// Max single upload: free is 10 MB; paid may use the full remaining pool (up to 2 GB).
    static var shareMaxFileBytes: Int64 { sharePoolBytes }

    /// Stable account id for Worker quota: license fingerprint when paid, else install UUID.
    static var shareAccountId: String {
        if isLicensed,
           let key = UserDefaults.standard.string(forKey: "licenseKey")?.trimmingCharacters(in: .whitespacesAndNewlines),
           !key.isEmpty {
            let digest = SHA256.hash(data: Data(key.utf8))
            let hex = digest.map { String(format: "%02x", $0) }.joined()
            return "lic-" + String(hex.prefix(40))
        }
        let defaults = UserDefaults.standard
        if let existing = defaults.string(forKey: installIDName), existing.count >= 8 {
            return existing
        }
        let fresh = "dev-" + UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        defaults.set(fresh, forKey: installIDName)
        return fresh
    }

    private init() {
        if defaults.double(forKey: Self.trialName) <= 0 {
            defaults.set(Date().timeIntervalSince1970, forKey: Self.trialName)
        }
        reloadLabels()
    }

    func refresh() async {
        guard Self.enforces else { return }
        guard let key = defaults.string(forKey: keyName), !key.isEmpty else { return }
        let activation = defaults.string(forKey: instanceName)
        do {
            let (code, data) = try await post("validate", body: Self.validateBody(key: key, activationID: activation))
            if code == 200 {
                let license = try? JSONDecoder().decode(PolarKey.self, from: data)
                if let reason = Self.rejection(status: license?.status, benefit: license?.benefitID) {
                    deny(reason)
                    return
                }
                accept(key: key, activationID: activation)
                return
            }
            if code >= 500 {
                note = "Saved license. The store did not answer."
                return
            }
            deny(Self.message(from: data) ?? "That license key was refused.")
        } catch {
            note = "Saved license. The store did not answer."
        }
    }

    func activate(_ raw: String) async {
        let key = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else {
            note = "Enter a license key."
            return
        }
        guard Self.enforces else {
            note = "Set the Polar organization id in LicenseCenter before a key can be checked."
            return
        }
        do {
            let (code, data) = try await post("activate", body: [
                "key": key,
                "organization_id": Self.organizationID,
                "label": Self.machineName
            ])
            if code == 200 {
                let created = try? JSONDecoder().decode(PolarActivationCreated.self, from: data)
                if let reason = Self.rejection(status: created?.licenseKey?.status, benefit: created?.licenseKey?.benefitID) {
                    if let id = created?.id {
                        _ = try? await post("deactivate", body: [
                            "key": key,
                            "organization_id": Self.organizationID,
                            "activation_id": id
                        ])
                    }
                    note = reason
                    return
                }
                accept(key: key, activationID: created?.id)
                return
            }
            let detail = Self.message(from: data) ?? ""
            if code == 403, detail.localizedCaseInsensitiveContains("does not support activations") {
                try await acceptWithoutActivation(key)
                return
            }
            note = detail.isEmpty ? "That license key was refused." : detail
        } catch {
            note = "Could not reach Polar."
        }
    }

    func deactivate() async {
        let key = defaults.string(forKey: keyName) ?? ""
        let activation = defaults.string(forKey: instanceName) ?? ""
        if Self.enforces, !key.isEmpty, !activation.isEmpty {
            _ = try? await post("deactivate", body: [
                "key": key,
                "organization_id": Self.organizationID,
                "activation_id": activation
            ])
        }
        defaults.removeObject(forKey: keyName)
        defaults.removeObject(forKey: instanceName)
        defaults.set(false, forKey: validName)
        reloadLabels()
    }

    private func acceptWithoutActivation(_ key: String) async throws {
        let (code, data) = try await post("validate", body: Self.validateBody(key: key, activationID: nil))
        guard code == 200 else {
            note = Self.message(from: data) ?? "That license key was refused."
            return
        }
        let license = try? JSONDecoder().decode(PolarKey.self, from: data)
        if let reason = Self.rejection(status: license?.status, benefit: license?.benefitID) {
            note = reason
            return
        }
        accept(key: key, activationID: nil)
    }

    private func accept(key: String, activationID: String?) {
        defaults.set(key, forKey: keyName)
        if let activationID, !activationID.isEmpty {
            defaults.set(activationID, forKey: instanceName)
        } else {
            defaults.removeObject(forKey: instanceName)
        }
        defaults.set(true, forKey: validName)
        reloadLabels()
        note = "Licensed."
    }

    private func deny(_ reason: String) {
        defaults.set(false, forKey: validName)
        reloadLabels()
        note = reason
    }

    private func reloadLabels() {
        let key = defaults.string(forKey: keyName) ?? ""
        hasKey = !key.isEmpty
        maskedKey = Self.mask(key)
        if hasKey, defaults.bool(forKey: validName) {
            note = "Licensed."
        } else {
            note = Self.trialNote()
        }
    }

    private static var trialSecondsLeft: TimeInterval {
        let start = UserDefaults.standard.double(forKey: trialName)
        if start <= 0 { return trialLength }
        return max(0, start + trialLength - Date().timeIntervalSince1970)
    }

    private static func trialNote() -> String {
        let days = Int(ceil(trialSecondsLeft / 86_400))
        if days > 1 { return "Free trial · \(days) days left" }
        if days == 1 { return "Free trial · 1 day left" }
        return "Trial ended. Enter the license key from your purchase."
    }

    private static func rejection(status: String?, benefit: String?) -> String? {
        if let status, status != "granted" {
            if status == "disabled" { return "This license was turned off." }
            if status == "revoked" { return "This license was revoked." }
            return "This license is not active."
        }
        if !benefitID.isEmpty, let benefit, benefit.caseInsensitiveCompare(benefitID) != .orderedSame {
            return "That key is not for NotchPanel."
        }
        return nil
    }

    private static func validateBody(key: String, activationID: String?) -> [String: Any] {
        var body: [String: Any] = [
            "key": key,
            "organization_id": organizationID
        ]
        if let activationID, !activationID.isEmpty {
            body["activation_id"] = activationID
        }
        if !benefitID.isEmpty {
            body["benefit_id"] = benefitID
        }
        return body
    }

    private static func mask(_ key: String) -> String {
        guard key.count > 4 else { return key.isEmpty ? "" : "••••" }
        return "•••• \(key.suffix(4))"
    }

    private static var machineName: String {
        let name = Host.current().localizedName ?? ProcessInfo.processInfo.hostName
        return String(name.prefix(120))
    }

    private static func message(from data: Data) -> String? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        if let detail = json["detail"] as? String, !detail.isEmpty { return detail }
        if let rows = json["detail"] as? [[String: Any]] {
            let text = rows.compactMap { $0["msg"] as? String }.joined(separator: " ")
            return text.isEmpty ? nil : text
        }
        return nil
    }

    private func post(_ action: String, body: [String: Any]) async throws -> (Int, Data) {
        guard let url = URL(string: Self.endpoint + action) else {
            throw URLError(.badURL)
        }
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("2026-10", forHTTPHeaderField: "Polar-Version")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await URLSession.shared.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        return (code, data)
    }
}

private struct PolarActivationCreated: Decodable {
    var id: String?
    var licenseKey: PolarKey?

    enum CodingKeys: String, CodingKey {
        case id
        case licenseKey = "license_key"
    }
}

private struct PolarKey: Decodable {
    var status: String?
    var benefitID: String?

    enum CodingKeys: String, CodingKey {
        case status
        case benefitID = "benefit_id"
    }
}
