import Foundation

/// What the user saved for one song: assigned lyrics, a timing offset, or both.
struct SongRecord: Codable, Identifiable {
    var title: String
    var artist: String
    /// Seconds added to the playback position for this song; positive shows lyrics earlier.
    var offset = 0.0
    /// Where assigned lyrics came from: "lrclib:<id>", a URL, or "pasted".
    var source: String?
    var synced: String?
    var plain: String?
    var updated = Date()

    var id: String { LyricsLibrary.key(title: title, artist: artist) }

    var payload: LyricsPayload? {
        guard synced != nil || plain != nil else { return nil }
        return LyricsPayload(synced: synced, plain: plain, instrumental: false)
    }
}

/// The user's own lyrics and timings, one JSON file per song, checked before any online lookup.
final class LyricsLibrary: ObservableObject {
    @Published private(set) var records: [String: SongRecord] = [:]
    let folder: URL

    init() {
        let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "LyricsWidget"
        folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(name)
            .appendingPathComponent("Songs")

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        for file in files where file.pathExtension == "json" {
            guard let data = try? Data(contentsOf: file), let record = try? decoder.decode(SongRecord.self, from: data) else { continue }
            records[record.id] = record
        }
    }

    func record(for track: Track) -> SongRecord? {
        records[Self.key(title: track.title, artist: track.artist)]
    }

    /// Saving a record with no lyrics and no offset deletes it.
    func save(_ record: SongRecord) {
        guard record.payload != nil || record.offset != 0 else {
            remove(record.id)
            return
        }
        var record = record
        record.updated = Date()
        records[record.id] = record

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(record) else { return }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? data.write(to: file(for: record.id), options: .atomic)
    }

    func remove(_ id: String) {
        records[id] = nil
        try? FileManager.default.removeItem(at: file(for: id))
    }

    static func key(title: String, artist: String) -> String {
        "\(artist) - \(title)".lowercased().trimmingCharacters(in: .whitespaces)
    }

    private func file(for id: String) -> URL {
        let name = id.map { "/:\\".contains($0) || $0.isNewline ? "_" : $0 }.prefix(150)
        return folder.appendingPathComponent(String(name) + ".json")
    }
}
