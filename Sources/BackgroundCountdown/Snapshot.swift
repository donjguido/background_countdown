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

        // Two mock-ups of a whole desktop, so people can see how the clocks fit in.
        log("  desktop-everyday")
        if !write(DesktopMockup(time: time, arranging: false), to: dir.appendingPathComponent("desktop-everyday.png")) {
            failures += 1
        }
        log("  desktop-arranging")
        if !write(DesktopMockup(time: time, arranging: true), to: dir.appendingPathComponent("desktop-arranging.png")) {
            failures += 1
        }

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

// MARK: - Desktop mock-ups

/// A pretend Mac desktop with the real clock views placed on it, for the README and for testers.
struct DesktopMockup: View {
    let time: TimeSource
    let arranging: Bool

    static let size = CGSize(width: 1440, height: 900)

    private struct Placed: Identifiable {
        let id: String
        let model: ClockModel
        let x: CGFloat
        let y: CGFloat
    }

    @MainActor
    private func clocks() -> [Placed] {
        let parser = DateParser()
        let now = time.now
        var settings = AppSettings()
        settings.locked = !arranging

        func make(_ id: String, _ title: String, _ emoji: String, _ color: String, _ style: ClockStyle,
                  _ bg: ClockBackground, days: Double, width: Double, x: CGFloat, y: CGFloat,
                  endDays: Double? = nil) -> Placed {
            var c = ClockSpec(title: title, date: parser.format(now.addingTimeInterval(days * 86_400), withTime: false))
            if let endDays { c.endDateText = parser.format(now.addingTimeInterval(endDays * 86_400), withTime: false) }
            c.id = id
            c.emoji = emoji
            c.colorText = color
            c.style = style
            c.background = bg
            c.width = width
            c.countFromText = parser.format(now.addingTimeInterval(-60 * 86_400), withTime: false)
            return Placed(id: id, model: ClockModel(spec: c, settings: settings, fallbackColor: ColorSpec.fallback(index: 0)),
                          x: x, y: y)
        }

        let list = [
            make("lisbon", "Lisbon", "🇵🇹", "coral", .flip, .glass, days: 41, width: 400, x: 60, y: 70, endDays: 51),
            make("cottage", "Cottage week", "🛶", "teal", .ring, .dark, days: 118, width: 230, x: 60, y: 300),
            make("birthday", "My birthday", "🎂", "gold", .minimal, .solid, days: 70, width: 290, x: 490, y: 70),
            make("flight", "Flight home", "✈️", "indigo", .digital, .glass, days: 9, width: 370, x: 320, y: 320)
        ]
        if arranging { list[0].model.isHovered = true }
        return list
    }

    var body: some View {
        let placed = clocks()
        ZStack(alignment: .topLeading) {
            MockWallpaper()

            ForEach(placed) { p in
                ClockRootView(model: p.model, time: time, snapshot: true)
                    .frame(width: p.model.spec.width, height: p.model.spec.height)
                    .offset(x: p.x, y: p.y)
            }

            // Desktop icons sit on top of the clocks, as on a real Mac.
            VStack(alignment: .trailing, spacing: 22) {
                MockIcon(symbol: "folder.fill", color: Color(red: 0.35, green: 0.68, blue: 0.98), label: "Taxes 2026")
                MockIcon(symbol: "folder.fill", color: Color(red: 0.35, green: 0.68, blue: 0.98), label: "Photos")
                MockIcon(symbol: "doc.richtext.fill", color: .white, label: "Lisbon itinerary.pdf")
                MockIcon(symbol: "externaldrive.fill", color: Color(white: 0.85), label: "Backup")
            }
            .offset(x: DesktopMockup.size.width - 130, y: 50)

            if arranging {
                MockCallout(text: "⏱ › Move and resize clocks: drag a clock to move it, drag its corner to resize it, then choose Done moving clocks.")
                    .offset(x: 760, y: 34)
            } else {
                MockWindow()
                    .offset(x: 600, y: 300)
                MockCallout(text: "Clocks stay behind your windows and desktop icons. Clicks go straight through to the desktop.")
                    .offset(x: 760, y: 34)
            }

            MockMenuBar(width: DesktopMockup.size.width)
            MockDock()
                .frame(width: DesktopMockup.size.width)
                .offset(y: DesktopMockup.size.height - 84)
        }
        .frame(width: DesktopMockup.size.width, height: DesktopMockup.size.height, alignment: .topLeading)
        .clipped()
        .environment(\.colorScheme, .dark)
    }
}

struct MockWallpaper: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.10, green: 0.16, blue: 0.34), Color(red: 0.36, green: 0.28, blue: 0.55),
                                    Color(red: 0.93, green: 0.56, blue: 0.47)],
                           startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [Color(red: 1.0, green: 0.78, blue: 0.55).opacity(0.55), .clear],
                           center: UnitPoint(x: 0.72, y: 0.78), startRadius: 10, endRadius: 420)
            // Rolling hills along the bottom.
            Ellipse().fill(Color(red: 0.20, green: 0.17, blue: 0.33).opacity(0.85))
                .frame(width: 1300, height: 420).offset(x: -380, y: 380)
            Ellipse().fill(Color(red: 0.14, green: 0.12, blue: 0.26).opacity(0.95))
                .frame(width: 1500, height: 460).offset(x: 420, y: 430)
        }
        .frame(width: DesktopMockup.size.width, height: DesktopMockup.size.height)
        .clipped()
    }
}

struct MockMenuBar: View {
    let width: CGFloat
    var body: some View {
        HStack(spacing: 20) {
            Text("Finder").fontWeight(.bold)
            Text("File")
            Text("Edit")
            Text("View")
            Text("Go")
            Spacer()
            Image(systemName: "timer").font(.system(size: 14, weight: .semibold))
            Image(systemName: "wifi")
            Image(systemName: "battery.75")
            Text("Tue Dec 22  10:22 PM")
        }
        .font(.system(size: 13))
        .foregroundColor(.white)
        .padding(.horizontal, 16)
        .frame(width: width, height: 26)
        .background(Color.black.opacity(0.30))
    }
}

struct MockIcon: View {
    let symbol: String
    let color: Color
    let label: String
    var body: some View {
        VStack(spacing: 5) {
            Image(systemName: symbol)
                .resizable()
                .scaledToFit()
                .frame(width: 58, height: 48)
                .foregroundColor(color)
                .shadow(color: .black.opacity(0.35), radius: 3, y: 2)
            Text(label)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(.white)
                .shadow(color: .black.opacity(0.8), radius: 2)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .frame(width: 96)
        }
    }
}

struct MockWindow: View {
    private let rows = [("Air Canada", "Your trip to Lisbon is confirmed"), ("Mom", "Sunday dinner?"),
                        ("Library", "Your hold is ready"), ("Rui", "Restaurant ideas for Lisbon"),
                        ("Hydro", "Your December bill"), ("Golf club", "Spring season sign-up")]
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Circle().fill(Color(red: 1.0, green: 0.37, blue: 0.34)).frame(width: 12, height: 12)
                Circle().fill(Color(red: 1.0, green: 0.74, blue: 0.18)).frame(width: 12, height: 12)
                Circle().fill(Color(red: 0.16, green: 0.79, blue: 0.25)).frame(width: 12, height: 12)
                Spacer()
                Text("Inbox").font(.system(size: 13, weight: .semibold)).foregroundColor(Color(white: 0.25))
                Spacer()
                Color.clear.frame(width: 52, height: 12)
            }
            .padding(.horizontal, 14)
            .frame(height: 38)
            .background(Color(white: 0.94))
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(["Inbox", "Drafts", "Sent", "Archive", "Trash"], id: \.self) { name in
                        Text(name).font(.system(size: 13)).foregroundColor(Color(white: 0.3))
                    }
                    Spacer()
                }
                .padding(14)
                .frame(width: 150, alignment: .leading)
                .background(Color(white: 0.90))
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(rows, id: \.0) { row in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(row.0).font(.system(size: 13, weight: .semibold)).foregroundColor(Color(white: 0.15))
                            Text(row.1).font(.system(size: 12)).foregroundColor(Color(white: 0.4))
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Rectangle().fill(Color(white: 0.88)).frame(height: 1)
                    }
                    Spacer()
                }
                .background(Color.white)
            }
        }
        .frame(width: 620, height: 400)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .shadow(color: .black.opacity(0.45), radius: 28, y: 14)
    }
}

struct MockDock: View {
    private let colors: [Color] = [.blue, .green, .orange, .red, .purple, .teal, .pink, .gray]
    var body: some View {
        HStack(spacing: 12) {
            ForEach(colors.indices, id: \.self) { i in
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(LinearGradient(colors: [colors[i], colors[i].opacity(0.7)], startPoint: .top, endPoint: .bottom))
                    .frame(width: 52, height: 52)
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(0.22)))
        .frame(maxWidth: .infinity)
    }
}

struct MockCallout: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: 14, weight: .semibold, design: .rounded))
            .foregroundColor(Color(white: 0.1))
            .multilineTextAlignment(.leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(width: 520, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(red: 1.0, green: 0.93, blue: 0.62)))
            .shadow(color: .black.opacity(0.3), radius: 8, y: 4)
    }
}
