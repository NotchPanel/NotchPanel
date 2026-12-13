import AppKit
import SwiftUI
import UniformTypeIdentifiers

@available(macOS 14.2, *)
struct FileTrayView: View {
    @ObservedObject private var store = FileTrayStore.shared
    @State private var dropTargeted = false

    var body: some View {
        VStack(spacing: 0) {
            if store.items.isEmpty {
                emptyDropZone
            } else {
                HStack {
                    Text("Tray")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.primary)
                    Spacer(minLength: 8)
                    Button("Clear") { store.clearAll() }
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, NotchMetrics.contentInset)
                .frame(height: NotchMetrics.moduleHeader)

                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(store.items) { item in
                            TrayRow(item: item)
                        }
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollContentBackground(.hidden)
                .frame(maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onDrop(of: [.fileURL], isTargeted: $dropTargeted) { providers in
            handleDrop(providers)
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

    private var emptyDropZone: some View {
        VStack(spacing: 6) {
            Image(systemName: "tray.and.arrow.down")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.tertiary)
                .symbolRenderingMode(.hierarchical)
            Text(dropTargeted ? "Drop to keep" : "Drop files here")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.primary)
            Text("Files stay on this Mac in the NotchPanel tray.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, NotchMetrics.contentInset)
        .contentShape(Rectangle())
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        var urls: [URL] = []
        let group = DispatchGroup()
        for provider in providers {
            group.enter()
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                defer { group.leave() }
                if let data = item as? Data,
                   let url = URL(dataRepresentation: data, relativeTo: nil) {
                    urls.append(url)
                } else if let url = item as? URL {
                    urls.append(url)
                } else if let string = item as? String, let url = URL(string: string) {
                    urls.append(url)
                }
            }
        }
        group.notify(queue: .main) {
            store.ingest(urls)
        }
        return true
    }
}

@available(macOS 14.2, *)
private struct TrayRow: View {
    let item: TrayFile
    @ObservedObject private var store = FileTrayStore.shared
    @State private var hovering = false

    @State private var copiedFlash = false

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Image(nsImage: store.preview(for: item))
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: 40, height: 40)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
                Text(item.displayName)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(copiedFlash ? "Copied" : "Click to open")
                    .font(.system(size: 11, weight: copiedFlash ? .semibold : .regular))
                    .foregroundStyle(copiedFlash ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
            }
            Spacer(minLength: 4)
            if hovering {
                Button {
                    flashCopy()
                } label: {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Copy")
                Button {
                    store.remove(item.id)
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Remove")
            }
        }
        .padding(.horizontal, NotchMetrics.contentInset)
        .frame(height: NotchMetrics.row)
        .contentShape(Rectangle())
        .background(hovering ? Color.primary.opacity(0.06) : Color.clear)
        .onTapGesture { store.open(item) }
        .onHover { hovering = $0 }
        .contextMenu {
            Button("Open") { store.open(item) }
            Button("Copy") { flashCopy() }
            Button("Share link") {
                if let link = LocalHub.shared.share(
                    fileURL: store.fileURL(for: item),
                    displayName: item.displayName
                ) {
                    LocalHub.shared.copyShareURL(link)
                    IslandChrome.shared.activeModule = .share
                }
            }
            Button("Reveal in Finder") { store.reveal(item) }
            Divider()
            Button("Remove", role: .destructive) { store.remove(item.id) }
        }
    }

    private func flashCopy() {
        store.copy(item)
        copiedFlash = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            copiedFlash = false
        }
    }
}
