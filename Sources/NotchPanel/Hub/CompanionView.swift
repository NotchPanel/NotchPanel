import SwiftUI

@available(macOS 14.2, *)
struct CompanionView: View {
    @ObservedObject private var hub = LocalHub.shared
    @State private var copied = false

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text("Companion")
                    .font(.system(size: 13, weight: .medium))
                Spacer()
                Text(hub.isRunning ? "Live on LAN" : "Starting…")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, NotchMetrics.contentInset)
            .frame(height: NotchMetrics.moduleHeader)

            if let url = hub.companionURL, let image = QRCode.image(from: url.absoluteString, extent: 140) {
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
                        Image(systemName: "qrcode")
                            .foregroundStyle(.secondary)
                    }
            }

            Text("Scan with your phone on the same Wi‑Fi.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, NotchMetrics.contentInset)

            if let url = hub.companionURL {
                Text(url.absoluteString)
                    .font(.system(size: 10).monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, NotchMetrics.contentInset)
            }

            Button(copied ? "Copied" : "Copy link") {
                hub.copyCompanionURL()
                copied = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { copied = false }
            }
            .buttonStyle(.plain)
            .font(.system(size: 12, weight: .semibold))

            Text("Free local companion — no App Store app required. Controls volume only on this Mac.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, NotchMetrics.contentInset)

            if let error = hub.lastError {
                Text(error)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, NotchMetrics.contentInset)
            }

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear { hub.start() }
    }
}
