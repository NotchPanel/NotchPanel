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

    /// Tray files with no worldwide link yet.
    private var readyToSend: [TrayFile] {
        tray.items.filter { cloud.links(forTrayItem: $0).isEmpty }
    }

    /// Worldwide Send requires a password of at least 4 characters.
    private var passwordReady: Bool { password.count >= 4 }

    /// Nudge the password field when files are queued but Send is locked.
    private var highlightPassword: Bool {
        mode == .worldwide && !readyToSend.isEmpty && !passwordReady
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            modePicker
                .padding(.top, 4)
                .padding(.bottom, 8)

            Group {
                if mode == .worldwide {
                    worldwideSplit
                } else {
                    lanColumn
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

    // MARK: - Worldwide split

    /// Left: storage, options, drop. Right: queue + sent links.
    private var worldwideSplit: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(spacing: 10) {
                storageCard
                optionsCard
                dropPanel
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .top)

            VStack(spacing: 0) {
                filesPanel
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .padding(.horizontal, NotchMetrics.contentInset)
        .padding(.bottom, 10)
    }

    private var dropPanel: some View {
        VStack(spacing: 6) {
            Image(systemName: dropTargeted ? "tray.and.arrow.down.fill" : "arrow.down.doc")
                .font(.system(size: 20, weight: .regular))
                .foregroundStyle(dropTargeted ? Color.accentColor : Color.secondary)
                .symbolRenderingMode(.hierarchical)
            Text(dropTargeted ? "Drop to add" : "Drop files")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.primary)
            Text(
                LicenseCenter.isLicensed
                    ? "Then tap Send on the right."
                    : "Free pool \(CloudShare.formatBytes(LicenseCenter.freeSharePoolBytes))."
            )
            .font(.system(size: 11))
            .foregroundStyle(.tertiary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 18)
        .padding(.horizontal, 12)
        .background {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.primary.opacity(dropTargeted ? 0.1 : 0.05))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(
                            dropTargeted ? Color.accentColor.opacity(0.55) : Color.primary.opacity(0.12),
                            style: StrokeStyle(lineWidth: 1, dash: dropTargeted ? [] : [5, 4])
                        )
                )
        }
        .animation(.easeOut(duration: 0.15), value: dropTargeted)
        .contentShape(Rectangle())
    }

    private var filesPanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader("Ready to send", count: readyToSend.count)
            ScrollView {
                LazyVStack(spacing: 6) {
                    if readyToSend.isEmpty {
                        emptyFilesNote("Nothing queued — drop files on the left")
                    } else {
                        ForEach(readyToSend) { item in
                            trayShareRow(item, compact: true)
                        }
                    }

                    Rectangle()
                        .fill(Color.primary.opacity(0.06))
                        .frame(height: 1)
                        .padding(.vertical, 6)

                    sectionHeader("Sent", count: cloud.links.count)

                    if cloud.links.isEmpty {
                        emptyFilesNote("Sent links show up here")
                    } else {
                        ForEach(cloud.links, id: \.id) { link in
                            cloudLinkRow(link)
                        }
                    }
                }
                .padding(.bottom, NotchMetrics.scrollBottomInset)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollContentBackground(.hidden)
            .notchScrollBottomFade()
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.primary.opacity(0.06))
        }
    }

    private func sectionHeader(_ title: String, count: Int) -> some View {
        HStack(spacing: 6) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
            if count > 0 {
                Text("\(count)")
                    .font(.system(size: 10, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.tertiary)
            }
            Spacer(minLength: 0)
        }
    }

    private func emptyFilesNote(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11))
            .foregroundStyle(.tertiary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 8)
            .padding(.horizontal, 2)
    }

    // MARK: - Wi‑Fi (single column)

    private var lanColumn: some View {
        Group {
            if tray.items.isEmpty && hub.shareLinks.isEmpty {
                emptyDrop
            } else {
                ScrollView {
                    LazyVStack(spacing: 6) {
                        sectionHeader("Ready to share", count: tray.items.count)
                        if tray.items.isEmpty {
                            emptyFilesNote("Drop files to create a Wi‑Fi link")
                        } else {
                            ForEach(tray.items) { item in
                                trayShareRow(item, compact: false)
                            }
                        }
                        if !hub.shareLinks.isEmpty {
                            sectionHeader("Wi‑Fi links", count: hub.shareLinks.count)
                                .padding(.top, 6)
                            ForEach(hub.shareLinks) { link in
                                activeLinkRow(link)
                            }
                        }
                    }
                    .padding(.horizontal, NotchMetrics.contentInset)
                    .padding(.bottom, NotchMetrics.scrollBottomInset)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollContentBackground(.hidden)
                .notchScrollBottomFade()
            }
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
                    .foregroundStyle(on ? Color.primary : Color.secondary)
                    .frame(maxWidth: .infinity, minHeight: 30)
                    .contentShape(Capsule(style: .continuous))
                    .background {
                        Capsule(style: .continuous)
                            .fill(Color.primary.opacity(on ? 0.12 : 0.001))
                    }
                }
                .buttonStyle(.plain)
                .animation(.spring(response: 0.28, dampingFraction: 0.78), value: on)
            }
        }
        .padding(3)
        .background(Capsule(style: .continuous).fill(Color.primary.opacity(0.06)))
        .padding(.horizontal, NotchMetrics.contentInset)
    }

    // MARK: - Left chrome

    private var storageCard: some View {
        let used = cloud.usedBytes
        let pool = cloud.poolBytes
        let fraction = pool > 0 ? min(1, Double(used) / Double(pool)) : 0
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Storage")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 8)
                Text(cloud.usageLine)
                    .font(.system(size: 11, weight: .medium).monospacedDigit())
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.1))
                    Capsule()
                        .fill(Color.accentColor)
                        .frame(width: max(fraction > 0 ? 6 : 0, geo.size.width * fraction))
                }
            }
            .frame(height: 3)
            if !LicenseCenter.isLicensed {
                Text("A license unlocks 2 GB of worldwide storage.")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background { shareCardBackground(radius: 12) }
    }

    private var optionsCard: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(highlightPassword ? Color.accentColor : Color.secondary)
                    .frame(width: 16)
                Group {
                    if showPassword {
                        TextField("Password", text: $password)
                    } else {
                        SecureField("Password", text: $password)
                    }
                }
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                if passwordReady {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                        .transition(.scale.combined(with: .opacity))
                }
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
            .padding(.top, 10)
            .padding(.bottom, 4)

            // Apple-style caption under the field — explains why, not a raw rule.
            passwordCaption
                .padding(.leading, 38)
                .padding(.trailing, 12)
                .padding(.bottom, 10)

            Rectangle()
                .fill(Color.primary.opacity(0.06))
                .frame(height: 1)
                .padding(.leading, 38)

            HStack(spacing: 10) {
                Image(systemName: "envelope")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 16)
                TextField("Emails (optional)", text: $emails)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
        }
        .background {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.primary.opacity(0.06))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(
                            highlightPassword ? Color.accentColor.opacity(0.45) : Color.clear,
                            lineWidth: 1
                        )
                )
        }
        .animation(.easeOut(duration: 0.2), value: highlightPassword)
        .animation(.easeOut(duration: 0.15), value: passwordReady)
        .animation(.easeOut(duration: 0.15), value: password.count)
    }

    /// Footnote under Password — caption hierarchy like Apple Settings / forms.
    private var passwordCaption: some View {
        let count = password.count
        return Group {
            if passwordReady {
                Text("Recipients will need this password to open the link.")
                    .foregroundStyle(.tertiary)
            } else if highlightPassword {
                Text("Enter \(max(0, 4 - count)) more character\(4 - count == 1 ? "" : "s") to send.")
                    .foregroundStyle(Color.accentColor)
            } else if count > 0 {
                Text("\(count) of 4 characters")
                    .foregroundStyle(.tertiary)
                    .monospacedDigit()
            } else {
                Text("Recipients use this password to open the link.")
                    .foregroundStyle(.tertiary)
            }
        }
        .font(.system(size: 11))
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func shareCardBackground(radius: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(Color.primary.opacity(0.06))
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
                    Text("Create a Wi‑Fi link for devices on your network.")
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

    private func trayShareRow(_ item: TrayFile, compact: Bool) -> some View {
        let hasCloud = mode == .worldwide && !cloud.links(forTrayItem: item).isEmpty
        let needsPassword = mode == .worldwide && !passwordReady
        let canSend = !(cloud.busy || needsPassword)
        let thumb: CGFloat = compact ? 30 : 36
        let status: String = {
            if hasCloud { return "Shared worldwide" }
            if needsPassword { return "Add a password to send" }
            return "Ready to send"
        }()
        return HStack(spacing: compact ? 8 : 12) {
            Image(nsImage: tray.preview(for: item))
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: thumb, height: thumb)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(item.displayName)
                    .font(.system(size: compact ? 12 : 13, weight: .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(status)
                    .font(.system(size: 11))
                    .foregroundStyle(needsPassword && !hasCloud ? Color.accentColor : Color.secondary)
            }
            Spacer(minLength: 4)
            Button {
                Task { await share(item) }
            } label: {
                Group {
                    if needsPassword && !hasCloud {
                        Label("Send", systemImage: "lock.fill")
                    } else {
                        Text(mode == .worldwide ? "Send" : "Link")
                    }
                }
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(canSend ? Color.white : Color.secondary)
                .padding(.horizontal, compact ? 10 : 12)
                .padding(.vertical, 5)
                .background(
                    Capsule(style: .continuous)
                        .fill(canSend ? Color.accentColor : Color.primary.opacity(0.08))
                )
            }
            .buttonStyle(.plain)
            .disabled(!canSend)
            .help(
                needsPassword
                    ? "Enter a password of at least 4 characters on the left"
                    : (mode == .worldwide ? "Send worldwide link" : "Create Wi‑Fi link")
            )
            Button {
                Task { await deleteTrayItem(item) }
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.tertiary)
                    .frame(width: 22, height: 22)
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
        .padding(.horizontal, compact ? 8 : 10)
        .padding(.vertical, compact ? 6 : 8)
        .background {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(0.05))
        }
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
        let expires = link.expiresAt > Date()
            ? link.expiresAt.formatted(date: .abbreviated, time: .omitted)
            : "Expired"
        let title = Self.cleanShareFileName(link.fileName)
        return HStack(spacing: 8) {
            Image(systemName: "link")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 16)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(copiedID == link.id ? "Copied" : link.url.absoluteString)
                    .font(.system(size: 10).monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                HStack(spacing: 4) {
                    if link.size > 0 {
                        Text(CloudShare.formatBytes(link.size))
                    }
                    Text("·")
                    Text(expires)
                }
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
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
                    .foregroundStyle(.tertiary)
                    .frame(width: 20, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Delete link and remove the file from cloud storage")
            .disabled(cloud.busy)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .background {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(0.05))
        }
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

    /// Strip a leading UUID- prefix some uploads bake into the stored name.
    private static func cleanShareFileName(_ name: String) -> String {
        let pattern = #"^[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}-"#
        guard let range = name.range(of: pattern, options: .regularExpression) else { return name }
        let cleaned = String(name[range.upperBound...])
        return cleaned.isEmpty ? name : cleaned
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
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Capsule(style: .continuous).fill(Color.primary.opacity(0.1)))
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
