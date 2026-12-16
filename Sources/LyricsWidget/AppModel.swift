import Combine
import Foundation

@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var track: Track?
    @Published private(set) var duration = 0.0
    @Published private(set) var lyrics: LyricsState = .idle
    /// True when the lyrics shown come from the library rather than the automatic lookup.
    @Published private(set) var assigned = false
    /// Timing offset saved for the current song, on top of the global one.
    @Published private(set) var songOffset = 0.0
    /// Index of the line being sung; -1 before the first line.
    @Published private(set) var currentIndex = -1
    @Published private(set) var isPlaying = false

    let library: LyricsLibrary
    private let settings: AppSettings
    private let monitor = NowPlayingMonitor()
    private var elapsed = 0.0
    private var rate = 0.0
    private var timestamp = Date()
    private var timer: Timer?
    private var fetch: Task<Void, Never>?
    private var offsetObserver: AnyCancellable?

    init(settings: AppSettings, library: LyricsLibrary) {
        self.settings = settings
        self.library = library
    }

    func start() {
        monitor.onUpdate = { [weak self] snapshot in
            MainActor.assumeIsolated { self?.apply(snapshot) }
        }
        monitor.start()
        offsetObserver = settings.$offset.receive(on: RunLoop.main).sink { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    func stop() {
        monitor.stop()
    }

    func setSongOffset(_ value: Double) {
        guard let track else { return }
        songOffset = (min(max(value, -15), 15) * 100).rounded() / 100
        var record = library.record(for: track) ?? SongRecord(title: track.title, artist: track.artist)
        record.offset = songOffset
        library.save(record)
        tick()
    }

    func assign(_ payload: LyricsPayload, source: String) {
        guard let track, payload.hasLyrics else { return }
        fetch?.cancel()
        var record = library.record(for: track) ?? SongRecord(title: track.title, artist: track.artist)
        record.synced = payload.synced
        record.plain = payload.plain
        record.source = source
        library.save(record)
        lyrics = payload.state
        assigned = true
        tick()
    }

    /// Drops the assigned lyrics, keeping the song's timing, and goes back to the automatic lookup.
    func removeAssignment() {
        guard let track, var record = library.record(for: track) else { return }
        record.synced = nil
        record.plain = nil
        record.source = nil
        library.save(record)
        loadLyrics(settle: false)
    }

    func forget(_ id: String) {
        library.remove(id)
        guard let track, LyricsLibrary.key(title: track.title, artist: track.artist) == id else { return }
        songOffset = 0
        loadLyrics(settle: false)
    }

    private func apply(_ snapshot: NowPlayingSnapshot?) {
        let newTrack = snapshot.map { Track(title: $0.title, artist: $0.artist, album: $0.album) }
        let newDuration = snapshot?.duration ?? 0
        if newDuration != duration { duration = newDuration }
        elapsed = snapshot?.elapsed ?? 0
        rate = snapshot?.rate ?? 0
        timestamp = snapshot.map { $0.timestamp > 0 ? Date(timeIntervalSince1970: $0.timestamp) : Date() } ?? Date()

        if newTrack != track {
            track = newTrack
            currentIndex = -1
            songOffset = newTrack.flatMap { library.record(for: $0)?.offset } ?? 0
            loadLyrics(settle: true)
        }
        setPlaying(rate > 0)
        tick()
    }

    private func loadLyrics(settle: Bool) {
        fetch?.cancel()
        assigned = false
        guard let requested = track else {
            lyrics = .idle
            return
        }
        lyrics = .loading
        fetch = Task { [weak self] in
            // Browsers publish a new track's metadata in pieces; wait for it to settle.
            if settle { try? await Task.sleep(for: .milliseconds(700)) }
            guard let self, !Task.isCancelled, self.track == requested else { return }

            if let saved = self.library.record(for: requested)?.payload {
                self.assigned = true
                self.lyrics = saved.state
            } else {
                let result = await LyricsService.lyrics(for: requested, duration: self.duration)
                guard !Task.isCancelled, self.track == requested else { return }
                self.lyrics = result
            }
            self.tick()
        }
    }

    private func setPlaying(_ playing: Bool) {
        guard playing != isPlaying else { return }
        isPlaying = playing
        timer?.invalidate()
        timer = nil
        if playing {
            let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.tick() }
            }
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        }
    }

    private var position: Double {
        let moved = rate > 0 ? Date().timeIntervalSince(timestamp) * rate : 0
        return elapsed + max(moved, 0)
    }

    private func tick() {
        let now = position + settings.offset + songOffset
        var index = -1
        switch lyrics {
        case .synced(let lines):
            var low = 0
            var high = lines.count
            while low < high {
                let middle = (low + high) / 2
                if lines[middle].time <= now { low = middle + 1 } else { high = middle }
            }
            index = low - 1
        case .plain(let lines):
            // No timings, so follow the song proportionally.
            index = duration > 0 ? min(lines.count - 1, max(0, Int(now / duration * Double(lines.count)))) : 0
        default:
            break
        }
        if index != currentIndex { currentIndex = index }
    }
}
