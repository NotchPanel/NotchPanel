import SwiftUI

@available(macOS 14.2, *)
struct NotchInboxView: View {
    @ObservedObject private var store = NotchInboxStore.shared

    var body: some View {
        VStack(spacing: 0) {
            if store.items.isEmpty {
                emptyBlock
            } else {
                HStack {
                    Text("Alerts")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.primary)
                    Spacer(minLength: 8)
                    if store.unreadCount > 0 {
                        Button("Mark read") { store.markAllRead() }
                            .buttonStyle(.plain)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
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
                            AlertRow(item: item)
                        }
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollContentBackground(.hidden)
                .frame(maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear {
            store.requestAuthorizationIfNeeded()
            store.markAllRead()
        }
    }

    private var emptyBlock: some View {
        VStack(spacing: 6) {
            Image(systemName: "bell")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.tertiary)
                .symbolRenderingMode(.hierarchical)
            Text("No alerts yet")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.primary)
            Text("Tray drops, audio permission, and NotchPanel notices show up here.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            if store.authorization == .denied {
                Text("System banners are off in Notification settings.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, NotchMetrics.contentInset)
        .onAppear { store.requestAuthorizationIfNeeded() }
    }
}

@available(macOS 14.2, *)
private struct AlertRow: View {
    let item: NotchAlert
    @ObservedObject private var store = NotchInboxStore.shared
    @State private var hovering = false

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: symbolName)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(item.isRead ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))
                .frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 4) {
                Text(item.title)
                    .font(.system(size: 13, weight: item.isRead ? .medium : .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(item.body)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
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
                .help("Dismiss")
            }
        }
        .padding(.horizontal, NotchMetrics.contentInset)
        .frame(height: NotchMetrics.row)
        .contentShape(Rectangle())
        .background(hovering ? Color.primary.opacity(0.06) : Color.clear)
        .onTapGesture { store.markRead(item.id) }
        .onHover { hovering = $0 }
        .contextMenu {
            Button("Mark read") { store.markRead(item.id) }
            Button("Dismiss", role: .destructive) { store.remove(item.id) }
        }
    }

    private var symbolName: String {
        switch item.kind {
        case .tray: return "tray.and.arrow.down"
        case .clipboard: return "doc.on.clipboard"
        case .audio: return "speaker.wave.2"
        case .system: return "bell"
        }
    }
}
