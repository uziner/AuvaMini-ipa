import AVFoundation
import MediaPlayer
import SwiftUI

@MainActor
final class Player: ObservableObject {
    @Published private(set) var queue: [Song] = []
    @Published private(set) var index = 0
    @Published private(set) var isPlaying = false
    @Published private(set) var isLoading = false
    @Published private(set) var position: Double = 0
    @Published private(set) var duration: Double = 0
    @Published var errorMessage: String?

    var current: Song? { queue.indices.contains(index) ? queue[index] : nil }

    private let player = AVPlayer()
    private var loadTask: Task<Void, Never>?
    private var statusObserver: NSKeyValueObservation?
    private var endObserver: NSObjectProtocol?

    init() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
        setupRemoteCommands()

        player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.5, preferredTimescale: 600), queue: .main) { [weak self] time in
            MainActor.assumeIsolated {
                guard let self, time.seconds.isFinite else { return }
                self.position = time.seconds
            }
        }

        // Telepon masuk dan sejenisnya.
        NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let type = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            let options = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            MainActor.assumeIsolated {
                if type == AVAudioSession.InterruptionType.began.rawValue {
                    self?.pause()
                } else if AVAudioSession.InterruptionOptions(rawValue: options).contains(.shouldResume) {
                    self?.resume()
                }
            }
        }

        // Earphone dicabut: berhenti, jangan pindah ke speaker.
        NotificationCenter.default.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] note in
            let reason = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
            guard reason == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue else { return }
            MainActor.assumeIsolated { self?.pause() }
        }
    }

    // MARK: antrean

    func play(_ songs: [Song], startAt start: Int) {
        queue = songs
        index = start
        load()
    }

    func addToQueue(_ song: Song) {
        queue.append(song.copy())
        if queue.count == 1 { index = 0; load() }
    }

    func jump(to song: Song) {
        guard let i = queue.firstIndex(where: { $0.id == song.id }) else { return }
        index = i
        load()
    }

    func remove(at offsets: IndexSet) {
        let playingId = current?.id
        queue.remove(atOffsets: offsets)
        if let i = queue.firstIndex(where: { $0.id == playingId }) {
            index = i
        } else if queue.isEmpty {
            stop()
        } else {
            index = min(index, queue.count - 1)
            load()
        }
    }

    func move(from offsets: IndexSet, to destination: Int) {
        let playingId = current?.id
        queue.move(fromOffsets: offsets, toOffset: destination)
        index = queue.firstIndex(where: { $0.id == playingId }) ?? 0
    }

    // MARK: kontrol

    func toggle() { isPlaying ? pause() : resume() }

    func pause() {
        player.pause()
        isPlaying = false
        updateNowPlaying()
    }

    func resume() {
        guard current != nil else { return }
        if player.currentItem == nil { load(); return }
        try? AVAudioSession.sharedInstance().setActive(true)
        player.play()
        isPlaying = true
        updateNowPlaying()
    }

    func next() {
        guard index + 1 < queue.count else {
            pause()
            seek(to: 0)
            return
        }
        index += 1
        load()
    }

    func previous() {
        if position > 3 || index == 0 {
            seek(to: 0)
        } else {
            index -= 1
            load()
        }
    }

    func seek(to seconds: Double) {
        position = seconds
        player.seek(to: CMTime(seconds: seconds, preferredTimescale: 600)) { [weak self] _ in
            Task { @MainActor in self?.updateNowPlaying() }
        }
    }

    private func stop() {
        loadTask?.cancel()
        player.replaceCurrentItem(with: nil)
        index = 0
        isPlaying = false
        isLoading = false
        position = 0
        duration = 0
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    // MARK: memuat lagu

    private func load() {
        guard let song = current else { return }
        loadTask?.cancel()
        player.replaceCurrentItem(with: nil)
        position = 0
        duration = 0
        isLoading = true
        isPlaying = true
        errorMessage = nil
        try? AVAudioSession.sharedInstance().setActive(true)

        loadTask = Task {
            do {
                let item: AVPlayerItem
                var known: Double? = nil
                switch song.source {
                case .file(let url):
                    item = AVPlayerItem(url: url)
                case .youtube(let videoId):
                    let stream = try await YouTube.shared.stream(videoId: videoId)
                    let asset = AVURLAsset(url: stream.url, options: [AVURLAssetHTTPUserAgentKey: stream.userAgent])
                    item = AVPlayerItem(asset: asset)
                    known = stream.duration
                }
                // AVPlayer kadang membaca durasi audio YouTube dua kali lipat, jadi pakai durasi dari server.
                if let known { item.forwardPlaybackEndTime = CMTime(seconds: known, preferredTimescale: 600) }
                if Task.isCancelled { return }
                observe(item, fallback: known)
                player.replaceCurrentItem(with: item)
                if isPlaying { player.play() }
            } catch {
                if Task.isCancelled { return }
                fail(error.localizedDescription)
            }
        }
        updateNowPlaying()
    }

    private func observe(_ item: AVPlayerItem, fallback: Double?) {
        statusObserver = item.observe(\.status) { [weak self] item, _ in
            Task { @MainActor in
                guard let self, item === self.player.currentItem else { return }
                if item.status == .readyToPlay {
                    let seconds = fallback ?? item.duration.seconds
                    self.duration = seconds.isFinite ? seconds : 0
                    self.isLoading = false
                    self.updateNowPlaying()
                } else if item.status == .failed {
                    self.fail(item.error?.localizedDescription ?? "Gagal memutar")
                }
            }
        }
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.next() }
        }
    }

    private func fail(_ message: String) {
        player.replaceCurrentItem(with: nil)
        isLoading = false
        isPlaying = false
        errorMessage = message
    }

    // MARK: layar kunci dan Control Center

    private func setupRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        func bind(_ command: MPRemoteCommand, _ action: @escaping @MainActor (Player) -> Void) {
            command.addTarget { [weak self] _ in
                Task { @MainActor in
                    if let self { action(self) }
                }
                return .success
            }
        }
        bind(center.playCommand) { $0.resume() }
        bind(center.pauseCommand) { $0.pause() }
        bind(center.togglePlayPauseCommand) { $0.toggle() }
        bind(center.nextTrackCommand) { $0.next() }
        bind(center.previousTrackCommand) { $0.previous() }
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            let time = event.positionTime
            Task { @MainActor in self?.seek(to: time) }
            return .success
        }
    }

    private func updateNowPlaying() {
        guard let song = current else { return }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: song.title,
            MPMediaItemPropertyArtist: song.artist,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: position,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
        ]
    }
}
