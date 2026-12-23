import AppKit
import SwiftUI
import CountdownCore

/// The values shown in the editor, separate from the file until Save is pressed.
@MainActor
final class ClockDraft: ObservableObject {
    @Published var title: String
    @Published var emoji: String
    @Published var date: Date
    @Published var useTime: Bool
    @Published var hasEnd: Bool
    @Published var endDate: Date
    @Published var repeatsYearly: Bool
    @Published var style: ClockStyle
    @Published var color: Color
    @Published var background: ClockBackground
    /// nil means "use the app-wide setting".
    @Published var hover: HoverAnimation?

    let original: ClockSpec
    let isNew: Bool
    private let parser = DateParser()

    init(spec: ClockSpec, isNew: Bool, fallbackColor: RGB) {
        original = spec
        self.isNew = isNew
        title = spec.title == "Untitled" && spec.string(Key.title) == nil ? "" : spec.title
        emoji = spec.emoji ?? ""
        let calendar = Calendar.current
        let start = DateParser().parse(spec.dateText)
        let defaultStart = calendar.date(byAdding: .day, value: 30, to: calendar.startOfDay(for: Date())) ?? Date()
        date = start?.date ?? defaultStart
        useTime = start?.hasTime ?? false
        let end = DateParser().parse(spec.endDateText)
        hasEnd = end != nil
        endDate = end?.date ?? (calendar.date(byAdding: .day, value: 7, to: start?.date ?? defaultStart) ?? defaultStart)
        repeatsYearly = spec.repeatsYearly
        style = spec.style
        let rgb = ColorSpec.parse(spec.colorText) ?? fallbackColor
        color = rgb.swiftUIColor
        background = spec.background
        hover = spec.hoverAnimation
    }

    /// The clock as it will be saved, keeping any extra fields the file already had.
    func makeSpec() -> ClockSpec {
        var spec = original
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        spec.title = trimmed.isEmpty ? "My countdown" : trimmed
        spec.emoji = emoji.trimmingCharacters(in: .whitespacesAndNewlines)
        spec.dateText = parser.format(date, withTime: useTime)
        spec.endDateText = hasEnd ? parser.format(endDate, withTime: false) : nil
        // Drop older spellings so the edited values win.
        for alias in ["start", "startDate", "target", "end", "until", "name", "label", "icon", "colour"] {
            spec.raw.removeValue(forKey: alias)
        }
        spec.repeatsYearly = repeatsYearly
        if style != spec.style {
            // Keep roughly the same height when switching styles.
            let height = spec.height
            spec.style = style
            spec.width = min(max(height * style.aspectRatio, 120), 1600)
        } else {
            spec.style = style
        }
        if let rgb = NSColor(color).usingColorSpace(.sRGB) {
            spec.colorText = RGB(red: Double(rgb.redComponent), green: Double(rgb.greenComponent),
                                 blue: Double(rgb.blueComponent)).hexString
        }
        spec.background = background
        spec.hoverAnimation = hover
        return spec
    }
}

struct EditorView: View {
    @ObservedObject var draft: ClockDraft
    let onSave: () -> Void
    let onCancel: () -> Void
    let onDelete: () -> Void

    private let swatches = ["red", "coral", "orange", "amber", "lime", "green", "teal", "blue", "indigo", "purple", "pink", "gray"]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Form {
                TextField("Title", text: $draft.title, prompt: Text("Lisbon"))
                TextField("Emoji", text: $draft.emoji, prompt: Text("✈️  (Control-Command-Space)"))

                Toggle("Set a time of day", isOn: $draft.useTime)
                if draft.useTime {
                    DatePicker("Counts down to", selection: $draft.date, displayedComponents: [.date, .hourAndMinute])
                } else {
                    DatePicker("Counts down to", selection: $draft.date, displayedComponents: [.date])
                }
                Toggle("It lasts several days (a trip)", isOn: $draft.hasEnd)
                if draft.hasEnd {
                    DatePicker("Last day", selection: $draft.endDate, in: draft.date..., displayedComponents: [.date])
                }
                Toggle("Repeat every year", isOn: $draft.repeatsYearly)

                Picker("Style", selection: $draft.style) {
                    ForEach(ClockStyle.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
                Picker("Card", selection: $draft.background) {
                    ForEach(ClockBackground.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
                Picker("When the mouse goes over it", selection: $draft.hover) {
                    Text("Same as other clocks").tag(HoverAnimation?.none)
                    ForEach(HoverAnimation.allCases, id: \.self) { Text($0.displayName).tag(HoverAnimation?.some($0)) }
                }
                HStack {
                    ColorPicker("Colour", selection: $draft.color, supportsOpacity: false)
                    Spacer(minLength: 12)
                    ForEach(swatches, id: \.self) { name in
                        let rgb = ColorSpec.parse(name) ?? RGB(hex: 0x888888)
                        Circle()
                            .fill(rgb.swiftUIColor)
                            .frame(width: 16, height: 16)
                            .overlay(Circle().stroke(Color.primary.opacity(0.25), lineWidth: 1))
                            .onTapGesture { draft.color = rgb.swiftUIColor }
                            .help(name.capitalized)
                    }
                }
            }
            HStack {
                if !draft.isNew {
                    Button("Delete clock", role: .destructive, action: onDelete)
                }
                Spacer()
                Button("Cancel", action: onCancel).keyboardShortcut(.cancelAction)
                Button("Save", action: onSave).keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 520)
    }
}

@MainActor
final class EditorWindowController: NSObject, NSWindowDelegate {
    let window: NSWindow
    let draft: ClockDraft
    let clockID: String?
    var onFinish: ((EditorWindowController, EditorResult) -> Void)?

    enum EditorResult {
        case saved(ClockSpec)
        case deleted
        case cancelled
    }

    init(draft: ClockDraft, clockID: String?) {
        self.draft = draft
        self.clockID = clockID
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 520),
                          styleMask: [.titled, .closable], backing: .buffered, defer: false)
        super.init()
        window.title = draft.isNew ? "New countdown" : "Edit countdown"
        window.isReleasedWhenClosed = false
        window.delegate = self
        let view = EditorView(draft: draft,
                              onSave: { [weak self] in self?.finish(.saved(draft.makeSpec())) },
                              onCancel: { [weak self] in self?.finish(.cancelled) },
                              onDelete: { [weak self] in self?.finish(.deleted) })
        window.contentView = NSHostingView(rootView: view)
        window.setContentSize(window.contentView?.fittingSize ?? NSSize(width: 520, height: 520))
        window.center()
    }

    func show() {
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private var finished = false

    private func finish(_ result: EditorResult) {
        guard !finished else { return }
        finished = true
        onFinish?(self, result)
        window.close()
    }

    func windowWillClose(_ notification: Notification) {
        if !finished {
            finished = true
            onFinish?(self, .cancelled)
        }
    }
}
