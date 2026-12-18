import AppKit
import SwiftUI

/// License, help, links and Quit in one tab, so the shelf has no footer toolbar.
@available(macOS 14.2, *)
struct MoreView: View {
    @ObservedObject private var licenses = LicenseCenter.shared
    @State private var licenseEntry = ""
    @State private var licenseBusy = false

    private struct LinkItem: Identifiable {
        let symbol: String
        let title: String
        let url: String
        var id: String { title }
    }

    private static let links: [LinkItem] = [
        LinkItem(symbol: "globe", title: "Website", url: "https://notchpanel.com"),
        LinkItem(symbol: "questionmark.circle", title: "Help Center", url: "https://notchpanel.com/help"),
        LinkItem(symbol: "envelope", title: "Support", url: "mailto:support@notchpanel.com"),
        LinkItem(symbol: "hand.raised", title: "Privacy", url: "https://notchpanel.com/legal/privacy"),
        LinkItem(symbol: "doc.text", title: "Terms", url: "https://notchpanel.com/legal/terms"),
        LinkItem(symbol: "checkmark.shield", title: "Security", url: "https://notchpanel.com/security"),
        LinkItem(symbol: "exclamationmark.bubble", title: "Report", url: "https://notchpanel.com/report"),
    ]

    private static let tips: [(String, String)] = [
        ("slider.horizontal.3", "Drag a slider to set an app’s volume. Double-click the percentage to reset it."),
        ("waveform", "macOS asks for System Audio Recording once. Audio stays on this Mac."),
        ("icloud", "Clipboard and files stay local. Worldwide Share uses cloud storage: 10 MB free, 2 GB licensed."),
        ("cursorarrow.click", "Right-click the notch ear for Glass or Solid, and Open at Login."),
    ]

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    header
                    HStack(alignment: .top, spacing: 28) {
                        licenseColumn
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                        helpColumn
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                    }
                    linksRow
                }
                .padding(.horizontal, NotchMetrics.contentInset)
                .padding(.top, 6)
                .padding(.bottom, 8)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollContentBackground(.hidden)
            .frame(maxHeight: .infinity)

            // Keep Quit above the shelf’s bottom corner mask (not inside the scroll).
            bottomRow
                .padding(.horizontal, NotchMetrics.contentInset)
                .padding(.top, 4)
                .padding(.bottom, 18)
        }
        .task { await licenses.refresh() }
    }

    // MARK: Sections

    private var header: some View {
        HStack(alignment: .center, spacing: 8) {
            Text("NotchPanel")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.primary)
            if !version.isEmpty {
                Text(version)
                    .font(.system(size: 11, weight: .medium).monospacedDigit())
                    .foregroundStyle(.tertiary)
            }
            Spacer(minLength: 8)
            HStack(spacing: 6) {
                Circle()
                    .fill(licenses.hasKey ? Color.green : Color.orange)
                    .frame(width: 6, height: 6)
                Text(licenses.statusLine)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }

    private var licenseColumn: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionLabel("License")
            activationControls
            Text("One purchase covers up to three Macs.")
                .font(.system(size: 11))
                .foregroundStyle(.tertiary)
            Button {
                // Manage → Polar customer portal. Buy → checkout (landing #license is empty).
                let url = licenses.hasKey
                    ? "https://polar.sh/causq/portal"
                    : "https://buy.polar.sh/polar_cl_wA4HPvbp23HP83EzhjWAZaiet5o5WvTCyLLWj2Q6LnB"
                NSWorkspace.shared.open(URL(string: url)!)
            } label: {
                HStack(spacing: 4) {
                    Text(licenses.hasKey ? "Manage license" : "Get a license")
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 9, weight: .semibold))
                }
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.primary)
            }
            .buttonStyle(.plain)
        }
    }

    private var helpColumn: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionLabel("Tips")
            ForEach(Self.tips, id: \.0) { symbol, text in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: symbol)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.tertiary)
                        .frame(width: 14)
                    Text(text)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Button {
                OnboardingStore.shared.replayTour()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 10, weight: .semibold))
                    Text("Replay tour")
                        .font(.system(size: 11, weight: .semibold))
                }
                .foregroundStyle(.primary)
                .padding(.horizontal, 10)
                .frame(height: 26)
                .background(Capsule(style: .continuous).fill(Color.white.opacity(0.12)))
                .contentShape(Capsule(style: .continuous))
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
            .help("Walk through each NotchPanel tab again")
        }
    }

    private var linksRow: some View {
        HStack(spacing: 0) {
            ForEach(Self.links) { item in
                LinkTile(symbol: item.symbol, title: item.title, url: item.url)
            }
        }
    }

    private var bottomRow: some View {
        HStack(spacing: 10) {
            Text("Audio, clipboard and files never leave this Mac unless you share them.")
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Button { NSApp.terminate(nil) } label: {
                HStack(spacing: 5) {
                    Image(systemName: "power")
                        .font(.system(size: 10, weight: .semibold))
                    Text("Quit")
                        .font(.system(size: 11, weight: .semibold))
                }
                .foregroundStyle(.primary)
                .padding(.horizontal, 12)
                .frame(height: 26)
                .background(Capsule(style: .continuous).fill(Color.white.opacity(0.12)))
                .contentShape(Capsule(style: .continuous))
            }
            .buttonStyle(.plain)
            .help("Quit NotchPanel")
        }
    }

    // MARK: Pieces

    private func sectionLabel(_ title: String) -> some View {
        Text(title.uppercased())
            .font(.system(size: 10, weight: .semibold))
            .tracking(0.8)
            .foregroundStyle(.tertiary)
    }

    @ViewBuilder
    private var activationControls: some View {
        if licenses.hasKey {
            HStack(spacing: 8) {
                Image(systemName: "key.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
                Text(licenses.maskedKey)
                    .font(.system(size: 12, weight: .medium).monospaced())
                    .foregroundStyle(.primary)
                Spacer(minLength: 8)
                Button("Remove") { run { await licenses.deactivate() } }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(licenseBusy)
            }
        } else {
            HStack(spacing: 8) {
                TextField("License key", text: $licenseEntry)
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.small)
                Button("Activate") {
                    let key = licenseEntry
                    run {
                        await licenses.activate(key)
                        if licenses.hasKey { licenseEntry = "" }
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(licenseBusy || licenseEntry.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        if showsNote {
            Text(licenses.note)
                .font(.system(size: 10))
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Trial and licensed lines already show in the header. Repeat the note only when it is an error.
    private var showsNote: Bool {
        let note = licenses.note
        return !(note.isEmpty || note == "Licensed." || note.hasPrefix("Free trial") || note.hasPrefix("Trial ended"))
    }

    private func run(_ work: @escaping () async -> Void) {
        guard !licenseBusy else { return }
        licenseBusy = true
        Task {
            await work()
            licenseBusy = false
        }
    }
}

/// Icon over label. Lights up on hover, no resting box.
@available(macOS 14.2, *)
private struct LinkTile: View {
    let symbol: String
    let title: String
    let url: String
    @State private var hovering = false

    var body: some View {
        Button {
            if let target = URL(string: url) { NSWorkspace.shared.open(target) }
        } label: {
            VStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.system(size: 15, weight: .regular))
                Text(title)
                    .font(.system(size: 10, weight: .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(hovering ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.white.opacity(hovering ? 0.08 : 0))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.12), value: hovering)
        .help(title)
    }
}
