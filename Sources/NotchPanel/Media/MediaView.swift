import AppKit
import SwiftUI

@available(macOS 14.2, *)
struct MediaView: View {
    @ObservedObject private var store = NowPlayingStore.shared

    var body: some View {
        VStack(spacing: 0) {
            header
            nowPlayingCard
                .padding(.top, 8)
            controls
                .padding(.top, 14)
            footer
                .padding(.top, 12)
            Spacer(minLength: 0)
        }
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear { store.start() }
    }

    // MARK: - Sections

    private var header: some View {
        HStack(alignment: .center, spacing: 8) {
            Text("Now Playing")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.primary)
            Spacer(minLength: 8)
            HStack(spacing: 6) {
                Circle()
                    .fill(store.info.isPlaying ? Color.green : Color.secondary.opacity(0.5))
                    .frame(width: 6, height: 6)
                Text(store.info.isPlaying ? "Playing" : (hasTrack ? "Paused" : "Idle"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, NotchMetrics.contentInset)
        .frame(height: 28, alignment: .center)
    }

    private var nowPlayingCard: some View {
        HStack(alignment: .center, spacing: 14) {
            artwork
            VStack(alignment: .leading, spacing: 4) {
                Text(hasTrack ? store.info.title : "Not playing")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                if !store.info.album.isEmpty, hasTrack {
                    Text(store.info.album)
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.white.opacity(0.06))
        )
        .padding(.horizontal, NotchMetrics.contentInset)
    }

    private var artwork: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.white.opacity(0.08))
            if let icon = appIcon {
                Image(nsImage: icon)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 64, height: 64)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            } else {
                Image(systemName: store.info.isPlaying ? "music.note" : "music.note.list")
                    .font(.system(size: 24, weight: .medium))
                    .foregroundStyle(.secondary)
                    .symbolRenderingMode(.hierarchical)
            }
        }
        .frame(width: 64, height: 64)
        .shadow(color: .black.opacity(0.25), radius: 6, y: 2)
    }

    private var controls: some View {
        HStack(spacing: 28) {
            controlButton("backward.fill", size: 16) { store.previous() }
            playPauseButton
            controlButton("forward.fill", size: 16) { store.next() }
        }
        .frame(maxWidth: .infinity)
    }

    private var playPauseButton: some View {
        Button {
            store.toggle()
        } label: {
            ZStack {
                Circle()
                    .fill(Color.white.opacity(0.14))
                    .frame(width: 52, height: 52)
                Image(systemName: store.info.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(.primary)
                    .offset(x: store.info.isPlaying ? 0 : 1)
            }
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(store.info.isPlaying ? "Pause" : "Play")
        .disabled(!store.available)
    }

    private func controlButton(_ symbol: String, size: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: 44, height: 44)
                .contentShape(Circle())
                .background(Circle().fill(Color.white.opacity(0.001)))
        }
        .buttonStyle(.plain)
        .disabled(!store.available)
    }

    private var footer: some View {
        Text(
            store.available
                ? "Controls the Mac’s current Now Playing session."
                : "Now Playing is unavailable on this Mac."
        )
        .font(.system(size: 11))
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.center)
        .padding(.horizontal, NotchMetrics.contentInset)
    }

    // MARK: - Helpers

    private var hasTrack: Bool {
        let title = store.info.title.trimmingCharacters(in: .whitespacesAndNewlines)
        return !title.isEmpty && title != "Not playing"
    }

    private var subtitle: String {
        if !hasTrack {
            return store.available
                ? "Start playing in Music, Spotify, or Safari"
                : "MediaRemote is unavailable"
        }
        if !store.info.artist.isEmpty { return store.info.artist }
        return "Unknown artist"
    }

    private var appIcon: NSImage? {
        let id = store.info.bundleID
        guard !id.isEmpty,
              let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return nil }
        let image = NSWorkspace.shared.icon(forFile: url.path)
        image.size = NSSize(width: 64, height: 64)
        return image
    }
}
