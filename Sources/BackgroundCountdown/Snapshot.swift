import AppKit
import SwiftUI
import CountdownCore

/// Renders sample clocks to PNG files. The GitHub build runs this so the styles can be seen without a Mac.
@MainActor
enum Snapshotter {
    struct Sample {
        let file: String
        let spec: ClockSpec
    }

    static func samples(now: Date) -> [Sample] {
        let parser = DateParser()
        // 23 days, 4 hours, 5 minutes and 6 seconds from now.
        let offset: TimeInterval = 2_001_906
        let soon = now.addingTimeInterval(offset)
        let countFrom = parser.format(now.addingTimeInterval(-3_456_000), withTime: false)

        func clock(_ title: String, _ emoji: String, _ color: String, _ style: ClockStyle, _ bg: ClockBackground,
                   date: Date = soon, withTime: Bool = true) -> ClockSpec {
            var c = ClockSpec(title: title, date: parser.format(date, withTime: withTime))
            c.emoji = emoji
            c.colorText = color
            c.style = style
            c.background = bg
            c.countFromText = countFrom
            c.id = title
            return c
        }

        var list: [Sample] = []
        let names: [(ClockStyle, String, String, String)] = [
            (.flip, "Lisbon", "🇵🇹", "coral"), (.ring, "Cottage week", "🛶", "teal"),
            (.digital, "Flight home", "✈️", "indigo"), (.minimal, "Ski trip", "⛷️", "blue")
        ]
        for (style, title, emoji, color) in names {
            for bg in ClockBackground.allCases {
                list.append(Sample(file: "\(style.rawValue)-\(bg.rawValue)",
                                   spec: clock(title, emoji, color, style, bg)))
            }
        }
        var trip = clock("Lisbon", "🇵🇹", "coral", .flip, .glass, date: now.addingTimeInterval(-86_400), withTime: false)
        trip.endDateText = parser.format(now.addingTimeInterval(4 * 86_400), withTime: false)
        list.append(Sample(file: "status-vacation-underway", spec: trip))
        var broken = clock("Mystery trip", "❓", "amber", .flip, .glass)
        broken.dateText = "next summer"
        list.append(Sample(file: "status-unreadable-date", spec: broken))
        return list
    }

    static func run(outputDirectory: String) -> Int32 {
        _ = NSApplication.shared
        let dir = URL(fileURLWithPath: outputDirectory, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let now = Date()
        let time = TimeSource(now: now)
        var settings = AppSettings()
        settings.locked = true
        var failures = 0
        var gallery: [(ClockSpec, CGSize)] = []

        log("Rendering previews into \(dir.path)")
        for sample in samples(now: now) {
            log("  \(sample.file)")
            let spec = sample.spec
            let size = CGSize(width: spec.width, height: spec.height)
            let model = ClockModel(spec: spec, settings: settings, fallbackColor: ColorSpec.fallback(index: 0))
            let view = ZStack {
                Wallpaper()
                ClockRootView(model: model, time: time, snapshot: true)
                    .frame(width: size.width, height: size.height)
            }
            .frame(width: size.width + 40, height: size.height + 40)
            .environment(\.colorScheme, .dark)

            if write(view, to: dir.appendingPathComponent(sample.file + ".png")) {
                if sample.file.hasSuffix("-glass") || sample.file.hasPrefix("status") { gallery.append((spec, size)) }
            } else {
                failures += 1
                FileHandle.standardError.write(Data("Could not render \(sample.file)\n".utf8))
            }
        }

        // One picture with every style, for the README.
        let galleryView = ZStack {
            Wallpaper()
            VStack(alignment: .leading, spacing: 18) {
                ForEach(Array(gallery.enumerated()), id: \.offset) { entry in
                    ClockRootView(model: ClockModel(spec: entry.element.0, settings: settings,
                                                    fallbackColor: ColorSpec.fallback(index: 0)),
                                  time: time, snapshot: true)
                        .frame(width: entry.element.1.width, height: entry.element.1.height)
                }
            }
            .padding(30)
        }
        .frame(width: (gallery.map { $0.1.width }.max() ?? 300) + 60,
               height: gallery.reduce(0) { $0 + $1.1.height } + CGFloat(max(gallery.count - 1, 0)) * 18 + 60)
        .environment(\.colorScheme, .dark)
        if !write(galleryView, to: dir.appendingPathComponent("gallery.png")) { failures += 1 }

        print("Wrote previews to \(dir.path) with \(failures) failure(s).")
        return failures == 0 ? 0 : 1
    }

    private static func log(_ text: String) {
        FileHandle.standardError.write(Data((text + "\n").utf8))
    }

    /// Draws a view into a PNG. This goes through an off-screen window rather than ImageRenderer,
    /// because ImageRenderer needs a graphics card and GitHub's virtual Macs don't have one.
    private static func write<V: View>(_ view: V, to url: URL) -> Bool {
        let hosting = NSHostingView(rootView: view)
        let size = hosting.fittingSize
        guard size.width > 0, size.height > 0 else { return false }
        hosting.frame = NSRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: hosting.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = hosting
        hosting.layoutSubtreeIfNeeded()
        hosting.display()

        guard let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else { return false }
        hosting.cacheDisplay(in: hosting.bounds, to: rep)
        window.close()
        guard let data = rep.representation(using: .png, properties: [:]) else { return false }
        do {
            try data.write(to: url)
            return true
        } catch {
            return false
        }
    }
}

/// A stand-in desktop picture for the previews.
struct Wallpaper: View {
    var body: some View {
        LinearGradient(colors: [Color(red: 0.12, green: 0.20, blue: 0.38), Color(red: 0.45, green: 0.30, blue: 0.55),
                                Color(red: 0.95, green: 0.55, blue: 0.45)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}
