# LyricsWidget

A small native macOS app: a floating, always-on-top widget that shows time-synced lyrics for whatever
is playing (built around YouTube Music running as a Chrome app, but it follows any player that
reports to the system). Menu-bar only, no Dock icon.

Open source (GPL-3.0) at https://github.com/redcho/lyric-widget-macos. The repository is public:
never commit personal data, absolute paths from a developer's machine, or song lyrics.

`CLAUDE.md` and `GEMINI.md` are the same document. When you change one, copy it over the other.

## Build and run

Only the Xcode Command Line Tools are installed (no Xcode), so this is a plain Swift package.

```bash
./build.sh                      # universal build/LyricsWidget.app, ad-hoc signed
open build/LyricsWidget.app
swift build -c release          # quick compile check, arm64 only
swift icon/make-icon.swift      # redraw icon/AppIcon.icns and AppIcon.png, then run build.sh
```

`build.sh` builds arm64 and x86_64 separately and joins them with `lipo`, because SwiftPM's
multi-arch build needs Xcode. The bundle is assembled by hand from `Info.plist` and the icon.

Constraints that follow from having no Xcode:
- Swift 5 language mode (`swift-tools-version:5.9`), macOS 14+.
- No Swift macros: use `ObservableObject`/`@Published`, not `@Observable`, and no `#Preview`.
- No asset catalogs or SwiftPM resources. Anything bundled is copied in by `build.sh`.

## How it works

| File | Role |
|---|---|
| `main.swift`, `AppDelegate.swift` | App start, menu bar item and its menu, settings window, lock handling |
| `NowPlayingMonitor.swift` | Reads the system now-playing info |
| `AppModel.swift` | Current track, lyrics state, current line index, per-song offset |
| `LyricsService.swift` | LRCLIB lookup, search, paste/link import, LRC parser, title clean-up |
| `LyricsLibrary.swift` | The user's saved lyrics and timings, one JSON file per song |
| `OverlayPanel.swift` | The floating panel, drag area, resize grip |
| `LyricsView.swift` | The widget's SwiftUI content |
| `SettingsView.swift`, `LyricsTab.swift` | Settings window: "Lyrics" tab and "App" tab |
| `AppSettings.swift` | Appearance and behaviour settings, stored in UserDefaults |

### Now playing

macOS (15.4 and later) only answers MediaRemote now-playing queries from Apple-signed processes.
So `NowPlayingMonitor` runs a long-lived `/usr/bin/osascript -l JavaScript` helper that loads the
private MediaRemote framework, reads `MRNowPlayingRequest`, and prints one JSON line every 0.5 s.
The app reads the lines, ignores repeats, and restarts the helper when it exits (it exits on purpose
every 20 minutes to keep its memory small, and when the app's pipe closes).

This needs no extension and no permission prompt. It relies on a private API, so it is the first
thing to check if the widget stops following playback after a macOS update. Confirmed on macOS 26.5.
The fallback would be a Chrome extension pushing the player state to the app over localhost.

The position is extrapolated: `elapsed + (now - timestamp) * rate`. A 0.1 s timer (running only
while playing) picks the current line by binary search.

### Lyrics

Lookup order for a track (identified by title + artist):
1. `LyricsLibrary`: lyrics the user assigned. Files in `~/Library/Application Support/LyricsWidget/Songs/`.
2. Cache of earlier automatic results in `~/Library/Caches/LyricsWidget/`.
3. LRCLIB (`lrclib.net/api`, free, no key): exact `get`, then `search` fallbacks.

Automatic matches must be within 3 s of the track's length, because another version's timings drift.
A library record can hold assigned lyrics, a per-song timing offset, or both. A record with neither
is deleted. The per-song offset is added to the global offset from the App tab.

Track changes wait 0.7 s before looking anything up, because Chrome publishes a new track's title,
artist and duration in separate updates.

### Widget window

- Borderless non-activating `NSPanel` at `.statusBar` level, on all Spaces and over full-screen apps.
- "Locked" means click-through (`ignoresMouseEvents`). A click-through window gets no mouse events,
  so `AppDelegate` polls the pointer every 0.1 s while locked: hovering reveals the gear and Unlock
  buttons, and only that corner (`Controls.regionSize`) takes clicks.
- SwiftUI content does not drag a borderless window, hence `DragArea` (`performDrag`) and `ResizeGrip`.
- The app is `LSUIElement`, so there is no visible menu bar. `AppDelegate.mainMenu()` still installs
  an Edit menu, otherwise copy/paste/undo shortcuts do not work in the settings text fields.

## Testing changes

The screen-control tools cannot see a menu-bar-only app. To look at the UI and click things, make a
temporary copy of the bundle with `LSUIElement` removed and its own bundle identifier and
`CFBundleName` (for example `LyricsWidgetTest`), re-sign it ad hoc, and drive that copy. The data
folder is named after `CFBundleName`, so the copy does not touch the user's saved songs. Delete the
copy, its defaults domain and its Application Support folder afterwards.

Things that cannot be exercised that way: anything depending on the real pointer (hover-to-unlock)
and real keyboard shortcuts. Say so rather than claiming they were tested.

`LyricsService.swift` has no UI dependencies and can be compiled on its own with a small `main.swift`
to test lookups from the command line.

## Conventions

- Comments: few, one line, only for what the code cannot say (a gotcha, a deliberate deviation).
- Keep `README.md` in step with user-visible changes. No other docs unless asked.
- Commit or push only when asked.

## Releases

The app is not notarized, so users get it as a zip from GitHub Releases and approve it once with
"Open Anyway" in Privacy & Security. To publish one, bump the version in `Info.plist` and in
`LyricsService.userAgent`, then:

```bash
./build.sh
ditto -c -k --keepParent build/LyricsWidget.app LyricsWidget.zip
gh release create v0.1 LyricsWidget.zip --title "v0.1" --generate-notes
```
