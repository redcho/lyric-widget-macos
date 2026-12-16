import SwiftUI

struct LyricsView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var settings: AppSettings
    @ObservedObject var interaction: WidgetInteraction
    var openSettings: () -> Void

    var body: some View {
        ZStack {
            ZStack {
                RoundedRectangle(cornerRadius: settings.cornerRadius, style: .continuous)
                    .fill(Color(hex: settings.backgroundColor).opacity(backgroundOpacity))

                content
                    .foregroundStyle(Color(hex: settings.textColor))
                    .shadow(color: .black.opacity(settings.textShadow ? 0.65 : 0), radius: 3, y: 1)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
            }
            .opacity(hidden ? 0 : 1)
            .animation(.easeInOut(duration: 0.25), value: hidden)

            if !settings.locked {
                editingChrome
            }
            if !settings.locked || interaction.hovering {
                controls
            }
        }
        .animation(.easeInOut(duration: 0.15), value: interaction.hovering)
        .animation(.easeInOut(duration: 0.2), value: settings.locked)
    }

    // While unlocked the widget must stay visible enough to grab.
    private var backgroundOpacity: Double {
        settings.locked ? settings.backgroundOpacity : max(settings.backgroundOpacity, 0.25)
    }

    private var hidden: Bool {
        guard settings.locked, settings.hideWithoutLyrics else { return false }
        switch model.lyrics {
        case .synced, .plain: return false
        default: return true
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.lyrics {
        case .synced(let lines):
            if settings.currentLineOnly {
                CurrentLine(text: lineText(lines), index: model.currentIndex, settings: settings)
            } else {
                ScrollingLines(lines: lines, current: model.currentIndex, highlight: true, settings: settings)
                    .id(model.track?.title)
            }
        case .plain(let lines):
            ScrollingLines(lines: lines, current: model.currentIndex, highlight: false, settings: settings)
                .id(model.track?.title)
        case .loading:
            TrackInfo(track: model.track, note: nil, settings: settings)
        case .instrumental:
            TrackInfo(track: model.track, note: "Instrumental", settings: settings)
        case .notFound:
            TrackInfo(track: model.track, note: "No lyrics found", settings: settings)
        case .idle:
            TrackInfo(track: nil, note: "Nothing playing", settings: settings)
        }
    }

    private func lineText(_ lines: [LyricLine]) -> String {
        guard lines.indices.contains(model.currentIndex) else { return "♪" }
        let text = lines[model.currentIndex].text
        return text.isEmpty ? "♪" : text
    }

    private var editingChrome: some View {
        ZStack {
            DragArea()
            RoundedRectangle(cornerRadius: settings.cornerRadius, style: .continuous)
                .strokeBorder(.white.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                .allowsHitTesting(false)

            Image(systemName: "arrow.up.left.and.arrow.down.right")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.white.opacity(0.9))
                .frame(width: Controls.height, height: Controls.height)
                .background(.black.opacity(0.45), in: Circle())
                .overlay(ResizeGrip())
                .help("Drag to resize")
                .padding(Controls.padding)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
        }
    }

    /// Shown while unlocked, and on hover while locked so the lock can always be undone from the widget.
    private var controls: some View {
        HStack(spacing: Controls.spacing) {
            Button(action: openSettings) {
                Image(systemName: "gearshape.fill")
                    .frame(width: Controls.height, height: Controls.height)
                    .background(.black.opacity(0.45), in: Circle())
                    .contentShape(Circle())
            }
            .help("Settings")

            Button {
                settings.locked.toggle()
            } label: {
                Label(settings.locked ? "Unlock" : "Lock", systemImage: settings.locked ? "lock.open.fill" : "lock.fill")
                    .frame(width: Controls.lockWidth, height: Controls.height)
                    .background(.black.opacity(0.45), in: Capsule())
                    .contentShape(Capsule())
            }
            .help(settings.locked ? "Unlock to move or resize" : "Lock in place; clicks pass through to what is behind")
        }
        .buttonStyle(.plain)
        .font(.system(size: 11, weight: .semibold))
        .foregroundStyle(.white.opacity(0.95))
        .padding(Controls.padding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
    }
}

private struct CurrentLine: View {
    let text: String
    let index: Int
    @ObservedObject var settings: AppSettings

    var body: some View {
        ZStack {
            Text(text)
                .font(settings.font)
                .multilineTextAlignment(settings.textAlignment)
                .minimumScaleFactor(0.5)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: settings.frameAlignment)
                .id(index)
                .transition(.asymmetric(
                    insertion: .move(edge: .bottom).combined(with: .opacity),
                    removal: .move(edge: .top).combined(with: .opacity)
                ))
        }
        .animation(.easeInOut(duration: 0.35), value: index)
        .clipped()
    }
}

private struct ScrollingLines: View {
    let lines: [LyricLine]
    let current: Int
    let highlight: Bool
    @ObservedObject var settings: AppSettings

    var body: some View {
        GeometryReader { geometry in
            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: settings.fontSize * 0.4) {
                        ForEach(lines) { line in
                            Text(line.text.isEmpty ? "♪" : line.text)
                                .font(settings.font)
                                .multilineTextAlignment(settings.textAlignment)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: settings.frameAlignment)
                                .opacity(!highlight || line.id == current ? 1 : settings.otherLinesOpacity)
                                .id(line.id)
                        }
                    }
                    // Lets the first and last lines reach the middle.
                    .padding(.vertical, geometry.size.height / 2)
                    .animation(.easeInOut(duration: 0.3), value: current)
                }
                .scrollDisabled(true)
                .onAppear { proxy.scrollTo(max(current, 0), anchor: .center) }
                .onChange(of: current) { _, index in
                    withAnimation(.easeInOut(duration: 0.45)) {
                        proxy.scrollTo(max(index, 0), anchor: .center)
                    }
                }
                .onChange(of: geometry.size) { _, _ in
                    proxy.scrollTo(max(current, 0), anchor: .center)
                }
            }
        }
        .mask(
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0),
                    .init(color: .black, location: 0.22),
                    .init(color: .black, location: 0.78),
                    .init(color: .clear, location: 1),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }
}

private struct TrackInfo: View {
    let track: Track?
    let note: String?
    @ObservedObject var settings: AppSettings

    var body: some View {
        VStack(spacing: 4) {
            if let track {
                Text(track.title)
                    .font(settings.font(scale: 0.7))
                    .lineLimit(2)
                if !track.artist.isEmpty {
                    Text(track.artist)
                        .font(settings.font(scale: 0.5))
                        .opacity(0.75)
                        .lineLimit(1)
                }
            }
            if let note {
                Text(note)
                    .font(settings.font(scale: track == nil ? 0.6 : 0.45))
                    .opacity(0.6)
            }
        }
        .multilineTextAlignment(settings.textAlignment)
        .minimumScaleFactor(0.6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: settings.frameAlignment)
    }
}
