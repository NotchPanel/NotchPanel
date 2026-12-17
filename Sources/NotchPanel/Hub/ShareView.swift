import AppKit
import SwiftUI
import UniformTypeIdentifiers

@available(macOS 14.2, *)
struct ShareView: View {
    @ObservedObject private var hub = LocalHub.shared
    @ObservedObject private var cloud = CloudShare.shared
    @ObservedObject private var tray = FileTrayStore.shared
    @State private var copiedID: String?
    @State private var password = ""
    @State private var showPassword = false
    @State private var emails = ""
    @State private var selectedID: String?
    @State private var mode: ShareMode = .worldwide
    @State private var dropTargeted = false

    private enum ShareMode: String, CaseIterable {
        case worldwide = "Worldwide"
        case lan = "Wi‑Fi"
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            modePicker
            if mode == .worldwide {
                storageRow
                passwordRow
                emailsRow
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
        .onAppear {
            hub.start()
            tray.start()
            cloud.start()
        }
        .onDrop(of: [.fileURL], isTargeted: $dropTargeted) { providers in
            tray.ingestProviders(providers)
        }
        .onChange(of: dropTargeted) { _, targeted in
            if targeted { IslandChrome.shared.fileDragActive = true }
        }
        .overlay {
            if dropTargeted {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.35), style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                    .padding(.horizontal, NotchMetrics.contentInset)
                    .padding(.vertical, 8)
                    .allowsHitTesting(false)
            }
        }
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
            } else if mode == .lan {
                Text(hub.isRunning ? "LAN on" : "Starting…")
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

    private var storageRow: some View {
        let used = cloud.usedBytes
        let pool = cloud.poolBytes
        let fraction = pool > 0 ? min(1, Double(used) / Double(pool)) : 0
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Worldwide storage")
                    .font(.system(size: 11, weight: .medium))
                Spacer(minLength: 8)
                Text(cloud.usageLine)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.primary.opacity(0.08))
                    Capsule()
                        .fill(Color.accentColor.opacity(0.85))
                        .frame(width: max(4, geo.size.width * fraction))
                }
            }
            .frame(height: 4)
            if !LicenseCenter.isLicensed {
                Text("Buy a license for 2 GB and no per-file cap beyond that pool.")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, NotchMetrics.contentInset)
        .padding(.bottom, 8)
    }

    private var passwordRow: some View {
        HStack(spacing: 8) {
            Group {
                if showPassword {
                    TextField("Password for link", text: $password)
                } else {
                    SecureField("Password for link", text: $password)
                }
            }
            .textFieldStyle(.roundedBorder)
            .controlSize(.small)
            .font(.system(size: 12))

            Button {
                showPassword.toggle()
            } label: {
                Image(systemName: showPassword ? "eye.slash" : "eye")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(showPassword ? "Hide password" : "Show password")
        }
        .padding(.horizontal, NotchMetrics.contentInset)
        .padding(.bottom, 6)
    }

    private var emailsRow: some View {
        TextField("Emails to notify (optional)", text: $emails)
            .textFieldStyle(.roundedBorder)
            .controlSize(.small)
            .font(.system(size: 12))
            .padding(.horizontal, NotchMetrics.contentInset)
            .padding(.bottom, 8)
    }

    private var empty: some View {
        VStack(spacing: 6) {
            Image(systemName: dropTargeted ? "tray.and.arrow.down" : "link")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.tertiary)
            Text(dropTargeted ? "Drop to share" : "No files to share")
                .font(.system(size: 13, weight: .medium))
            Text(
                mode == .worldwide
                    ? "Drop files here. Free worldwide Share is \(CloudShare.formatBytes(LicenseCenter.freeSharePoolBytes)); a license unlocks 2 GB."
                    : "Drop files here, then create a Wi‑Fi link for devices on your network."
            )
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, NotchMetrics.contentInset)
        .contentShape(Rectangle())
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
        let hasCloud = mode == .worldwide && !cloud.links(forTrayItem: item).isEmpty
        return HStack(spacing: 10) {
            Image(nsImage: tray.preview(for: item))
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: 40, height: 40)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(item.displayName)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                if hasCloud {
                    Text("Shared worldwide")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 4)
            Button(mode == .worldwide ? "Send" : "Link") {
                Task { await share(item) }
            }
            .buttonStyle(.plain)
            .font(.system(size: 11, weight: .semibold))
            .disabled(cloud.busy || (mode == .worldwide && password.count < 4))
            Button("Delete") {
                Task { await deleteTrayItem(item) }
            }
            .buttonStyle(.plain)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.secondary)
            .disabled(cloud.busy)
            .help(
                mode == .worldwide
                    ? "Remove from tray and delete any worldwide share from cloud storage"
                    : "Remove from tray"
            )
        }
        .padding(.horizontal, NotchMetrics.contentInset)
        .frame(height: NotchMetrics.row)
        .contextMenu {
            Button(mode == .worldwide ? "Send" : "Link") {
                Task { await share(item) }
            }
            .disabled(cloud.busy || (mode == .worldwide && password.count < 4))
            Button("Delete", role: .destructive) {
                Task { await deleteTrayItem(item) }
            }
        }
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
            .disabled(cloud.busy)
            Button("Delete") {
                Task { await cloud.delete(link) }
            }
            .buttonStyle(.plain)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.secondary)
            .help("Delete link and remove the file from cloud storage")
            .disabled(cloud.busy)
        }
        .padding(.horizontal, NotchMetrics.contentInset)
        .frame(height: NotchMetrics.row)
        .contextMenu {
            Button("Copy link") {
                cloud.copy(link)
                flash(link.id)
            }
            Button("Delete", role: .destructive) {
                Task { await cloud.delete(link) }
            }
        }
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
        if let result = await cloud.upload(
            fileURL: tray.fileURL(for: item),
            password: password,
            days: 7,
            emails: emails,
            trayItemID: item.id
        ) {
            cloud.copy(result)
            flash(result.id)
            var combined = "\(result.url.absoluteString)\nPassword: \(password)"
            if !result.emailed.isEmpty {
                combined += "\nEmailed: \(result.emailed.joined(separator: ", "))"
            }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(combined, forType: .string)
        }
    }

    private func deleteTrayItem(_ item: TrayFile) async {
        if mode == .worldwide {
            await cloud.deleteLinks(forTrayItem: item)
        }
        if mode == .lan {
            for link in hub.shareLinks where link.fileName == item.displayName {
                hub.revokeShare(link.id)
            }
        }
        tray.remove(item.id)
    }

    private func flash(_ id: String) {
        copiedID = id
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            if copiedID == id { copiedID = nil }
        }
    }
}
