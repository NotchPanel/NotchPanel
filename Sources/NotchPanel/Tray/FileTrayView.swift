import AppKit
import SwiftUI
import UniformTypeIdentifiers

@available(macOS 14.2, *)
struct FileTrayView: View {
    @ObservedObject private var store = FileTrayStore.shared
    @State private var dropTargeted = false

    var body: some View {
        VStack(spacing: 0) {
            header
            if store.items.isEmpty {
                emptyDropZone
            } else {
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(store.items) { item in
                            TrayRow(item: item)
                        }
                    }
                    .padding(.horizontal, NotchMetrics.contentInset)
                    .padding(.bottom, NotchMetrics.scrollBottomInset)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollContentBackground(.hidden)
                .notchScrollBottomFade()
                .frame(maxHeight: .infinity)
            }
        }
        .padding(.top, 2)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onDrop(of: [.fileURL], isTargeted: $dropTargeted) { providers in
            store.ingestProviders(providers)
        }
        .onChange(of: dropTargeted) { _, targeted in
            if targeted { IslandChrome.shared.fileDragActive = true }
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 8) {
            Text("Tray")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.primary)
            if !store.items.isEmpty {
                Text("\(store.items.count)")
                    .font(.system(size: 11, weight: .medium).monospacedDigit())
                    .foregroundStyle(.tertiary)
            }
            Spacer(minLength: 8)
            if !store.items.isEmpty {
                Button {
                    store.clearAll()
                } label: {
                    Text("Clear")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(Capsule(style: .continuous).fill(Color.white.opacity(0.1)))
                        .contentShape(Capsule(style: .continuous))
                }
                .buttonStyle(.plain)
                .help("Clear tray")
            } else {
                Text("Local only")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, NotchMetrics.contentInset)
        .frame(height: 28, alignment: .center)
        .padding(.bottom, 8)
    }

    private var emptyDropZone: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.white.opacity(dropTargeted ? 0.1 : 0.05))
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(
                    Color.white.opacity(dropTargeted ? 0.45 : 0.14),
                    style: StrokeStyle(lineWidth: dropTargeted ? 1.5 : 1, dash: dropTargeted ? [] : [5, 4])
                )
            VStack(spacing: 8) {
                Image(systemName: dropTargeted ? "tray.and.arrow.down.fill" : "tray.and.arrow.down")
                    .font(.system(size: 26, weight: .medium))
                    .foregroundStyle(dropTargeted ? Color.white.opacity(0.9) : Color.white.opacity(0.45))
                    .symbolRenderingMode(.hierarchical)
                Text(dropTargeted ? "Drop to keep" : "Drop files here")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)
                Text("Files stay on this Mac. Open Share to send a link.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, NotchMetrics.contentInset)
        .padding(.bottom, 18)
        .contentShape(Rectangle())
        .animation(.easeOut(duration: 0.15), value: dropTargeted)
    }
}

@available(macOS 14.2, *)
private struct TrayRow: View {
    let item: TrayFile
    @ObservedObject private var store = FileTrayStore.shared
    @State private var hovering = false
    @State private var copiedFlash = false

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(nsImage: store.preview(for: item))
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: 40, height: 40)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text(item.displayName)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(copiedFlash ? "Copied" : "Click to open · Drag to Share")
                    .font(.system(size: 10, weight: copiedFlash ? .semibold : .medium))
                    .foregroundStyle(copiedFlash ? Color.white.opacity(0.9) : Color.white.opacity(0.45))
            }

            Spacer(minLength: 4)

            if hovering || copiedFlash {
                if copiedFlash {
                    Text("Copied")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Capsule(style: .continuous).fill(Color.white.opacity(0.14)))
                }
                Button {
                    flashCopy()
                } label: {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Copy")

                Button {
                    shareItem()
                } label: {
                    Text("Share")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule(style: .continuous).fill(Color.white.opacity(0.12)))
                        .contentShape(Capsule(style: .continuous))
                }
                .buttonStyle(.plain)
                .help("Share from tray")

                Button {
                    store.remove(item.id)
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Remove")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.white.opacity(hovering || copiedFlash ? 0.1 : 0.05))
        )
        .onTapGesture { store.open(item) }
        .onHover { hovering = $0 }
        .help("Click to open")
        .contextMenu {
            Button("Open") { store.open(item) }
            Button("Copy") { flashCopy() }
            Button("Share link") { shareItem() }
            Button("Reveal in Finder") { store.reveal(item) }
            Divider()
            Button("Remove", role: .destructive) { store.remove(item.id) }
        }
        .animation(.easeOut(duration: 0.12), value: copiedFlash)
        .animation(.easeOut(duration: 0.1), value: hovering)
    }

    private func flashCopy() {
        store.copy(item)
        copiedFlash = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            copiedFlash = false
        }
    }

    private func shareItem() {
        if let link = LocalHub.shared.share(
            fileURL: store.fileURL(for: item),
            displayName: item.displayName
        ) {
            LocalHub.shared.copyShareURL(link)
            IslandChrome.shared.activeModule = .share
        }
    }
}
