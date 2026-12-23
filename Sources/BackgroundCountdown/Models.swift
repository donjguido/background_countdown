import SwiftUI
import CountdownCore

/// Ticks once a second so every clock redraws together.
@MainActor
final class TimeSource: ObservableObject {
    @Published var now: Date

    init(now: Date = Date()) { self.now = now }
}

/// Everything one clock's view needs. The app updates it when the settings file changes.
@MainActor
final class ClockModel: ObservableObject {
    @Published var spec: ClockSpec
    @Published var settings: AppSettings
    @Published var fallbackColor: RGB
    /// Bumped to play the hover/click animation once.
    @Published var animationToken = 0
    /// True while the mouse is over the clock (shows the resize grip when unlocked).
    @Published var isHovered = false

    init(spec: ClockSpec, settings: AppSettings, fallbackColor: RGB) {
        self.spec = spec
        self.settings = settings
        self.fallbackColor = fallbackColor
    }

    var color: Color {
        let rgb = ColorSpec.parse(spec.colorText) ?? fallbackColor
        return Color(red: rgb.red, green: rgb.green, blue: rgb.blue)
    }

    var rgb: RGB { ColorSpec.parse(spec.colorText) ?? fallbackColor }

    var animation: HoverAnimation { spec.hoverAnimation ?? settings.hoverAnimation }

    func playAnimation() { animationToken += 1 }
}

extension RGB {
    var swiftUIColor: Color { Color(red: red, green: green, blue: blue) }
}
