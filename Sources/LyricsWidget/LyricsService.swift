import CryptoKit
import Foundation

struct Track: Equatable {
    var title: String
    var artist: String
    var album: String
}

struct LyricLine: Identifiable, Equatable {
    let id: Int
    let time: Double
    let text: String
}

enum LyricsState: Equatable {
    case idle
    case loading
    case synced([LyricLine])
    case plain([LyricLine])
    case instrumental
    case notFound
}

struct LyricsPayload: Codable {
    var synced: String?
    var plain: String?
    var instrumental: Bool

    var state: LyricsState {
        if let synced, case let lines = LRC.parse(synced), !lines.isEmpty { return .synced(lines) }
        if let plain {
            let texts = plain.split(separator: "\n", omittingEmptySubsequences: true).map { $0.trimmingCharacters(in: .whitespaces) }
            let lines = texts.enumerated().map { LyricLine(id: $0.offset, time: 0, text: $0.element) }
            if !lines.isEmpty { return .plain(lines) }
        }
        return instrumental ? .instrumental : .notFound
    }
}

extension LyricsPayload {
    /// Text with [mm:ss] timestamps becomes synced lyrics; anything else is kept as plain lines.
    init(text: String) {
        let synced = !LRC.parse(text).isEmpty
        self.init(synced: synced ? text : nil, plain: synced ? nil : text, instrumental: false)
    }

    var hasLyrics: Bool {
        switch state {
        case .synced, .plain: return true
        default: return false
        }
    }
}

/// One LRCLIB database entry.
struct LyricsCandidate: Decodable, Identifiable {
    let id: Int
    var trackName: String?
    var artistName: String?
    var albumName: String?
    var duration: Double?
    var instrumental: Bool?
    var plainLyrics: String?
    var syncedLyrics: String?

    var payload: LyricsPayload {
        LyricsPayload(synced: syncedLyrics, plain: plainLyrics, instrumental: instrumental ?? false)
    }
}

enum LyricsImportError: LocalizedError {
    case empty
    case notFound
    case linkWithoutID
    case webPage
    case unreadable

    var errorDescription: String? {
        switch self {
        case .empty: return "Nothing to assign yet."
        case .notFound: return "LRCLIB has no track with that ID."
        case .linkWithoutID: return "That lrclib.net link has no track ID in it. Use the search above instead."
        case .webPage: return "That link opens a web page, not a lyrics file. Copy the lyrics from the page and paste them here."
        case .unreadable: return "Could not read lyrics from that link."
        }
    }
}

enum LRC {
    static func parse(_ source: String) -> [LyricLine] {
        var entries: [(Double, String)] = []
        for raw in source.split(whereSeparator: \.isNewline) {
            var rest = Substring(raw)
            var times: [Double] = []
            while rest.hasPrefix("["), let close = rest.firstIndex(of: "]") {
                guard let time = timestamp(rest[rest.index(after: rest.startIndex)..<close]) else { break }
                times.append(time)
                rest = rest[rest.index(after: close)...]
            }
            let text = rest.trimmingCharacters(in: .whitespaces)
            entries += times.map { ($0, text) }
        }
        entries.sort { $0.0 < $1.0 }
        return entries.enumerated().map { LyricLine(id: $0.offset, time: $0.element.0, text: $0.element.1) }
    }

    /// "mm:ss.xx" to seconds; nil for metadata tags like "ar:Artist".
    private static func timestamp(_ tag: Substring) -> Double? {
        let parts = tag.split(separator: ":", maxSplits: 1)
        guard parts.count == 2, let minutes = Int(parts[0]), let seconds = Double(parts[1]) else { return nil }
        return Double(minutes) * 60 + seconds
    }
}

enum LyricsService {
    // LRCLIB asks clients to identify themselves.
    private static let userAgent = "LyricsWidget/0.1 (https://github.com/redcho/lyric-widget-macos)"

    static func lyrics(for track: Track, duration: Double) async -> LyricsState {
        let cacheURL = cacheFile(for: track, duration: duration)
        if let data = try? Data(contentsOf: cacheURL), let cached = try? JSONDecoder().decode(LyricsPayload.self, from: data) {
            return cached.state
        }

        guard let record = await find(track, duration: duration) else { return .notFound }
        let payload = record.payload
        if let data = try? JSONEncoder().encode(payload) {
            try? FileManager.default.createDirectory(at: cacheURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? data.write(to: cacheURL)
        }
        return payload.state
    }

    /// Free-text search, for picking the right entry by hand.
    static func search(_ query: String) async -> [LyricsCandidate] {
        await request("search", ["q": query]) ?? []
    }

    /// Turns what the user pasted into lyrics: an LRCLIB ID or link, a link to a lyrics file, or the lyrics themselves.
    static func resolve(_ input: String) async throws -> (payload: LyricsPayload, source: String) {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw LyricsImportError.empty }

        var trackID = Int(text)
        var link: URL?
        if trackID == nil, !text.contains(where: \.isWhitespace), let url = URL(string: text), ["http", "https"].contains(url.scheme?.lowercased() ?? "") {
            if url.host?.hasSuffix("lrclib.net") == true {
                guard let id = Int(url.lastPathComponent) else { throw LyricsImportError.linkWithoutID }
                trackID = id
            } else {
                link = url
            }
        }

        if let trackID {
            guard let candidate: LyricsCandidate = await request("get/\(trackID)", [:]), candidate.payload.hasLyrics else {
                throw LyricsImportError.notFound
            }
            return (candidate.payload, "lrclib:\(trackID)")
        }

        if let link {
            var request = URLRequest(url: link, timeoutInterval: 10)
            request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
            guard let (data, _) = try? await URLSession.shared.data(for: request), data.count < 2_000_000,
                  let body = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
                throw LyricsImportError.unreadable
            }
            let head = body.prefix(2000).lowercased()
            if head.contains("<html") || head.contains("<!doctype") { throw LyricsImportError.webPage }
            return (LyricsPayload(text: body), link.absoluteString)
        }

        return (LyricsPayload(text: text), "pasted")
    }

    private static func find(_ track: Track, duration: Double) async -> LyricsCandidate? {
        let title = cleanTitle(track.title)
        let artist = track.artist.replacingOccurrences(of: " - Topic", with: "")
        let leadArtist = primaryArtist(artist)

        var exact = ["track_name": title, "artist_name": artist]
        if !track.album.isEmpty { exact["album_name"] = track.album }
        if duration > 0 { exact["duration"] = String(Int(duration.rounded())) }
        var fallback: LyricsCandidate? = await request("get", exact)
        if let fallback, fallback.syncedLyrics != nil || fallback.instrumental == true { return fallback }

        var searches: [[String: String]] = [["track_name": title, "artist_name": leadArtist]]
        // Uploads are often titled "Artist - Song".
        if let dash = track.title.range(of: " - ") {
            searches.append([
                "track_name": cleanTitle(String(track.title[dash.upperBound...])),
                "artist_name": String(track.title[..<dash.lowerBound]),
            ])
        }
        searches.append(["q": "\(title) \(leadArtist)"])

        for query in searches {
            let results: [LyricsCandidate] = await request("search", query) ?? []
            guard let match = best(results, duration: duration) else { continue }
            if match.syncedLyrics != nil { return match }
            fallback = fallback ?? match
        }
        return fallback
    }

    /// Only accepts results whose length matches, since timings from another version would drift.
    private static func best(_ records: [LyricsCandidate], duration: Double) -> LyricsCandidate? {
        let candidates = records.filter { record in
            guard duration > 0, let length = record.duration else { return true }
            return abs(length - duration) <= 3
        }
        return candidates.first { $0.syncedLyrics != nil } ?? candidates.first
    }

    private static func request<T: Decodable>(_ endpoint: String, _ query: [String: String]) async -> T? {
        var components = URLComponents(string: "https://lrclib.net/api/\(endpoint)")!
        if !query.isEmpty {
            components.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
            components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        }
        var request = URLRequest(url: components.url!, timeoutInterval: 10)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    private static let noise = ["official", "video", "audio", "lyric", "visualizer", "visualiser", "remaster", "hd", "4k", "mv", "explicit"]

    /// Drops bracketed tags like "(Official Video)" and trailing "feat." credits.
    static func cleanTitle(_ title: String) -> String {
        var result = ""
        var depth = 0
        var group = ""
        for character in title {
            if "([".contains(character) {
                depth += 1
                group.append(character)
            } else if ")]".contains(character), depth > 0 {
                depth -= 1
                group.append(character)
                if depth == 0 {
                    let lowered = group.lowercased()
                    if !noise.contains(where: lowered.contains) && !lowered.contains("feat") && !lowered.contains("ft.") {
                        result += group
                    }
                    group = ""
                }
            } else if depth > 0 {
                group.append(character)
            } else {
                result.append(character)
            }
        }
        result += group
        for marker in [" feat. ", " ft. ", " featuring "] {
            if let range = result.range(of: marker, options: .caseInsensitive) {
                result = String(result[..<range.lowerBound])
            }
        }
        let trimmed = result.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? title : trimmed
    }

    private static func primaryArtist(_ artist: String) -> String {
        var result = artist
        for separator in [", ", " & ", " x ", " feat. ", " ft. "] {
            if let range = result.range(of: separator, options: .caseInsensitive) {
                result = String(result[..<range.lowerBound])
            }
        }
        return result
    }

    private static func cacheFile(for track: Track, duration: Double) -> URL {
        let key = "\(track.artist)|\(track.title)|\(Int(duration.rounded()))".lowercased()
        let hash = SHA256.hash(data: Data(key.utf8)).map { String(format: "%02x", $0) }.joined()
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        return caches.appendingPathComponent("LyricsWidget/\(hash).json")
    }
}
