import Foundation

struct NowPlayingSnapshot: Decodable {
    var title: String
    var artist: String
    var album: String
    var duration: Double
    var elapsed: Double
    var rate: Double
    var timestamp: Double
    var app: String
}

/// Streams the system now-playing info, one snapshot per change.
final class NowPlayingMonitor {
    /// Called on the main queue. `nil` means nothing is playing.
    var onUpdate: ((NowPlayingSnapshot?) -> Void)?

    private var process: Process?
    private var buffer = Data()
    private var lastLine: Data?
    private var stopped = false

    func start() {
        stopped = false
        launch()
    }

    func stop() {
        stopped = true
        process?.terminate()
    }

    private func launch() {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-l", "JavaScript", "-e", Self.helperScript]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            if data.isEmpty {
                handle.readabilityHandler = nil
                return
            }
            DispatchQueue.main.async { self?.consume(data) }
        }
        process.terminationHandler = { [weak self] finished in
            let delay: TimeInterval = finished.terminationStatus == 0 ? 0 : 2
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                guard let self, !self.stopped else { return }
                self.buffer.removeAll()
                self.launch()
            }
        }

        do {
            try process.run()
            self.process = process
        } catch {
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
                guard let self, !self.stopped else { return }
                self.launch()
            }
        }
    }

    private func consume(_ data: Data) {
        buffer.append(data)
        while let newline = buffer.firstIndex(of: 0x0A) {
            let line = buffer.subdata(in: buffer.startIndex..<newline)
            buffer.removeSubrange(buffer.startIndex...newline)
            guard line != lastLine else { continue }
            lastLine = line
            onUpdate?(try? JSONDecoder().decode(NowPlayingSnapshot.self, from: line))
        }
    }

    // macOS only answers now-playing queries from Apple-signed processes, so the query runs inside osascript.
    private static let helperScript = #"""
    ObjC.import('Foundation');

    function run() {
      $.NSBundle.bundleWithPath('/System/Library/PrivateFrameworks/MediaRemote.framework/').load;
      const Request = $.NSClassFromString('MRNowPlayingRequest');
      const stdout = $.NSFileHandle.fileHandleWithStandardOutput;
      const K = 'kMRMediaRemoteNowPlayingInfo';

      const str = (info, k) => { try { const v = ObjC.unwrap(info.valueForKey(K + k)); return typeof v === 'string' ? v : ''; } catch (e) { return ''; } };
      const num = (info, k) => { try { const v = ObjC.unwrap(info.valueForKey(K + k)); return typeof v === 'number' && isFinite(v) ? v : 0; } catch (e) { return 0; } };

      // Exits after a while so the app restarts it with a clean heap.
      for (let i = 0; i < 2400; i++) {
        let o = {};
        try {
          const info = Request.localNowPlayingItem.nowPlayingInfo;
          const title = str(info, 'Title');
          if (title) {
            let ts = 0;
            try { ts = info.valueForKey(K + 'Timestamp').timeIntervalSince1970; } catch (e) {}
            let app = '';
            try { app = ObjC.unwrap(Request.localNowPlayingPlayerPath.client.bundleIdentifier) || ''; } catch (e) {}
            o = {
              title: title, artist: str(info, 'Artist'), album: str(info, 'Album'),
              duration: num(info, 'Duration'), elapsed: num(info, 'ElapsedTime'),
              rate: num(info, 'PlaybackRate'), timestamp: ts, app: app
            };
          }
        } catch (e) {}
        // A failed write means the app is gone, which ends this script.
        stdout.writeData($(JSON.stringify(o) + '\n').dataUsingEncoding($.NSUTF8StringEncoding));
        delay(0.5);
      }
    }
    """#
}
