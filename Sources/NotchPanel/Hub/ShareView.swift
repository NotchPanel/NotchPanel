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
    @State private var mode: ShareMode = .worldwide
    @State private var dropTargeted = false

    private enum ShareMode: String, CaseIterable {
        case worldwide = "Worldwide"
        case lan = "Wi‑Fi"

        var symbol: String {
            switch self {
            case .worldwide: return "globe"
            case .lan: return "wifi"
            }
        }
    }

    private var hasItems: Bool {
        !tray.items.isEmpty || !cloud.links.isEmpty || !hub.shareLinks.isEmpty
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            modePicker
                .padding(.top, 4)
                .padding(.bottom, 10)

            if mode == .worldwide {
                storageCard
                    .padding(.bottom, 10)
                optionsCard
                    .padding(.bottom, 10)
            }

            Group {
                if !hasItems {
                    emptyDrop
                } else {
                    ScrollView {
                        LazyVStack(spacing: 6) {
                            ForEach(tray.items) { item in
                                trayShareRow(item)
                            }
                            if mode == .worldwide, !cloud.links.isEmpty {
                                sectionLabel("Active links")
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
                        .padding(.horizontal, NotchMetrics.contentInset)
                        .padding(.bottom, 16)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .scrollContentBackground(.hidden)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

            if let error = cloud.lastError ?? hub.lastError {
                Text(error)
                    .font(.system(size: 11))
                    .foregroundStyle(.orange.opacity(0.9))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, NotchMetrics.contentInset)
                    .padding(.bottom, 8)
            }
        }
        .padding(.top, 2)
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
    }

    // MARK: - Header / mode

    private var header: some View {
        HStack(alignment: .center, spacing: 8) {
            Text("Share")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.primary)
            Spacer(minLength: 8)
            if cloud.busy {
                ProgressView()
                    .controlSize(.small)
            } else if mode == .lan {
                HStack(spacing: 6) {
                    Circle()
                        .fill(hub.isRunning ? Color.green : Color.secondary)
                        .frame(width: 6, height: 6)
                    Text(hub.isRunning ? "LAN on" : "Starting…")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                }
            } else {
                Text(LicenseCenter.isLicensed ? "2 GB · Paid" : "10 MB · Free")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, NotchMetrics.contentInset)
        .frame(height: 28, alignment: .center)
    }

    private var modePicker: some View {
        HStack(spacing: 3) {
            ForEach(ShareMode.allCases, id: \.self) { item in
                let on = mode == item
                Button {
                    mode = item
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: item.symbol)
                            .font(.system(size: 11, weight: on ? .semibold : .regular))
                        Text(item.rawValue)
                            .font(.system(size: 12, weight: on ? .semibold : .medium))
                    }
                    .foregroundStyle(Color.white.opacity(on ? 0.95 : 0.55))
                    .frame(maxWidth: .infinity, minHeight: 30)
                    .contentShape(Capsule(style: .continuous))
                    .background {
                        Capsule(style: .continuous)
                            // Keep a tiny fill when off so the whole capsule stays hit-testable.
                            .fill(Color.white.opacity(on ? 0.14 : 0.001))
                    }
                }
                .buttonStyle(.plain)
                .animation(.spring(response: 0.28, dampingFraction: 0.78), value: on)
            }
        }
        .padding(3)
        .background(Capsule(style: .continuous).fill(Color.white.opacity(0.07)))
        .padding(.horizontal, NotchMetrics.contentInset)
    }

    // MARK: - Worldwide chrome

    private var storageCard: some View {
        let used = cloud.usedBytes
        let pool = cloud.poolBytes
        let fraction = pool > 0 ? min(1, Double(used) / Double(pool)) : 0
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("STORAGE")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(0.8)
                    .foregroundStyle(.tertiary)
                Spacer(minLength: 8)
                Text(cloud.usageLine)
                    .font(.system(size: 11, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.1))
                    Capsule()
                        .fill(Color.white.opacity(0.85))
                        .frame(width: max(fraction > 0 ? 6 : 0, geo.size.width * fraction))
                }
            }
            .frame(height: 4)
            if !LicenseCenter.isLicensed {
                Text("License unlocks 2 GB worldwide storage.")
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.white.opacity(0.06))
        )
        .padding(.horizontal, NotchMetrics.contentInset)
    }

    private var optionsCard: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 16)
                Group {
                    if showPassword {
                        TextField("Password for link (min 4)", text: $password)
                    } else {
                        SecureField("Password for link (min 4)", text: $password)
                    }
                }
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                Button {
                    showPassword.toggle()
                } label: {
                    Image(systemName: showPassword ? "eye.slash" : "eye")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 18)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(showPassword ? "Hide password" : "Show password")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)

            Rectangle()
                .fill(Color.white.opacity(0.06))
                .frame(height: 1)
                .padding(.leading, 38)

            HStack(spacing: 10) {
                Image(systemName: "envelope")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 16)
                TextField("Emails to notify (optional)", text: $emails)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
        }
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.white.opacity(0.06))
        )
        .padding(.horizontal, NotchMetrics.contentInset)
    }

    // MARK: - Empty / rows

    private var emptyDrop: some View {
        VStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color.white.opacity(dropTargeted ? 0.1 : 0.05))
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(
                        Color.white.opacity(dropTargeted ? 0.45 : 0.14),
                        style: StrokeStyle(lineWidth: dropTargeted ? 1.5 : 1, dash: dropTargeted ? [] : [5, 4])
                    )
                VStack(spacing: 8) {
                    Image(systemName: dropTargeted ? "tray.and.arrow.down.fill" : "arrow.down.doc")
                        .font(.system(size: 22, weight: .medium))
                        .foregroundStyle(dropTargeted ? Color.white.opacity(0.9) : Color.white.opacity(0.45))
                        .symbolRenderingMode(.hierarchical)
                    Text(dropTargeted ? "Drop to add" : "Drop files to share")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.primary)
                    Text(
                        mode == .worldwide
                            ? (LicenseCenter.isLicensed
                                ? "Links work worldwide. Optional password and email notify below."
                                : "Free worldwide Share is \(CloudShare.formatBytes(LicenseCenter.freeSharePoolBytes)); a license unlocks 2 GB.")
                            : "Create a Wi‑Fi link for devices on your network."
                    )
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 12)
                }
                .padding(.vertical, 18)
            }
            .frame(maxWidth: .infinity)
            .frame(minHeight: 132)
            .padding(.horizontal, NotchMetrics.contentInset)
            .padding(.bottom, 18)
            .animation(.easeOut(duration: 0.15), value: dropTargeted)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .contentShape(Rectangle())
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.system(size: 10, weight: .semibold))
            .tracking(0.8)
            .foregroundStyle(.tertiary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 6)
            .padding(.bottom, 2)
    }

    private func trayShareRow(_ item: TrayFile) -> some View {
        let hasCloud = mode == .worldwide && !cloud.links(forTrayItem: item).isEmpty
        let canSend = !(cloud.busy || (mode == .worldwide && password.count < 4))
        return HStack(spacing: 12) {
            Image(nsImage: tray.preview(for: item))
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: 36, height: 36)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(item.displayName)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                Text(hasCloud ? "Shared worldwide" : "Ready to share")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            Button {
                Task { await share(item) }
            } label: {
                Text(mode == .worldwide ? "Send" : "Link")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(canSend ? Color.primary : Color.secondary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(Capsule(style: .continuous).fill(Color.white.opacity(canSend ? 0.14 : 0.06)))
            }
            .buttonStyle(.plain)
            .disabled(!canSend)
            Button {
                Task { await deleteTrayItem(item) }
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(cloud.busy)
            .help(
                mode == .worldwide
                    ? "Remove from tray and delete any worldwide share from cloud storage"
                    : "Remove from tray"
            )
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.white.opacity(0.05))
        )
        .contextMenu {
            Button(mode == .worldwide ? "Send" : "Link") {
                Task { await share(item) }
            }
            .disabled(!canSend)
            Button("Delete", role: .destructive) {
                Task { await deleteTrayItem(item) }
            }
        }
    }

    private func cloudLinkRow(_ link: CloudShareResult) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "link")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 2) {
                Text(link.fileName)
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
                Text(copiedID == link.id ? "Copied" : link.url.absoluteString)
                    .font(.system(size: 10).monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 4)
            capsuleButton(copiedID == link.id ? "Copied" : "Copy") {
                cloud.copy(link)
                flash(link.id)
            }
            .disabled(cloud.busy)
            Button {
                Task { await cloud.delete(link) }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Delete link and remove the file from cloud storage")
            .disabled(cloud.busy)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.white.opacity(0.05))
        )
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
            Image(systemName: "wifi")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 2) {
                Text(link.fileName)
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
                Text(copiedID == link.id ? "Copied" : link.url.absoluteString)
                    .font(.system(size: 10).monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 4)
            capsuleButton(copiedID == link.id ? "Copied" : "Copy") {
                hub.copyShareURL(link)
                flash(link.id)
            }
            Button {
                hub.revokeShare(link.id)
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.white.opacity(0.05))
        )
    }

    private func capsuleButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.primary)
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(Capsule(style: .continuous).fill(Color.white.opacity(0.12)))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Actions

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
