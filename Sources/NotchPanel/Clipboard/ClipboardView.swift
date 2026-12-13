import AppKit
import SwiftUI

@available(macOS 14.2, *)
struct ClipboardView: View {
    @ObservedObject private var store = ClipboardStore.shared

    var body: some View {
        VStack(spacing: 0) {
            if store.items.isEmpty {
                emptyBlock
            } else {
                HStack {
                    Text("History")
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
                            ClipboardRow(item: item)
                        }
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollContentBackground(.hidden)
                .frame(maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var emptyBlock: some View {
        VStack(spacing: 6) {
            Image(systemName: "doc.on.clipboard")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.tertiary)
                .symbolRenderingMode(.hierarchical)
            Text("Clipboard is empty")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.primary)
            Text("Copied text, links, and images show up here.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, NotchMetrics.contentInset)
    }
}

@available(macOS 14.2, *)
private struct ClipboardRow: View {
    let item: ClipboardItem
    @ObservedObject private var store = ClipboardStore.shared
    @State private var hovering = false

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            icon
            VStack(alignment: .leading, spacing: 4) {
                Text(item.displayTitle)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text(statusLabel)
                    .font(.system(size: 11, weight: justCopied ? .semibold : .regular))
                    .foregroundStyle(justCopied ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                    .animation(.easeOut(duration: 0.12), value: justCopied)
            }
            Spacer(minLength: 4)
            if hovering {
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
        .onTapGesture { store.copy(item) }
        .onHover { hovering = $0 }
        .help("Click to copy")
        .contextMenu {
            Button("Copy") { store.copy(item) }
            Button("Remove", role: .destructive) { store.remove(item.id) }
        }
    }

    @ViewBuilder
    private var icon: some View {
        switch item.kind {
        case .image:
            if let image = store.image(for: item) {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 28, height: 28)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            } else {
                symbol("photo")
            }
        case .url:
            symbol("link")
        case .text:
            symbol("doc.on.doc")
        }
    }

    private func symbol(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(.secondary)
            .frame(width: 28, height: 28)
    }

    private var justCopied: Bool {
        store.copiedItemID == item.id
    }

    private var statusLabel: String {
        if justCopied { return "Copied" }
        switch item.kind {
        case .text: return "Text"
        case .url: return "Link"
        case .image: return "Image"
        }
    }
}
