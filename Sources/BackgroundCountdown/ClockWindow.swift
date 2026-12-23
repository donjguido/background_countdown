import AppKit
import SwiftUI
import CountdownCore

/// What a clock window asks the app to do.
@MainActor
protocol ClockWindowDelegate: AnyObject {
    func clockWindowDidMoveOrResize(_ controller: ClockWindowController)
    func clockWindowWantsEditor(_ controller: ClockWindowController)
    func clockWindowMenu(_ controller: ClockWindowController) -> NSMenu
}

/// A borderless panel that never takes keyboard focus away from the app you're using.
final class ClockPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Converts between the settings file's coordinates and macOS screen coordinates.
/// In the file, x and y are measured in points from the top-left corner of the main display,
/// which is easier for people (and Claude) to reason about than macOS's bottom-left origin.
@MainActor
enum ScreenGeometry {
    static var mainFrame: NSRect {
        NSScreen.screens.first?.frame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
    }

    static var mainVisibleFrame: NSRect {
        NSScreen.screens.first?.visibleFrame ?? mainFrame
    }

    static func frame(x: Double, y: Double, width: Double, height: Double) -> NSRect {
        let ref = mainFrame
        return NSRect(x: ref.minX + x, y: ref.maxY - y - height, width: width, height: height)
    }

    static func topLeft(of frame: NSRect) -> (x: Double, y: Double) {
        let ref = mainFrame
        return (Double(frame.minX - ref.minX), Double(ref.maxY - frame.maxY))
    }

    /// Pulls a clock back onto a screen if it would otherwise be lost off the edge
    /// (for example after unplugging an external display).
    static func keepOnScreen(_ frame: NSRect) -> NSRect {
        for screen in NSScreen.screens {
            let overlap = frame.intersection(screen.visibleFrame)
            if overlap.width >= 60 && overlap.height >= 40 { return frame }
        }
        let visible = mainVisibleFrame
        var f = frame
        f.origin.x = min(max(f.minX, visible.minX), visible.maxX - f.width)
        f.origin.y = min(max(f.minY, visible.minY), visible.maxY - f.height)
        return f
    }

    /// Where the menu bar ends, measured from the top of the main display.
    static var topInset: Double {
        Double(mainFrame.maxY - mainVisibleFrame.maxY)
    }
}

@MainActor
final class ClockWindowController {
    let id: String
    let model: ClockModel
    let panel: ClockPanel
    weak var delegate: ClockWindowDelegate?
    var lastAnimation = Date.distantPast

    private let interaction: InteractionView

    init(id: String, model: ClockModel, time: TimeSource, frame: NSRect, delegate: ClockWindowDelegate) {
        self.id = id
        self.model = model
        self.delegate = delegate

        let panel = ClockPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                               backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.level = ClockWindowController.level(locked: model.settings.locked)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]

        let container = NSView(frame: NSRect(origin: .zero, size: frame.size))
        container.autoresizingMask = [.width, .height]

        let hosting = NSHostingView(rootView: ClockRootView(model: model, time: time))
        hosting.frame = container.bounds
        hosting.autoresizingMask = [.width, .height]
        container.addSubview(hosting)

        let interaction = InteractionView(frame: container.bounds)
        interaction.autoresizingMask = [.width, .height]
        container.addSubview(interaction)
        panel.contentView = container

        self.panel = panel
        self.interaction = interaction
        interaction.controller = self
        applyLock()
        panel.orderFrontRegardless()
    }

    func update(spec: ClockSpec, settings: AppSettings, fallbackColor: RGB, frame: NSRect) {
        if model.spec != spec { model.spec = spec }
        if model.settings != settings { model.settings = settings }
        if model.fallbackColor != fallbackColor { model.fallbackColor = fallbackColor }
        if !interaction.isDragging && panel.frame != frame {
            panel.setFrame(frame, display: true)
        }
        applyLock()
        if !panel.isVisible { panel.orderFrontRegardless() }
    }

    /// Normally the clocks sit on the wallpaper: under the desktop icons and every window,
    /// with clicks passing straight through. While arranging, they rise just above the icons
    /// (still under every window) so they can be dragged and resized.
    static func level(locked: Bool) -> NSWindow.Level {
        let key: CGWindowLevelKey = locked ? .desktopWindow : .desktopIconWindow
        return NSWindow.Level(rawValue: Int(CGWindowLevelForKey(key)) + 1)
    }

    private func applyLock() {
        let locked = model.settings.locked
        panel.ignoresMouseEvents = locked
        let level = ClockWindowController.level(locked: locked)
        if panel.level != level { panel.level = level }
    }

    func close() {
        panel.orderOut(nil)
        panel.close()
    }

    // Called by the interaction view.

    func finishedDragging() { delegate?.clockWindowDidMoveOrResize(self) }
    func wantsEditor() { delegate?.clockWindowWantsEditor(self) }

    func showMenu(for event: NSEvent, in view: NSView) {
        guard let menu = delegate?.clockWindowMenu(self) else { return }
        NSMenu.popUpContextMenu(menu, with: event, for: view)
    }

    func clicked() {
        model.playAnimation()
        lastAnimation = Date()
    }
}

/// Sits on top of the clock and turns mouse actions into moving, resizing, menus and animations.
final class InteractionView: NSView {
    weak var controller: ClockWindowController?

    private(set) var isDragging = false
    private var startMouse = NSPoint.zero
    private var startFrame = NSRect.zero
    private var resizing = false
    private var moved = false

    private var gripRect: NSRect {
        NSRect(x: bounds.width - 34, y: 0, width: 34, height: 34)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? {
        // Take every click inside the clock; the SwiftUI view underneath is only for drawing.
        frame.contains(point) ? self : nil
    }

    override func resetCursorRects() {
        addCursorRect(gripRect, cursor: .crosshair)
        addCursorRect(bounds, cursor: .openHand)
    }

    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.control) {
            controller?.showMenu(for: event, in: self)
            return
        }
        guard let window else { return }
        isDragging = true
        moved = false
        startMouse = NSEvent.mouseLocation
        startFrame = window.frame
        resizing = gripRect.contains(convert(event.locationInWindow, from: nil))
        if !resizing { NSCursor.closedHand.set() }
    }

    override func mouseDragged(with event: NSEvent) {
        guard isDragging, let window else { return }
        let mouse = NSEvent.mouseLocation
        let dx = mouse.x - startMouse.x
        let dy = mouse.y - startMouse.y
        if abs(dx) + abs(dy) > 3 { moved = true }
        guard moved else { return }

        if resizing {
            // Keep the shape; follow whichever direction the mouse moved more.
            let ratio = startFrame.width / max(startFrame.height, 1)
            let byX = startFrame.width + dx
            let byY = (startFrame.height - dy) * ratio
            let target = abs(dx) >= abs(dy * ratio) ? byX : byY
            let width = min(max(target, 120), 1600)
            let height = width / ratio
            window.setFrame(NSRect(x: startFrame.minX, y: startFrame.maxY - height, width: width, height: height),
                            display: true)
        } else {
            window.setFrameOrigin(NSPoint(x: startFrame.minX + dx, y: startFrame.minY + dy))
        }
    }

    override func mouseUp(with event: NSEvent) {
        guard isDragging else { return }
        isDragging = false
        window?.invalidateCursorRects(for: self)
        if moved {
            controller?.finishedDragging()
        } else if event.clickCount >= 2 {
            controller?.wantsEditor()
        } else {
            controller?.clicked()
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        controller?.showMenu(for: event, in: self)
    }
}
