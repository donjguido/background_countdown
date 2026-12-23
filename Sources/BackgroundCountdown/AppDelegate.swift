import AppKit
import ServiceManagement
import CountdownCore

/// Carries a clock id and a value through a menu item.
final class MenuPayload: NSObject {
    let id: String
    let value: String
    init(id: String, value: String = "") {
        self.id = id
        self.value = value
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, ClockWindowDelegate {
    private let file: ConfigFile
    private var document = ConfigDocument()
    private var problem: String?
    /// True while the file on disk can't be read; the app then leaves it alone rather than overwrite it.
    private var fileIsBroken = false
    private var warnings: [String] = []
    private var firstRun = false

    private let time = TimeSource()
    private let calculator = CountdownCalculator()
    private var controllers: [String: ClockWindowController] = [:]
    private var visibleIDs: [String] = []
    private var editors: [EditorWindowController] = []

    private var statusItem: NSStatusItem?
    private var timers: [Timer] = []

    private let welcomeAllowed: Bool

    init(fileURL: URL = ConfigFile.defaultURL, showWelcome: Bool = true) {
        file = ConfigFile(url: fileURL)
        welcomeAllowed = showWelcome
        super.init()
    }

    // MARK: - Start up

    func applicationDidFinishLaunching(_ notification: Notification) {
        loadFromDisk()
        buildStatusItem()

        timers = [
            Timer(timeInterval: 1.0, target: self, selector: #selector(tick), userInfo: nil, repeats: true),
            Timer(timeInterval: 0.08, target: self, selector: #selector(trackMouse), userInfo: nil, repeats: true),
            Timer(timeInterval: 1.0, target: self, selector: #selector(checkFile), userInfo: nil, repeats: true)
        ]
        for timer in timers {
            timer.tolerance = 0.05
            RunLoop.main.add(timer, forMode: .common)
        }

        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged),
                                               name: NSApplication.didChangeScreenParametersNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(tick),
                                                          name: NSWorkspace.didWakeNotification, object: nil)

        if firstRun && welcomeAllowed {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in self?.showWelcome() }
        }
    }

    // MARK: - The settings file

    private var today: String { calculator.parser.format(Date(), withTime: false) }

    private func loadFromDisk() {
        switch file.load() {
        case .missing:
            document = ConfigDocument.starter(today: Date(), calculator: calculator)
            problem = nil
            fileIsBroken = false
            firstRun = true
            save()
        case .loaded(let result):
            document = result.document
            warnings = result.warnings
            problem = nil
            fileIsBroken = false
            if document.fillInMissing(today: today) { save() }
        case .broken(let message):
            // Keep showing the last good clocks until the file is fixed.
            problem = message
            fileIsBroken = true
        }
        sync()
        refreshStatusIcon()
    }

    private func save() {
        // Never overwrite a file someone is halfway through fixing.
        guard !fileIsBroken else { return }
        do {
            try file.save(document)
        } catch {
            problem = "Couldn’t save the settings file: \(error.localizedDescription)"
            refreshStatusIcon()
        }
    }

    @objc private func checkFile() {
        if file.changedOnDisk() { loadFromDisk() }
    }

    // MARK: - Keeping windows in step with the file

    private func shouldShow(_ clock: ClockSpec) -> Bool {
        guard document.settings.showClocks, !clock.isHidden else { return false }
        if document.settings.hideFinished, calculator.phase(for: clock, now: time.now) == .over { return false }
        return true
    }

    private func sync() {
        placeNewClocks()
        var wanted: [String] = []
        for (index, clock) in document.clocks.enumerated() {
            guard let id = clock.id, shouldShow(clock) else { continue }
            wanted.append(id)
            let frame = frameFor(clock)
            let fallback = ColorSpec.fallback(index: index)
            if let controller = controllers[id] {
                controller.update(spec: clock, settings: document.settings, fallbackColor: fallback, frame: frame)
            } else {
                let model = ClockModel(spec: clock, settings: document.settings, fallbackColor: fallback)
                controllers[id] = ClockWindowController(id: id, model: model, time: time, frame: frame, delegate: self)
            }
        }
        for (id, controller) in controllers where !wanted.contains(id) {
            controller.close()
            controllers.removeValue(forKey: id)
        }
        visibleIDs = wanted
    }

    private func frameFor(_ clock: ClockSpec) -> NSRect {
        let f = ScreenGeometry.frame(x: clock.x ?? 40, y: clock.y ?? 60, width: clock.width, height: clock.height)
        return ScreenGeometry.keepOnScreen(f)
    }

    /// Gives clocks without a position a spot down the left side of the main display.
    private func placeNewClocks() {
        guard document.clocks.contains(where: { !$0.hasPosition }) else { return }
        let visible = ScreenGeometry.mainVisibleFrame
        let top = ScreenGeometry.topInset + 30
        let bottom = Double(visible.height) + ScreenGeometry.topInset - 20
        let taken = document.clocks.filter { $0.hasPosition }.map {
            NSRect(x: $0.x!, y: $0.y!, width: $0.width, height: $0.height)
        }
        var placed = taken
        var changed = false
        for i in document.clocks.indices where !document.clocks[i].hasPosition {
            let w = document.clocks[i].width
            let h = document.clocks[i].height
            var spot: NSRect?
            var x = 40.0
            search: while x + w < Double(visible.width) {
                var y = top
                while y + h < bottom {
                    let candidate = NSRect(x: x, y: y, width: w, height: h)
                    if !placed.contains(where: { $0.insetBy(dx: -8, dy: -8).intersects(candidate) }) {
                        spot = candidate
                        break search
                    }
                    y += 20
                }
                x += 40
            }
            let chosen = spot ?? NSRect(x: 40, y: top, width: w, height: h)
            document.clocks[i].x = Double(chosen.minX).rounded()
            document.clocks[i].y = Double(chosen.minY).rounded()
            placed.append(chosen)
            changed = true
        }
        if changed { save() }
    }

    @objc private func screensChanged() { sync() }

    @objc private func tick() {
        time.now = Date()
        // A clock may have just finished (and should hide) or a yearly one restarted.
        let wanted = document.clocks.compactMap { clock -> String? in
            guard let id = clock.id, shouldShow(clock) else { return nil }
            return id
        }
        if wanted != visibleIDs { sync() }
    }

    /// Plays the hover animation when the mouse arrives over a clock. Polling needs no special permission.
    @objc private func trackMouse() {
        let mouse = NSEvent.mouseLocation
        let topWindow = NSWindow.windowNumber(at: mouse, belowWindowWithWindowNumber: 0)
        let inset = StyleCanvas.margin
        for controller in controllers.values {
            let panel = controller.panel
            let scale = panel.frame.width / StyleCanvas.size(controller.model.spec.style).width
            var inside = panel.isVisible && panel.frame.insetBy(dx: inset * scale, dy: inset * scale).contains(mouse)
            // Ignore it when another app's window is covering the clock.
            if inside && !document.settings.locked && topWindow != panel.windowNumber { inside = false }
            if inside != controller.model.isHovered {
                controller.model.isHovered = inside
                if inside && Date().timeIntervalSince(controller.lastAnimation) > 1.2 {
                    controller.model.playAnimation()
                    controller.lastAnimation = Date()
                }
            }
        }
    }

    // MARK: - ClockWindowDelegate

    func clockWindowDidMoveOrResize(_ controller: ClockWindowController) {
        guard let index = document.index(ofClockWithID: controller.id) else { return }
        let frame = controller.panel.frame
        let origin = ScreenGeometry.topLeft(of: frame)
        document.clocks[index].x = origin.x.rounded()
        document.clocks[index].y = origin.y.rounded()
        document.clocks[index].width = Double(frame.width)
        save()
        sync()
    }

    func clockWindowWantsEditor(_ controller: ClockWindowController) {
        openEditor(forID: controller.id)
    }

    func clockWindowMenu(_ controller: ClockWindowController) -> NSMenu {
        let id = controller.id
        let spec = controller.model.spec
        let menu = NSMenu()

        menu.addItem(item("Edit “\(spec.title)”…", #selector(editClock(_:)), MenuPayload(id: id)))
        menu.addItem(.separator())

        let styleMenu = NSMenu()
        for style in ClockStyle.allCases {
            let i = item(style.displayName, #selector(setStyle(_:)), MenuPayload(id: id, value: style.rawValue))
            i.state = spec.style == style ? .on : .off
            styleMenu.addItem(i)
        }
        menu.addItem(submenu("Style", styleMenu))

        let colorMenu = NSMenu()
        for name in ["red", "coral", "orange", "amber", "yellow", "lime", "green", "teal", "sky", "blue", "indigo",
                     "purple", "pink", "gold", "gray", "white"] {
            let i = item(name.capitalized, #selector(setColor(_:)), MenuPayload(id: id, value: name))
            if let rgb = ColorSpec.parse(name) { i.image = swatch(rgb) }
            i.state = spec.colorText?.lowercased() == name ? .on : .off
            colorMenu.addItem(i)
        }
        colorMenu.addItem(.separator())
        colorMenu.addItem(item("Pick any colour…", #selector(editClock(_:)), MenuPayload(id: id)))
        menu.addItem(submenu("Colour", colorMenu))

        let cardMenu = NSMenu()
        for bg in ClockBackground.allCases {
            let i = item(bg.displayName, #selector(setBackground(_:)), MenuPayload(id: id, value: bg.rawValue))
            i.state = spec.background == bg ? .on : .off
            cardMenu.addItem(i)
        }
        menu.addItem(submenu("Card", cardMenu))

        let hoverMenu = NSMenu()
        let same = item("Same as other clocks", #selector(setClockHover(_:)), MenuPayload(id: id, value: ""))
        same.state = spec.hoverAnimation == nil ? .on : .off
        hoverMenu.addItem(same)
        hoverMenu.addItem(.separator())
        for anim in HoverAnimation.allCases {
            let i = item(anim.displayName, #selector(setClockHover(_:)), MenuPayload(id: id, value: anim.rawValue))
            i.state = spec.hoverAnimation == anim ? .on : .off
            hoverMenu.addItem(i)
        }
        menu.addItem(submenu("Animation", hoverMenu))

        menu.addItem(.separator())
        menu.addItem(item("Make bigger", #selector(resizeClock(_:)), MenuPayload(id: id, value: "1.15")))
        menu.addItem(item("Make smaller", #selector(resizeClock(_:)), MenuPayload(id: id, value: "0.87")))
        menu.addItem(item("Play animation", #selector(playClock(_:)), MenuPayload(id: id)))
        menu.addItem(.separator())
        menu.addItem(item("Hide this clock", #selector(hideClock(_:)), MenuPayload(id: id)))
        menu.addItem(item("Delete this clock…", #selector(deleteClock(_:)), MenuPayload(id: id)))
        menu.addItem(.separator())
        menu.addItem(item("Add a clock…", #selector(addClock), nil))
        menu.addItem(item("Done moving clocks", #selector(toggleLock), nil))
        return menu
    }

    // MARK: - Clock menu actions

    private func mutateClock(_ sender: Any?, _ change: (inout ClockSpec, String) -> Void) {
        guard let payload = (sender as? NSMenuItem)?.representedObject as? MenuPayload,
              let index = document.index(ofClockWithID: payload.id) else { return }
        change(&document.clocks[index], payload.value)
        save()
        sync()
    }

    @objc private func editClock(_ sender: NSMenuItem) {
        guard let payload = sender.representedObject as? MenuPayload else { return }
        openEditor(forID: payload.id)
    }

    @objc private func setStyle(_ sender: NSMenuItem) {
        mutateClock(sender) { clock, value in
            guard let style = ClockStyle(rawValue: value), style != clock.style else { return }
            let height = clock.height
            clock.style = style
            clock.width = min(max(height * style.aspectRatio, 120), 1600)
        }
    }

    @objc private func setColor(_ sender: NSMenuItem) {
        mutateClock(sender) { clock, value in clock.colorText = value }
    }

    @objc private func setBackground(_ sender: NSMenuItem) {
        mutateClock(sender) { clock, value in
            if let bg = ClockBackground(rawValue: value) { clock.background = bg }
        }
    }

    @objc private func setClockHover(_ sender: NSMenuItem) {
        mutateClock(sender) { clock, value in clock.hoverAnimation = HoverAnimation(rawValue: value) }
        if let payload = sender.representedObject as? MenuPayload {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
                self?.controllers[payload.id]?.clicked()
            }
        }
    }

    @objc private func resizeClock(_ sender: NSMenuItem) {
        mutateClock(sender) { clock, value in
            let factor = Double(value) ?? 1
            clock.width = min(max(clock.width * factor, 120), 1600)
        }
    }

    @objc private func playClock(_ sender: NSMenuItem) {
        guard let payload = sender.representedObject as? MenuPayload else { return }
        controllers[payload.id]?.clicked()
    }

    @objc private func hideClock(_ sender: NSMenuItem) {
        mutateClock(sender) { clock, _ in clock.isHidden = true }
    }

    @objc private func deleteClock(_ sender: NSMenuItem) {
        guard let payload = sender.representedObject as? MenuPayload,
              let index = document.index(ofClockWithID: payload.id) else { return }
        let title = document.clocks[index].title
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Delete “\(title)”?"
        alert.informativeText = "This removes the clock from your desktop and from the settings file. To keep it but take it off the desktop, choose Hide instead."
        alert.addButton(withTitle: "Delete")
        alert.addButton(withTitle: "Cancel")
        alert.alertStyle = .warning
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        if let i = document.index(ofClockWithID: payload.id) {
            document.clocks.remove(at: i)
            save()
            sync()
        }
    }

    // MARK: - Editor

    private func openEditor(forID id: String?) {
        if let existing = editors.first(where: { $0.clockID == id && id != nil }) {
            existing.show()
            return
        }
        let spec: ClockSpec
        let fallback: RGB
        if let id, let index = document.index(ofClockWithID: id) {
            spec = document.clocks[index]
            fallback = ColorSpec.fallback(index: index)
        } else {
            spec = ClockSpec(raw: [:])
            fallback = ColorSpec.fallback(index: document.clocks.count)
        }
        let draft = ClockDraft(spec: spec, isNew: id == nil, fallbackColor: fallback)
        let editor = EditorWindowController(draft: draft, clockID: id)
        editor.onFinish = { [weak self] controller, result in
            self?.editorFinished(controller, result)
        }
        editors.append(editor)
        editor.show()
    }

    private func editorFinished(_ editor: EditorWindowController, _ result: EditorWindowController.EditorResult) {
        editors.removeAll { $0 === editor }
        switch result {
        case .cancelled:
            return
        case .deleted:
            if let id = editor.clockID, let index = document.index(ofClockWithID: id) {
                document.clocks.remove(at: index)
            }
        case .saved(var spec):
            if let id = editor.clockID, let index = document.index(ofClockWithID: id) {
                document.clocks[index] = spec
            } else {
                // New clocks start near the middle of the screen, where they're easy to spot.
                let visible = ScreenGeometry.mainVisibleFrame
                spec.x = (Double(visible.width) - spec.width) / 2
                spec.y = ScreenGeometry.topInset + (Double(visible.height) - spec.height) / 2
                spec.countFromText = today
                document.clocks.append(spec)
                document.fillInMissing(today: today)
            }
        }
        save()
        sync()
        if case .saved = result, let id = editor.clockID ?? document.clocks.last?.id {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                self?.controllers[id]?.clicked()
            }
        }
    }

    // MARK: - Menu bar

    private func buildStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.menu = NSMenu()
        item.menu?.delegate = self
        statusItem = item
        refreshStatusIcon()
    }

    private func refreshStatusIcon() {
        guard let button = statusItem?.button else { return }
        let name = problem == nil ? "timer" : "exclamationmark.triangle.fill"
        let image = NSImage(systemSymbolName: name, accessibilityDescription: "Background Countdown")
        image?.isTemplate = true
        button.image = image
        button.toolTip = problem ?? "Background Countdown"
    }

    private func rebuildStatusMenu(_ menu: NSMenu) {
        menu.removeAllItems()

        if let problem {
            let p = NSMenuItem(title: "⚠︎ " + problem, action: nil, keyEquivalent: "")
            p.isEnabled = false
            menu.addItem(p)
            menu.addItem(item("Open the settings file to fix it", #selector(openSettingsFile), nil))
            menu.addItem(.separator())
        }
        for warning in warnings.prefix(3) {
            let w = NSMenuItem(title: "⚠︎ " + warning, action: nil, keyEquivalent: "")
            w.isEnabled = false
            menu.addItem(w)
        }
        if !warnings.isEmpty { menu.addItem(.separator()) }

        let arrange = item(document.settings.locked ? "Move and resize clocks" : "Done moving clocks",
                           #selector(toggleLock), nil)
        arrange.toolTip = "Normally clicks pass through the clocks to the desktop. Turn this on to drag them around, resize them from the corner, or right-click them."
        menu.addItem(arrange)
        menu.addItem(.separator())
        menu.addItem(item("Add a clock…", #selector(addClock), nil, key: "n"))

        let editable = document.clocks.compactMap { clock -> (String, String)? in
            guard let id = clock.id else { return nil }
            return (id, clock.title)
        }
        if !editable.isEmpty {
            let editMenu = NSMenu()
            for (id, title) in editable {
                editMenu.addItem(item(title, #selector(editClock(_:)), MenuPayload(id: id)))
            }
            menu.addItem(submenu("Edit a clock", editMenu))
        }

        let hidden = document.clocks.filter { $0.isHidden }
        if !hidden.isEmpty {
            let showMenu = NSMenu()
            for clock in hidden {
                if let id = clock.id {
                    showMenu.addItem(item(clock.title, #selector(unhideClock(_:)), MenuPayload(id: id)))
                }
            }
            menu.addItem(submenu("Show a hidden clock", showMenu))
        }

        let show = item("Show clocks on the desktop", #selector(toggleShowClocks), nil)
        show.state = document.settings.showClocks ? .on : .off
        menu.addItem(show)
        let seconds = item("Show seconds", #selector(toggleSeconds), nil)
        seconds.state = document.settings.showSeconds ? .on : .off
        menu.addItem(seconds)
        let hideDone = item("Hide clocks when they’re over", #selector(toggleHideFinished), nil)
        hideDone.state = document.settings.hideFinished ? .on : .off
        menu.addItem(hideDone)

        let animMenu = NSMenu()
        for anim in HoverAnimation.allCases {
            let i = item(anim.displayName, #selector(setGlobalHover(_:)), MenuPayload(id: "", value: anim.rawValue))
            i.state = document.settings.hoverAnimation == anim ? .on : .off
            animMenu.addItem(i)
        }
        menu.addItem(submenu("Animation when the mouse goes over a clock", animMenu))

        menu.addItem(.separator())
        menu.addItem(item("Copy instructions for Claude", #selector(copyClaudePrompt), nil))
        menu.addItem(item("Open the settings file", #selector(openSettingsFile), nil))
        menu.addItem(item("Show the settings file in Finder", #selector(revealSettingsFile), nil))
        menu.addItem(item("Reload the settings file", #selector(reload), nil, key: "r"))

        menu.addItem(.separator())
        let login = item("Open at login", #selector(toggleLogin), nil)
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)
        menu.addItem(item("Help…", #selector(openHelp), nil))
        menu.addItem(item("Quit Background Countdown", #selector(NSApplication.terminate(_:)), nil, key: "q", target: NSApp))
    }

    @objc private func addClock() { openEditor(forID: nil) }

    @objc private func unhideClock(_ sender: NSMenuItem) {
        mutateClock(sender) { clock, _ in clock.isHidden = false }
    }

    @objc private func toggleShowClocks() {
        document.settings.showClocks.toggle()
        save(); sync()
    }

    @objc private func toggleLock() {
        document.settings.locked.toggle()
        save(); sync()
        // A little bounce shows which clocks can now be moved.
        if !document.settings.locked {
            for controller in controllers.values { controller.clicked() }
        }
    }

    @objc private func toggleSeconds() {
        document.settings.showSeconds.toggle()
        save(); sync()
    }

    @objc private func toggleHideFinished() {
        document.settings.hideFinished.toggle()
        save(); sync()
    }

    @objc private func setGlobalHover(_ sender: NSMenuItem) {
        guard let payload = sender.representedObject as? MenuPayload,
              let anim = HoverAnimation(rawValue: payload.value) else { return }
        document.settings.hoverAnimation = anim
        save(); sync()
        for controller in controllers.values where controller.model.spec.hoverAnimation == nil {
            controller.clicked()
        }
    }

    @objc private func copyClaudePrompt() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(ClaudePrompt.text(settingsPath: file.url.path), forType: .string)
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Copied"
        alert.informativeText = "Paste it into Claude (Command-V). It tells Claude where your clocks live and how to add your vacations. Claude needs access to the CountdownClocks folder in your home folder to make the change itself."
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }

    @objc private func openSettingsFile() {
        if !file.exists { save() }
        let textEdit = URL(fileURLWithPath: "/System/Applications/TextEdit.app")
        NSWorkspace.shared.open([file.url], withApplicationAt: textEdit,
                                configuration: NSWorkspace.OpenConfiguration(), completionHandler: nil)
    }

    @objc private func revealSettingsFile() {
        if !file.exists { save() }
        NSWorkspace.shared.activateFileViewerSelecting([file.url])
    }

    @objc private func reload() { loadFromDisk() }

    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            NSApp.activate(ignoringOtherApps: true)
            let alert = NSAlert()
            alert.messageText = "macOS didn’t allow that"
            alert.informativeText = "You can add it by hand: open System Settings › General › Login Items, click + under “Open at Login” and choose Background Countdown from Applications.\n\n(\(error.localizedDescription))"
            alert.runModal()
        }
    }

    @objc private func openHelp() {
        if let url = URL(string: "https://github.com/donjguido/background_countdown#readme") {
            NSWorkspace.shared.open(url)
        }
    }

    private func showWelcome() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = Welcome.title
        alert.informativeText = Welcome.message
        alert.addButton(withTitle: "Let’s go")
        alert.runModal()
    }

    // MARK: - Menu helpers

    private func item(_ title: String, _ action: Selector?, _ payload: MenuPayload?, key: String = "",
                      target: AnyObject? = nil) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
        i.target = target ?? self
        i.representedObject = payload
        return i
    }

    private func submenu(_ title: String, _ menu: NSMenu) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        i.submenu = menu
        return i
    }

    private func swatch(_ rgb: RGB) -> NSImage {
        let image = NSImage(size: NSSize(width: 12, height: 12))
        image.lockFocus()
        NSColor(srgbRed: rgb.red, green: rgb.green, blue: rgb.blue, alpha: 1).setFill()
        NSBezierPath(ovalIn: NSRect(x: 0, y: 0, width: 12, height: 12)).fill()
        image.unlockFocus()
        return image
    }
}

extension AppDelegate: NSMenuDelegate {
    func menuNeedsUpdate(_ menu: NSMenu) {
        rebuildStatusMenu(menu)
    }
}
