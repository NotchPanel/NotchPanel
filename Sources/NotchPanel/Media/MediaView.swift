import SwiftUI

@available(macOS 14.2, *)
struct MediaView: View {
    @ObservedObject private var store = NowPlayingStore.shared

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: store.info.isPlaying ? "music.note" : "music.note.list")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 40, height: 40)
                    .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                VStack(alignment: .leading, spacing: 4) {
                    Text(store.info.title)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, NotchMetrics.contentInset)
            .padding(.top, 10)
            .padding(.bottom, 8)

            HStack(spacing: 18) {
                controlButton("backward.fill") { store.previous() }
                controlButton(store.info.isPlaying ? "pause.fill" : "play.fill", size: 18) { store.toggle() }
                controlButton("forward.fill") { store.next() }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)

            Text(store.available
                 ? "Controls the Mac’s current Now Playing session."
                 : "Now Playing is unavailable on this Mac.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, NotchMetrics.contentInset)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear { store.start() }
    }

    private var subtitle: String {
        let parts = [store.info.artist, store.info.album].filter { !$0.isEmpty }
        return parts.isEmpty ? "Lock Screen–style media controls" : parts.joined(separator: " · ")
    }

    private func controlButton(_ symbol: String, size: CGFloat = 14, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: 36, height: 36)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
