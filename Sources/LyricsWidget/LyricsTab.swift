import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Per-song lyrics: what is playing, fixing a wrong or missing match, timing, and everything saved so far.
struct LyricsTab: View {
    @ObservedObject var model: AppModel
    @ObservedObject var library: LyricsLibrary

    @State private var query = ""
    @State private var results: [LyricsCandidate] = []
    @State private var searching = false
    @State private var searched = false
    @State private var pasted = ""
    @State private var importing = false
    @State private var problem: String?

    var body: some View {
        Form {
            Section("Now playing") { nowPlaying }
            if model.track != nil {
                Section("Find lyrics") { finder }
                Section("Paste a link or lyrics") { paster }
            }
            Section("Saved songs") { saved }
        }
        .formStyle(.grouped)
        .onAppear(perform: reset)
        .onChange(of: model.track) { _, _ in reset() }
    }

    // MARK: Now playing

    @ViewBuilder
    private var nowPlaying: some View {
        if let track = model.track {
            VStack(alignment: .leading, spacing: 2) {
                Text(track.title)
                    .font(.headline)
                    .lineLimit(2)
                Text([track.artist, track.album, clock(model.duration)].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            LabeledContent("Lyrics", value: status)
            LabeledContent("Timing for this song") {
                HStack(spacing: 6) {
                    Button("−") { model.setSongOffset(model.songOffset - 0.1) }
                    Slider(value: Binding(get: { model.songOffset }, set: { model.setSongOffset($0) }), in: -10...10)
                        .frame(width: 120)
                    Button("+") { model.setSongOffset(model.songOffset + 0.1) }
                    Text(String(format: "%+.1f s", model.songOffset))
                        .monospacedDigit()
                        .frame(width: 52, alignment: .trailing)
                    Button("Reset") { model.setSongOffset(0) }
                        .disabled(model.songOffset == 0)
                }
            }
            Text("Use + if the lyrics show too late, − if too early. Saved for this song only.")
                .font(.caption)
                .foregroundStyle(.secondary)
            if model.assigned {
                Button("Remove assigned lyrics", role: .destructive) { model.removeAssignment() }
            }
        } else {
            Text("Nothing playing")
                .foregroundStyle(.secondary)
        }
    }

    private var status: String {
        let origin = model.assigned ? "assigned by you" : "found automatically"
        switch model.lyrics {
        case .loading: return "Looking up…"
        case .synced: return "Synced, \(origin)"
        case .plain: return "Not synced, \(origin)"
        case .instrumental: return "Marked as instrumental"
        case .notFound: return "Not found"
        case .idle: return "None"
        }
    }

    // MARK: Search

    @ViewBuilder
    private var finder: some View {
        HStack {
            TextField("Search", text: $query, prompt: Text("Song and artist"))
                .labelsHidden()
                .onSubmit(search)
            Button("Search", action: search)
                .disabled(query.trimmingCharacters(in: .whitespaces).isEmpty || searching)
        }
        if searching {
            ProgressView()
                .controlSize(.small)
        } else if searched && results.isEmpty {
            Text("No results. Try fewer words, or only the song title.")
                .foregroundStyle(.secondary)
        }
        ForEach(results.prefix(12)) { candidate in
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(candidate.trackName ?? "Untitled")
                        .lineLimit(1)
                    Text([candidate.artistName, candidate.albumName].compactMap { $0 }.joined(separator: " · "))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 1) {
                    Text(clock(candidate.duration ?? 0))
                        .monospacedDigit()
                        .foregroundStyle(lengthMatches(candidate) ? Color.secondary : Color.orange)
                    Text(candidate.syncedLyrics != nil ? "Synced" : candidate.plainLyrics != nil ? "Plain" : "No lyrics")
                        .foregroundStyle(.secondary)
                }
                .font(.caption)
                Button("Use") { model.assign(candidate.payload, source: "lrclib:\(candidate.id)") }
                    .disabled(!candidate.payload.hasLyrics)
            }
        }
        Text("Results come from lrclib.net. Pick a synced one whose length matches the song; a length in orange is a different version and will drift.")
            .font(.caption)
            .foregroundStyle(.secondary)
    }

    private func lengthMatches(_ candidate: LyricsCandidate) -> Bool {
        guard model.duration > 0, let length = candidate.duration else { return true }
        return abs(length - model.duration) <= 3
    }

    private func search() {
        let text = query.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty, !searching else { return }
        searching = true
        Task {
            results = await LyricsService.search(text)
            searching = false
            searched = true
        }
    }

    // MARK: Paste

    @ViewBuilder
    private var paster: some View {
        TextEditor(text: $pasted)
            .font(.system(size: 11, design: .monospaced))
            .frame(height: 80)
        HStack {
            Button("Assign to this song", action: assignPasted)
                .disabled(pasted.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || importing)
            Button("Open .lrc file…", action: openFile)
            if importing {
                ProgressView()
                    .controlSize(.small)
            }
        }
        if let problem {
            Text(problem)
                .font(.callout)
                .foregroundStyle(.red)
        }
        Text("Accepts an lrclib.net track ID or link, a direct link to a .lrc file, or the lyrics themselves. Lines with [mm:ss.xx] timestamps stay in sync; plain text scrolls along with the song.")
            .font(.caption)
            .foregroundStyle(.secondary)
    }

    private func assignPasted() {
        importing = true
        problem = nil
        let input = pasted
        let requested = model.track
        Task {
            do {
                let resolved = try await LyricsService.resolve(input)
                // The song may have changed while a link was loading.
                if model.track == requested {
                    model.assign(resolved.payload, source: resolved.source)
                    pasted = ""
                }
            } catch {
                problem = error.localizedDescription
            }
            importing = false
        }
    }

    private func openFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "lrc"), .plainText].compactMap { $0 }
        guard panel.runModal() == .OK, let url = panel.url, let text = try? String(contentsOf: url, encoding: .utf8) else { return }
        model.assign(LyricsPayload(text: text), source: url.lastPathComponent)
    }

    // MARK: Saved songs

    @ViewBuilder
    private var saved: some View {
        let records = library.records.values.sorted { $0.updated > $1.updated }
        if records.isEmpty {
            Text("Songs you give lyrics or a timing to are listed here and used the next time they play.")
                .foregroundStyle(.secondary)
        }
        ForEach(records) { record in
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text(record.title)
                        .lineLimit(1)
                    Text(details(record))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Button {
                    model.forget(record.id)
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
                .help("Forget this song's lyrics and timing")
            }
        }
        if !records.isEmpty {
            Button("Show Files in Finder") { NSWorkspace.shared.open(library.folder) }
        }
    }

    private func details(_ record: SongRecord) -> String {
        var parts = [record.artist]
        if record.payload != nil { parts.append(record.synced != nil ? "synced lyrics" : "plain lyrics") }
        if record.offset != 0 { parts.append(String(format: "timing %+.1f s", record.offset)) }
        return parts.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private func reset() {
        results = []
        searched = false
        problem = nil
        query = model.track.map { "\(LyricsService.cleanTitle($0.title)) \($0.artist)" } ?? ""
    }

    private func clock(_ seconds: Double) -> String {
        guard seconds > 0 else { return "" }
        return String(format: "%d:%02d", Int(seconds) / 60, Int(seconds) % 60)
    }
}
