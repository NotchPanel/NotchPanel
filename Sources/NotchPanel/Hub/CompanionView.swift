import AppKit
import SwiftUI

@available(macOS 14.2, *)
struct CompanionView: View {
    @ObservedObject private var hub = LocalHub.shared
    @ObservedObject private var relay = CompanionRelay.shared
    @State private var copied = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Companion")
                    .font(.system(size: 13, weight: .medium))
                Spacer()
                Text(statusLabel)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, NotchMetrics.contentInset)
            .frame(height: NotchMetrics.moduleHeader)

            ScrollView {
                VStack(spacing: 12) {
                    if let url = relay.publicURL, let image = QRCode.image(from: url.absoluteString, extent: 140) {
                        Image(nsImage: image)
                            .interpolation(.none)
                            .resizable()
                            .frame(width: 120, height: 120)
                            .padding(8)
                            .background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    } else {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color.primary.opacity(0.06))
                            .frame(width: 120, height: 120)
                            .overlay {
                                if relay.publicURL == nil {
                                    ProgressView()
                                        .controlSize(.small)
                                } else {
                                    Image(systemName: "qrcode")
                                        .foregroundStyle(.secondary)
                                }
                            }
                    }

                    Text("Scan with your phone — works on any network.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, NotchMetrics.contentInset)

                    if let url = relay.publicURL {
                        Text(url.absoluteString)
                            .font(.system(size: 10).monospaced())
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .multilineTextAlignment(.center)
                            .textSelection(.enabled)
                            .padding(.horizontal, NotchMetrics.contentInset)
                    }

                    Button(copied ? "Copied" : "Copy link") {
                        if let url = relay.publicURL {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(url.absoluteString, forType: .string)
                            copied = true
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { copied = false }
                        }
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .semibold))
                    .disabled(relay.publicURL == nil)

                    if let lan = hub.companionURL {
                        Text("Same Wi‑Fi: \(lan.absoluteString)")
                            .font(.system(size: 10).monospaced())
                            .foregroundStyle(.tertiary)
                            .lineLimit(2)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, NotchMetrics.contentInset)
                    }

                    Text("Volume controls stay on this Mac. Leave Companion open while you use the phone.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, NotchMetrics.contentInset)

                    if let error = relay.lastError ?? hub.lastError {
                        Text(error)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, NotchMetrics.contentInset)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.bottom, 8)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollContentBackground(.hidden)
            .frame(maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear {
            hub.start()
            relay.start()
        }
    }

    private var statusLabel: String {
        if relay.isLive { return "Live worldwide" }
        if relay.lastError != nil { return "Offline" }
        return "Starting…"
    }
}
