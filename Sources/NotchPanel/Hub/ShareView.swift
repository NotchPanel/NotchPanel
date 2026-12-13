import AppKit
import SwiftUI

@available(macOS 14.2, *)
struct ShareView: View {
    @ObservedObject private var hub = LocalHub.shared
    @ObservedObject private var cloud = CloudShare.shared
    @ObservedObject private var tray = FileTrayStore.shared
    @State private var copiedID: String?
    @State private var password = ""
    @State private var selectedID: String?
    @State private var mode: ShareMode = .worldwide

    private enum ShareMode: String, CaseIterable {
        case worldwide = "Worldwide"
        case lan = "Wi‑Fi"
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            modePicker
            if mode == .worldwide {
                passwordRow
            }
            if tray.items.isEmpty && cloud.links.isEmpty && hub.shareLinks.isEmpty {
                empty
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(tray.items) { item in
                            trayShareRow(item)
                        }
                        if mode == .worldwide, !cloud.links.isEmpty {
                            sectionLabel("Cloud links")
                            ForEach(cloud.links, id: \.id) { link in
                                cloudLinkRow(link)
                            }
                        }
                        if mode == .lan, !hub.shareLinks.isEmpty {
                            sectionLabel("Wi‑Fi links")
                            ForEach(hub.shareLinks) { link in
                                activeLinkRow(link)
                            }
                        }
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollContentBackground(.hidden)
                .frame(maxHeight: .infinity)
            }
            if let error = cloud.lastError ?? hub.lastError, mode == .worldwide || mode == .lan {
                Text(error)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, NotchMetrics.contentInset)
                    .padding(.bottom, 8)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear { hub.start() }
    }

    private var header: some View {
        HStack {
            Text("Share")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.primary)
            Spacer(minLength: 8)
            if cloud.busy {
                ProgressView()
                    .controlSize(.small)
            } else {
                Text(mode == .lan ? (hub.isRunning ? "LAN on" : "Starting…") : "R2 cloud")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, NotchMetrics.contentInset)
        .frame(height: NotchMetrics.moduleHeader)
    }

    private var modePicker: some View {
        HStack(spacing: 0) {
            ForEach(ShareMode.allCases, id: \.self) { item in
                let on = mode == item
                Button {
                    mode = item
                } label: {
                    Text(item.rawValue)
                        .font(.system(size: 11, weight: on ? .semibold : .medium))
                        .foregroundStyle(on ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, NotchMetrics.contentInset)
        .padding(.bottom, 4)
    }

    private var passwordRow: some View {
        HStack(spacing: 8) {
            SecureField("Password for link", text: $password)
                .textFieldStyle(.roundedBorder)
                .controlSize(.small)
                .font(.system(size: 12))
        }
        .padding(.horizontal, NotchMetrics.contentInset)
        .padding(.bottom, 8)
    }

    private var empty: some View {
        VStack(spacing: 6) {
            Image(systemName: "link")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.tertiary)
            Text("No files to share")
                .font(.system(size: 13, weight: .medium))
            Text(
                mode == .worldwide
                    ? "Drop files in Files, set a password, then send a worldwide link."
                    : "Drop files in Files, then create a Wi‑Fi link for devices on your network."
            )
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, NotchMetrics.contentInset)
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, NotchMetrics.contentInset)
            .padding(.top, 8)
            .padding(.bottom, 4)
    }

    private func trayShareRow(_ item: TrayFile) -> some View {
        HStack(spacing: 10) {
            Image(nsImage: tray.preview(for: item))
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: 40, height: 40)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            Text(item.displayName)
                .font(.system(size: 13, weight: .medium))
                .lineLimit(1)
            Spacer(minLength: 4)
            Button(mode == .worldwide ? "Send" : "Link") {
                Task { await share(item) }
            }
            .buttonStyle(.plain)
            .font(.system(size: 11, weight: .semibold))
            .disabled(cloud.busy || (mode == .worldwide && password.count < 4))
        }
        .padding(.horizontal, NotchMetrics.contentInset)
        .frame(height: NotchMetrics.row)
    }

    private func cloudLinkRow(_ link: CloudShareResult) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "globe")
                .foregroundStyle(.secondary)
                .frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 4) {
                Text(link.fileName)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                Text(copiedID == link.id ? "Copied" : link.url.absoluteString)
                    .font(.system(size: 10).monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            Button("Copy") {
                cloud.copy(link)
                flash(link.id)
            }
            .buttonStyle(.plain)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.secondary)
        }
        .padding(.horizontal, NotchMetrics.contentInset)
        .frame(height: NotchMetrics.row)
    }

    private func activeLinkRow(_ link: LocalHub.ShareLink) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "link")
                .foregroundStyle(.secondary)
                .frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 4) {
                Text(link.fileName)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                Text(copiedID == link.id ? "Copied" : link.url.absoluteString)
                    .font(.system(size: 10).monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            Button("Copy") {
                hub.copyShareURL(link)
                flash(link.id)
            }
            .buttonStyle(.plain)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.secondary)
            Button {
                hub.revokeShare(link.id)
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 22, height: 22)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, NotchMetrics.contentInset)
        .frame(height: NotchMetrics.row)
    }

    private func share(_ item: TrayFile) async {
        if mode == .lan {
            if let link = hub.share(fileURL: tray.fileURL(for: item), displayName: item.displayName) {
                hub.copyShareURL(link)
                flash(link.id)
            }
            return
        }
        if let result = await cloud.upload(fileURL: tray.fileURL(for: item), password: password, days: 7) {
            cloud.copy(result)
            flash(result.id)
            // Also copy a one-line hint with password for the sender’s clipboard convenience.
            let combined = "\(result.url.absoluteString)\nPassword: \(password)"
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(combined, forType: .string)
        }
    }

    private func flash(_ id: String) {
        copiedID = id
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            if copiedID == id { copiedID = nil }
        }
    }
}
