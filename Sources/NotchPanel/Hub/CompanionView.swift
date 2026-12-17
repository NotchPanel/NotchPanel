import AppKit
import SwiftUI

@available(macOS 14.2, *)
struct CompanionView: View {
    @ObservedObject private var hub = LocalHub.shared
    @ObservedObject private var relay = CompanionRelay.shared
    @State private var copied = false

    var body: some View {
        VStack(spacing: 12) {
            header
            qrBlock
            linkBlock
            footerNote
            if let error = relay.lastError ?? hub.lastError {
                Text(error)
                    .font(.system(size: 11))
                    .foregroundStyle(.orange.opacity(0.9))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, NotchMetrics.contentInset)
            }
        }
        .padding(.top, 2)
        // Keep the last lines above the shelf’s bottom corner radius.
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear {
            hub.start()
            relay.start()
        }
    }

    // MARK: - Sections

    private var header: some View {
        HStack(alignment: .center, spacing: 8) {
            Text("Companion")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.primary)
            Spacer(minLength: 8)
            HStack(spacing: 6) {
                Circle()
                    .fill(statusColor)
                    .frame(width: 6, height: 6)
                Text(statusLabel)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, NotchMetrics.contentInset)
        .frame(height: 24, alignment: .center)
    }

    private var qrBlock: some View {
        VStack(spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.white)
                    .frame(width: 132, height: 132)
                    .shadow(color: .black.opacity(0.25), radius: 8, y: 3)

                if let url = relay.publicURL, let image = QRCode.image(from: url.absoluteString, extent: 148) {
                    Image(nsImage: image)
                        .interpolation(.none)
                        .resizable()
                        .frame(width: 114, height: 114)
                } else if relay.publicURL == nil {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Image(systemName: "qrcode")
                        .font(.system(size: 28, weight: .regular))
                        .foregroundStyle(.secondary)
                }
            }

            Text("Scan with your phone")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.primary)
            Text("Works on any network — no same Wi‑Fi needed.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, NotchMetrics.contentInset)
    }

    private var linkBlock: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "link")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 18)
                Text(relay.publicURL?.absoluteString ?? "Starting relay…")
                    .font(.system(size: 11).monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
                Spacer(minLength: 4)
                Button(action: copyPublicLink) {
                    Text(copied ? "Copied" : "Copy")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(Capsule(style: .continuous).fill(Color.white.opacity(0.12)))
                }
                .buttonStyle(.plain)
                .disabled(relay.publicURL == nil)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.white.opacity(0.06))
            )

            if let lan = hub.companionURL {
                HStack(spacing: 8) {
                    Image(systemName: "wifi")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.tertiary)
                        .frame(width: 18)
                    Text("Same Wi‑Fi")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.tertiary)
                    Text(lan.absoluteString)
                        .font(.system(size: 10).monospaced())
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                    Spacer(minLength: 0)
                    Button {
                        hub.copyCompanionURL()
                    } label: {
                        Image(systemName: "doc.on.doc")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.tertiary)
                            .frame(width: 22, height: 18)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Copy LAN link")
                }
                .padding(.horizontal, 4)
            }
        }
        .padding(.horizontal, NotchMetrics.contentInset)
    }

    private var footerNote: some View {
        Text("Volume stays on this Mac. Leave this tab open while you use the phone.")
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, NotchMetrics.contentInset)
            .padding(.top, 2)
    }

    // MARK: - Actions / status

    private func copyPublicLink() {
        guard let url = relay.publicURL else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(url.absoluteString, forType: .string)
        copied = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { copied = false }
    }

    private var statusLabel: String {
        if relay.isLive { return "Live worldwide" }
        if relay.lastError != nil { return "Offline" }
        return "Starting…"
    }

    private var statusColor: Color {
        if relay.isLive { return .green }
        if relay.lastError != nil { return .orange }
        return .secondary
    }
}
