import AppKit
import SwiftUI

final class OverlayPanel: NSPanel {
    init<Content: View>(rootView: Content) {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 680, height: 170),
            styleMask: [.borderless, .nonactivatingPanel, .resizable],
            backing: .buffered,
            defer: false
        )
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        minSize = NSSize(width: 220, height: 56)
        contentView = NSHostingView(rootView: rootView)
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    /// Screen area of the top-right controls, the only part that takes clicks while locked.
    var controlsRegion: NSRect {
        let size = Controls.regionSize
        return NSRect(x: frame.maxX - size.width, y: frame.maxY - size.height, width: size.width, height: size.height)
    }

    func placeAtDefaultPosition() {
        guard let screen = NSScreen.main?.visibleFrame else { return }
        let size = NSSize(width: 680, height: 170)
        setFrame(NSRect(x: screen.midX - size.width / 2, y: screen.minY + 80, width: size.width, height: size.height), display: true)
    }
}

/// Pointer state the views cannot observe themselves while the panel is click-through.
final class WidgetInteraction: ObservableObject {
    @Published var hovering = false
}

/// Layout of the top-right controls, shared by the view and the panel's clickable region.
enum Controls {
    static let padding: CGFloat = 6
    static let spacing: CGFloat = 6
    static let height: CGFloat = 22
    static let lockWidth: CGFloat = 78

    static var regionSize: CGSize {
        CGSize(width: padding * 2 + height + spacing + lockWidth, height: padding * 2 + height)
    }
}

/// Lets the widget be dragged by its body; SwiftUI content does not move a borderless window on its own.
struct DragArea: NSViewRepresentable {
    final class View: NSView {
        override func mouseDown(with event: NSEvent) {
            window?.performDrag(with: event)
        }
    }

    func makeNSView(context: Context) -> View { View() }
    func updateNSView(_ view: View, context: Context) {}
}

/// Bottom-right handle that resizes the widget, keeping its top-left corner in place.
struct ResizeGrip: NSViewRepresentable {
    final class View: NSView {
        private var startFrame = NSRect.zero
        private var startMouse = NSPoint.zero

        override func mouseDown(with event: NSEvent) {
            guard let window else { return }
            startFrame = window.frame
            startMouse = window.convertPoint(toScreen: event.locationInWindow)
        }

        override func mouseDragged(with event: NSEvent) {
            guard let window else { return }
            let mouse = window.convertPoint(toScreen: event.locationInWindow)
            let width = max(window.minSize.width, startFrame.width + mouse.x - startMouse.x)
            let height = max(window.minSize.height, startFrame.height - (mouse.y - startMouse.y))
            window.setFrame(NSRect(x: startFrame.minX, y: startFrame.maxY - height, width: width, height: height), display: true)
        }
    }

    func makeNSView(context: Context) -> View { View() }
    func updateNSView(_ view: View, context: Context) {}
}
