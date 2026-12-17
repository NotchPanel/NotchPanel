import AppKit
import Darwin
import Foundation

struct NowPlayingInfo: Equatable {
    var title: String = ""
    var artist: String = ""
    var album: String = ""
    var isPlaying: Bool = false
    var bundleID: String = ""
}

/// Best-effort Now Playing via private MediaRemote (ad-hoc local builds).
@MainActor
final class NowPlayingStore: ObservableObject {
    static let shared = NowPlayingStore()

    @Published private(set) var info = NowPlayingInfo()
    @Published private(set) var available = false

    private var timer: Timer?
    private var getNowPlaying: ((@escaping (Any?) -> Void) -> Void)?
    private var sendCommand: ((UInt32, Any?) -> Void)?

    func start() {
        bootstrap()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        timer?.tolerance = 0.5
        refresh()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    func togglePlayPause() { send(1) } // kMRPlay / toggle commonly 2 for toggle
    func play() { send(0) }
    func pause() { send(1) }
    func next() { send(4) }
    func previous() { send(5) }

    private func send(_ command: UInt32) {
        // Prefer toggle for play/pause button.
        let cmd: UInt32 = command
        sendCommand?(cmd, nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            self?.refresh()
        }
    }

    func toggle() {
        sendCommand?(2, nil) // kMRTogglePlayPause = 2
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            self?.refresh()
        }
    }

    private func bootstrap() {
        let path = "/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote"
        guard let handle = dlopen(path, RTLD_LAZY) else {
            available = false
            return
        }

        typealias GetPass = @convention(c) (DispatchQueue, @escaping (Any?) -> Void) -> Void
        typealias SendCmd = @convention(c) (UInt32, Any?) -> Void

        if let sym = dlsym(handle, "MRMediaRemoteGetNowPlayingInfo") {
            let get = unsafeBitCast(sym, to: GetPass.self)
            getNowPlaying = { callback in
                get(DispatchQueue.main, callback)
            }
            available = true
        }

        if let sym = dlsym(handle, "MRMediaRemoteSendCommand") {
            sendCommand = unsafeBitCast(sym, to: SendCmd.self)
        }
    }

    private func refresh() {
        guard let getNowPlaying else {
            if info != NowPlayingInfo() { info = NowPlayingInfo() }
            return
        }
        getNowPlaying { [weak self] raw in
            Task { @MainActor in
                self?.apply(raw)
            }
        }
    }

    private func apply(_ raw: Any?) {
        guard let dict = raw as? [String: Any] else {
            if info != NowPlayingInfo() { info = NowPlayingInfo() }
            return
        }
        func string(_ key: String) -> String {
            (dict[key] as? String) ?? ""
        }
        // MediaRemote keys
        let title = string("kMRMediaRemoteNowPlayingInfoTitle")
        let artist = string("kMRMediaRemoteNowPlayingInfoArtist")
        let album = string("kMRMediaRemoteNowPlayingInfoAlbum")
        let bundle = string("kMRMediaRemoteNowPlayingInfoBundleIdentifier")
        let rate = (dict["kMRMediaRemoteNowPlayingInfoPlaybackRate"] as? Double)
            ?? (dict["kMRMediaRemoteNowPlayingInfoPlaybackRate"] as? NSNumber)?.doubleValue
            ?? 0
        let next = NowPlayingInfo(
            title: title.isEmpty ? "Not playing" : title,
            artist: artist,
            album: album,
            isPlaying: rate > 0.01,
            bundleID: bundle
        )
        if next != info { info = next }
    }
}
