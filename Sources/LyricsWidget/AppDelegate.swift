import AppKit
import Combine
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let settings = AppSettings()
    private lazy var model = AppModel(settings: settings, library: LyricsLibrary())
    private var panel: OverlayPanel!
    private var statusItem: NSStatusItem!
    private let interaction = WidgetInteraction()
    private var pointerTimer: Timer?
    private var settingsWindow: NSWindow?
    private var observers = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        let view = LyricsView(model: model, settings: settings, interaction: interaction) { [weak self] in self?.showSettings() }
        panel = OverlayPanel(rootView: view)
        if !panel.setFrameUsingName("LyricsPanel") { panel.placeAtDefaultPosition() }
        panel.setFrameAutosaveName("LyricsPanel")

        settings.$alwaysOnTop.sink { [weak self] onTop in
            self?.panel.level = onTop ? .statusBar : .normal
        }.store(in: &observers)
        settings.$locked.sink { [weak self] locked in
            self?.lockChanged(locked)
        }.store(in: &observers)

        NSApp.mainMenu = Self.mainMenu()

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "music.note.list", accessibilityDescription: "Lyrics Widget")
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        panel.orderFrontRegardless()
        model.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        model.stop()
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        let title = model.track.map { $0.artist.isEmpty ? $0.title : "\($0.title) — \($0.artist)" } ?? "Nothing playing"
        let nowPlaying = NSMenuItem(title: title.count > 60 ? title.prefix(59) + "…" : title, action: nil, keyEquivalent: "")
        nowPlaying.isEnabled = false
        menu.addItem(nowPlaying)
        menu.addItem(.separator())

        menu.addItem(item("Show Widget", #selector(toggleVisible), checked: panel.isVisible))
        menu.addItem(item("Always on Top", #selector(toggleOnTop), checked: settings.alwaysOnTop))
        menu.addItem(item("Lock in Place", #selector(toggleLocked), checked: settings.locked, key: "l"))
        menu.addItem(item("Reset Position", #selector(resetPosition)))
        menu.addItem(.separator())

        if model.track != nil {
            menu.addItem(item("This Song: Lyrics Earlier (0.25 s)", #selector(lyricsEarlier)))
            menu.addItem(item("This Song: Lyrics Later (0.25 s)", #selector(lyricsLater)))
            if model.songOffset != 0 {
                menu.addItem(item(String(format: "This Song: Reset Timing (%+.2f s)", model.songOffset), #selector(resetTiming)))
            }
            menu.addItem(.separator())
        }

        menu.addItem(item("Settings…", #selector(showSettings), key: ","))
        menu.addItem(NSMenuItem(title: "Quit Lyrics Widget", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    private func lockChanged(_ locked: Bool) {
        pointerTimer?.invalidate()
        pointerTimer = nil
        guard locked else {
            panel.ignoresMouseEvents = false
            interaction.hovering = false
            return
        }
        // A click-through window gets no mouse events, so hover is polled.
        let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.trackPointer() }
        }
        RunLoop.main.add(timer, forMode: .common)
        pointerTimer = timer
        trackPointer()
    }

    private func trackPointer() {
        let mouse = NSEvent.mouseLocation
        let hovering = panel.isVisible && panel.frame.contains(mouse)
        if interaction.hovering != hovering { interaction.hovering = hovering }
        panel.ignoresMouseEvents = !(hovering && panel.controlsRegion.contains(mouse))
    }

    // Never shown, since the app has no Dock icon, but text fields need it for copy, paste and undo shortcuts.
    private static func mainMenu() -> NSMenu {
        let main = NSMenu()
        func attach(_ submenu: NSMenu) {
            let item = NSMenuItem()
            item.submenu = submenu
            main.addItem(item)
        }

        let app = NSMenu()
        app.addItem(withTitle: "Quit Lyrics Widget", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        attach(app)

        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        attach(edit)

        let window = NSMenu(title: "Window")
        window.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        attach(window)
        return main
    }

    private func item(_ title: String, _ action: Selector, checked: Bool = false, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        item.state = checked ? .on : .off
        return item
    }

    @objc private func toggleVisible() {
        if panel.isVisible { panel.orderOut(nil) } else { panel.orderFrontRegardless() }
    }

    @objc private func toggleOnTop() { settings.alwaysOnTop.toggle() }
    @objc private func toggleLocked() { settings.locked.toggle() }
    @objc private func lyricsEarlier() { model.setSongOffset(model.songOffset + 0.25) }
    @objc private func lyricsLater() { model.setSongOffset(model.songOffset - 0.25) }
    @objc private func resetTiming() { model.setSongOffset(0) }

    @objc private func resetPosition() {
        panel.placeAtDefaultPosition()
        panel.orderFrontRegardless()
    }

    @objc private func showSettings() {
        if settingsWindow == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(settings: settings, model: model)))
            window.title = "Lyrics Widget Settings"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
}
