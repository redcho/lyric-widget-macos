<p align="center">
  <img src="icon/AppIcon.png" width="128" alt="Lyrics Widget icon">
</p>

<h1 align="center">Lyrics Widget</h1>

<p align="center">
  A small native macOS widget that floats time-synced lyrics on top of everything,<br>
  in step with whatever you are playing.
</p>

It was built for YouTube Music running in Chrome, but it follows any player that reports to
macOS's Now Playing (the same information the media keys and Control Centre use).

## Features

- Floats above all windows, on every Space, including over full-screen apps
- Lock it in place and clicks pass straight through to whatever is behind it
- Finds synced lyrics automatically from [LRCLIB](https://lrclib.net)
- When a match is wrong or missing: search for the right one, paste a link or the lyrics, or open a `.lrc` file
- Per-song timing adjustment for tracks that start early or late
- Your fixes are saved as plain JSON files, one per song, and reused next time
- Font, size, weight, colour, background and opacity are adjustable
- Lives in the menu bar: no Dock icon, no account, no browser extension

## Install

1. Download `LyricsWidget.zip` from the [latest release](https://github.com/redcho/lyric-widget-macos/releases/latest).
2. Unzip it and move `LyricsWidget.app` to your Applications folder.
3. Open it. The app is not notarized by Apple, so the first launch is blocked: go to
   **System Settings → Privacy & Security**, scroll down, and click **Open Anyway**.

Requires macOS 14 or later. Runs on Apple silicon and Intel.

## Build from source

You need the Xcode Command Line Tools (`xcode-select --install`). Xcode itself is not required.

```bash
git clone https://github.com/redcho/lyric-widget-macos.git
cd lyric-widget-macos
./build.sh
open build/LyricsWidget.app
```

## Using it

Play something. The widget shows the lyrics and highlights the current line.

| To | Do this |
|---|---|
| Move it | Drag it while unlocked |
| Resize it | Drag the handle in its bottom-right corner |
| Lock it | Click **Lock**. It becomes click-through and the controls disappear |
| Unlock it | Hover over it and click **Unlock**, or use the menu bar icon |
| Change how it looks | Gear button → **App** tab |
| Fix lyrics or timing for the current song | Gear button → **Lyrics** tab |

Saved lyrics and timings live in `~/Library/Application Support/LyricsWidget/Songs/`. Copy that
folder to another Mac to take them with you.

## How it works

- **What is playing:** macOS only answers Now Playing queries from Apple-signed processes, so the
  app runs a small `osascript` helper that reads the title, artist and playback position through
  the MediaRemote framework and streams them back.
- **Lyrics:** looked up on LRCLIB by title, artist, album and length, then cached. A match is only
  accepted if its length is within three seconds of the track, since timings from another version drift.
- **The window:** a borderless, non-activating panel written in Swift with SwiftUI and AppKit.

## Privacy

To find lyrics, the app sends the title, artist, album and length of the current track to
lrclib.net. If you paste a link, it fetches that link. Nothing else leaves your Mac, and there is
no analytics or tracking.

## Limitations

- Reading Now Playing relies on a private macOS framework, so a future macOS update could break it.
- Developed and tested on macOS 26.5. Older versions down to macOS 14 should work but are untested.
- Lyrics coverage depends on LRCLIB. Mainstream music is well covered; niche tracks less so.

## Credits and licence

Lyrics come from [LRCLIB](https://lrclib.net) and its contributors. Lyrics belong to their
respective owners; none are included in this repository.

This project is not affiliated with YouTube or Google.

Released under the [GNU General Public License v3.0](LICENSE).
