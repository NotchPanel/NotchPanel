import AppKit
import SwiftUI

@available(macOS 14.2, *)
struct ClipboardView: View {
    @ObservedObject private var store = ClipboardStore.shared

    var body: some View {
        VStack(spacing: 0) {
            header
            if store.items.isEmpty {
                emptyBlock
            } else {
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(store.items) { item in
                            ClipboardRow(item: item)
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
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 8) {
            Text("History")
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
                .help("Clear clipboard history")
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

    private var emptyBlock: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.white.opacity(0.05))
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.white.opacity(0.12), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
            VStack(spacing: 8) {
                Image(systemName: "doc.on.clipboard")
                    .font(.system(size: 26, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.45))
                    .symbolRenderingMode(.hierarchical)
                Text("Clipboard is empty")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)
                Text("Copied text, links, and images show up here.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, NotchMetrics.contentInset)
        .padding(.bottom, 18)
    }
}

@available(macOS 14.2, *)
private struct ClipboardRow: View {
    let item: ClipboardItem
    @ObservedObject private var store = ClipboardStore.shared
    @State private var hovering = false

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            icon
            VStack(alignment: .leading, spacing: 3) {
                Text(item.displayTitle)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(statusLabel)
                    .font(.system(size: 10, weight: justCopied ? .semibold : .medium))
                    .foregroundStyle(justCopied ? Color.white.opacity(0.9) : Color.white.opacity(0.45))
            }
            Spacer(minLength: 4)
            if justCopied {
                Text("Copied")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Capsule(style: .continuous).fill(Color.white.opacity(0.14)))
            }
            if hovering || justCopied {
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
            } else {
                Image(systemName: kindSymbol)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.tertiary)
                    .frame(width: 28, height: 28)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.white.opacity(hovering || justCopied ? 0.1 : 0.05))
        )
        .onTapGesture { store.copy(item) }
        .onHover { hovering = $0 }
        .help("Click to copy")
        .contextMenu {
            Button("Copy") { store.copy(item) }
            Button("Remove", role: .destructive) { store.remove(item.id) }
        }
        .animation(.easeOut(duration: 0.12), value: justCopied)
        .animation(.easeOut(duration: 0.1), value: hovering)
    }

    @ViewBuilder
    private var icon: some View {
        switch item.kind {
        case .image:
            if let image = store.image(for: item) {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 40, height: 40)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            } else {
                symbolTile("photo")
            }
        case .url:
            symbolTile("link")
        case .text:
            symbolTile("doc.on.doc")
        }
    }

    private func symbolTile(_ name: String) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.white.opacity(0.08))
            Image(systemName: name)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.secondary)
        }
        .frame(width: 40, height: 40)
    }

    private var kindSymbol: String {
        switch item.kind {
        case .text: return "doc.on.doc"
        case .url: return "link"
        case .image: return "photo"
        }
    }

    private var justCopied: Bool {
        store.copiedItemID == item.id
    }

    private var statusLabel: String {
        if justCopied { return "Copied to clipboard" }
        switch item.kind {
        case .text: return "Text"
        case .url: return "Link"
        case .image: return "Image"
        }
    }
}
