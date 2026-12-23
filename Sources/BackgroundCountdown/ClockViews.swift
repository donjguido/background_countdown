import SwiftUI
import CountdownCore

/// The design size of each style. Views are drawn at this size and scaled to the window.
enum StyleCanvas {
    static func size(_ style: ClockStyle) -> CGSize {
        let width: CGFloat
        switch style {
        case .flip: width = 380
        case .ring: width = 240
        case .digital: width = 380
        case .minimal: width = 300
        }
        return CGSize(width: width, height: width / CGFloat(style.aspectRatio))
    }

    /// Space left around the card so animations and shadows aren't cut off.
    static let margin: CGFloat = 10
}

/// The top-level view placed in each clock window.
struct ClockRootView: View {
    @ObservedObject var model: ClockModel
    @ObservedObject var time: TimeSource
    var snapshot = false

    var body: some View {
        let canvas = StyleCanvas.size(model.spec.style)
        GeometryReader { geo in
            let scale = max(geo.size.width / canvas.width, 0.1)
            ClockCard(model: model, now: time.now, snapshot: snapshot)
                .padding(StyleCanvas.margin)
                .frame(width: canvas.width, height: canvas.height)
                .modifier(HoverEffect(kind: model.animation, token: model.animationToken, glow: model.color))
                .overlay {
                    // A dashed outline shows the clocks can be moved while arranging.
                    if !model.settings.locked {
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.9), style: StrokeStyle(lineWidth: 2, dash: [7, 5]))
                            .padding(StyleCanvas.margin - 4)
                            .shadow(color: .black.opacity(0.5), radius: 1)
                    }
                }
                .overlay(alignment: .bottomTrailing) {
                    if model.isHovered && !model.settings.locked {
                        ResizeGrip().padding(StyleCanvas.margin + 4)
                    }
                }
                .scaleEffect(scale, anchor: .topLeading)
                .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        }
    }
}

/// The card: background plus whatever the clock should say right now.
struct ClockCard: View {
    @ObservedObject var model: ClockModel
    let now: Date
    var snapshot = false

    private let calc = CountdownCalculator()

    var body: some View {
        let spec = model.spec
        let phase = calc.phase(for: spec, now: now)
        let ink = inkColor
        VStack(spacing: 0) {
            switch phase {
            case .counting(let target):
                switch spec.style {
                case .flip: FlipStyle(model: model, parts: calc.parts(from: now, to: target), ink: ink, target: target)
                case .ring: RingStyle(model: model, parts: calc.parts(from: now, to: target),
                                      progress: calc.progress(for: spec, now: now), ink: ink, target: target)
                case .digital: DigitalStyle(model: model, parts: calc.parts(from: now, to: target), ink: ink, target: target)
                case .minimal: MinimalStyle(model: model, parts: calc.parts(from: now, to: target),
                                            days: calc.calendarDaysLeft(from: now, to: target), ink: ink, target: target)
                }
            case .happening(let until):
                StatusMessage(model: model, ink: ink, big: "It’s here! 🎉",
                              small: happeningLine(until: until, spec: spec))
            case .over:
                StatusMessage(model: model, ink: ink, big: "Done ✓", small: "Hope it was wonderful")
            case .invalid(let why):
                StatusMessage(model: model, ink: ink, big: "⚠︎ " + why, small: "Right-click → Edit to fix", warning: true)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(CardBackground(kind: spec.background, color: model.color, snapshot: snapshot))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(Color.white.opacity(spec.background == .clear ? 0 : 0.18), lineWidth: 1)
        )
        .shadow(color: .black.opacity(spec.background == .clear ? 0 : 0.25), radius: 6, y: 3)
    }

    private func happeningLine(until: Date, spec: ClockSpec) -> String {
        guard case .success(let s) = calc.schedule(for: spec, now: now), s.hasEndDate else { return spec.title }
        let left = calc.calendarDaysLeft(from: now, to: until.addingTimeInterval(-1))
        switch left {
        case 0: return "\(spec.title) · last day!"
        case 1: return "\(spec.title) · 1 more day"
        default: return "\(spec.title) · \(left) more days"
        }
    }

    /// Text colour that reads well on this card.
    private var inkColor: Color {
        switch model.spec.background {
        case .solid: return model.rgb.luminance > 0.62 ? Color(white: 0.1) : .white
        case .dark: return .white
        case .glass, .clear: return snapshot ? .white : .primary
        }
    }
}

struct CardBackground: View {
    let kind: ClockBackground
    let color: Color
    var snapshot = false

    var body: some View {
        switch kind {
        case .glass:
            ZStack {
                if snapshot {
                    Color.white.opacity(0.14)
                } else {
                    Rectangle().fill(.ultraThinMaterial)
                }
                LinearGradient(colors: [color.opacity(0.28), color.opacity(0.08)], startPoint: .topLeading, endPoint: .bottomTrailing)
            }
        case .solid:
            LinearGradient(colors: [color, color.opacity(0.78)], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .dark:
            ZStack {
                Color(white: 0.07).opacity(0.88)
                LinearGradient(colors: [color.opacity(0.22), .clear], startPoint: .top, endPoint: .bottom)
            }
        case .clear:
            Color.clear
        }
    }
}

/// Emoji, title and date across the top of a card.
struct ClockHeader: View {
    @ObservedObject var model: ClockModel
    let ink: Color
    let target: Date
    var centered = false

    var body: some View {
        HStack(spacing: 8) {
            if let emoji = model.spec.emoji {
                Text(emoji).font(.system(size: 20))
            }
            VStack(alignment: centered ? .center : .leading, spacing: 1) {
                Text(model.spec.title)
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(Self.dateLine(target, withTime: hasTime))
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .opacity(0.7)
                    .lineLimit(1)
            }
            if !centered { Spacer(minLength: 0) }
        }
        .foregroundColor(ink)
        .shadow(color: model.spec.background == .clear ? .black.opacity(0.6) : .clear, radius: 3)
    }

    private var hasTime: Bool { DateParser().parse(model.spec.dateText)?.hasTime ?? false }

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate("EEE MMM d yyyy")
        return f
    }()

    private static let dayTimeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate("EEE MMM d yyyy jj:mm")
        return f
    }()

    static func dateLine(_ date: Date, withTime: Bool) -> String {
        (withTime ? dayTimeFormatter : dayFormatter).string(from: date)
    }
}

// MARK: - Styles

struct FlipStyle: View {
    @ObservedObject var model: ClockModel
    let parts: TimeParts
    let ink: Color
    let target: Date

    var body: some View {
        let units = FlipUnit.units(parts, seconds: model.settings.showSeconds)
        VStack(spacing: 12) {
            ClockHeader(model: model, ink: ink, target: target)
            HStack(spacing: 10) {
                ForEach(units) { unit in
                    VStack(spacing: 5) {
                        FlipTile(text: unit.id == "days" ? String(unit.value) : String(format: "%02d", unit.value),
                                 color: model.color)
                        Text(unit.id.uppercased())
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .kerning(1.2)
                            .foregroundColor(ink.opacity(0.75))
                    }
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
    }
}

struct FlipUnit: Identifiable {
    let id: String
    let value: Int

    static func units(_ p: TimeParts, seconds: Bool) -> [FlipUnit] {
        var list = [FlipUnit(id: "days", value: p.days), FlipUnit(id: "hours", value: p.hours),
                    FlipUnit(id: "min", value: p.minutes)]
        if seconds { list.append(FlipUnit(id: "sec", value: p.seconds)) }
        return list
    }
}

struct FlipTile: View {
    let text: String
    let color: Color

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(LinearGradient(colors: [Color(white: 0.16), Color(white: 0.06)], startPoint: .top, endPoint: .bottom))
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(color.opacity(0.25))
            Text(text)
                .font(.system(size: text.count > 2 ? 40 : 46, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .foregroundColor(.white)
                .minimumScaleFactor(0.5)
                .lineLimit(1)
                .padding(.horizontal, 4)
            // The split across the middle that makes it look like a flip card.
            Rectangle().fill(Color.black.opacity(0.55)).frame(height: 2)
        }
        .frame(height: 78)
        .frame(maxWidth: .infinity)
    }
}

struct RingStyle: View {
    @ObservedObject var model: ClockModel
    let parts: TimeParts
    let progress: Double
    let ink: Color
    let target: Date

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle().stroke(model.color.opacity(0.22), lineWidth: 14)
                Circle()
                    .trim(from: 0, to: max(progress, 0.005))
                    .stroke(model.color, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 0) {
                    if parts.days > 0 {
                        Text("\(parts.days)")
                            .font(.system(size: 52, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .minimumScaleFactor(0.5)
                            .lineLimit(1)
                        Text(parts.days == 1 ? "DAY" : "DAYS")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .kerning(1.5)
                            .opacity(0.75)
                        if model.settings.showSeconds {
                            Text(String(format: "%02d:%02d:%02d", parts.hours, parts.minutes, parts.seconds))
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                                .opacity(0.7)
                                .padding(.top, 2)
                        }
                    } else {
                        Text(model.settings.showSeconds
                             ? String(format: "%d:%02d:%02d", parts.hours, parts.minutes, parts.seconds)
                             : String(format: "%d:%02d", parts.hours, parts.minutes))
                            .font(.system(size: 30, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .minimumScaleFactor(0.5)
                            .lineLimit(1)
                        Text("TO GO")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .kerning(1.5)
                            .opacity(0.75)
                    }
                }
                .foregroundColor(ink)
                .padding(20)
            }
            .frame(width: 160, height: 160)
            ClockHeader(model: model, ink: ink, target: target, centered: true)
        }
        .padding(14)
    }
}

struct DigitalStyle: View {
    @ObservedObject var model: ClockModel
    let parts: TimeParts
    let ink: Color
    let target: Date

    var body: some View {
        let clock = model.settings.showSeconds
            ? String(format: "%02d:%02d:%02d", parts.hours, parts.minutes, parts.seconds)
            : String(format: "%02d:%02d", parts.hours, parts.minutes)
        VStack(spacing: 10) {
            ClockHeader(model: model, ink: ink, target: target)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(parts.days)")
                    .font(.system(size: 46, weight: .bold, design: .monospaced))
                Text("d")
                    .font(.system(size: 20, weight: .bold, design: .monospaced))
                    .opacity(0.8)
                Text(clock)
                    .font(.system(size: 46, weight: .bold, design: .monospaced))
            }
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.4)
            .foregroundColor(model.color)
            .shadow(color: model.color.opacity(0.85), radius: 8)
            .padding(.vertical, 8)
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.black.opacity(0.78)))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

struct MinimalStyle: View {
    @ObservedObject var model: ClockModel
    let parts: TimeParts
    let days: Int
    let ink: Color
    let target: Date

    var body: some View {
        let number = bigNumber.number
        let unit = bigNumber.unit
        VStack(alignment: .leading, spacing: 2) {
            ClockHeader(model: model, ink: ink, target: target)
            Spacer(minLength: 0)
            HStack(alignment: .lastTextBaseline, spacing: 8) {
                Text(number)
                    .font(.system(size: 76, weight: .black, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(model.spec.background == .solid ? ink : model.color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                Text(unit)
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundColor(ink.opacity(0.8))
                    .lineLimit(1)
            }
            .shadow(color: model.spec.background == .clear ? .black.opacity(0.5) : .clear, radius: 3)
        }
        .padding(18)
    }

    /// Under a day to go, count hours instead so the number keeps moving.
    private var bigNumber: (number: String, unit: String) {
        if days >= 1 { return ("\(days)", days == 1 ? "day to go" : "days to go") }
        if parts.hours >= 1 { return ("\(parts.hours)", parts.hours == 1 ? "hour to go" : "hours to go") }
        return ("\(max(parts.minutes, 1))", parts.minutes <= 1 ? "minute to go" : "minutes to go")
    }
}

/// Shown when the day has come, the clock is over, or its date can't be read.
struct StatusMessage: View {
    @ObservedObject var model: ClockModel
    let ink: Color
    let big: String
    let small: String
    var warning = false

    var body: some View {
        VStack(spacing: 8) {
            Text(big)
                .font(.system(size: warning ? 20 : 34, weight: .heavy, design: .rounded))
                .foregroundColor(warning ? .orange : ink)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.5)
                .lineLimit(3)
            Text(small)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundColor(ink.opacity(0.8))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.6)
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct ResizeGrip: View {
    var body: some View {
        ZStack {
            ForEach(0..<3) { i in
                Path { p in
                    let o = CGFloat(i) * 5
                    p.move(to: CGPoint(x: 14 - o, y: 14))
                    p.addLine(to: CGPoint(x: 14, y: 14 - o))
                }
                .stroke(Color.white.opacity(0.9), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
                .shadow(color: .black.opacity(0.6), radius: 1)
            }
        }
        .frame(width: 16, height: 16)
    }
}

// MARK: - Animation

struct HoverEffect: ViewModifier {
    let kind: HoverAnimation
    let token: Int
    let glow: Color

    @State private var angle: Double = 0
    @State private var scale: CGFloat = 1
    @State private var glowAmount: Double = 0

    func body(content: Content) -> some View {
        content
            .rotation3DEffect(.degrees(kind == .flip ? angle : 0), axis: (x: 1, y: 0, z: 0), perspective: 0.35)
            .rotation3DEffect(.degrees(kind == .spin ? angle : 0), axis: (x: 0, y: 1, z: 0), perspective: 0.35)
            .scaleEffect(scale)
            .shadow(color: glow.opacity(glowAmount), radius: 16)
            .onChange(of: token) { _ in play() }
    }

    private func play() {
        switch kind {
        case .flip, .spin:
            withAnimation(.easeInOut(duration: 0.9)) { angle += 360 }
        case .bounce:
            withAnimation(.spring(response: 0.22, dampingFraction: 0.45)) { scale = 1.12 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.5)) { scale = 1 }
            }
        case .pulse:
            withAnimation(.easeOut(duration: 0.25)) { glowAmount = 0.95 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                withAnimation(.easeIn(duration: 0.9)) { glowAmount = 0 }
            }
        case .none:
            break
        }
    }
}
