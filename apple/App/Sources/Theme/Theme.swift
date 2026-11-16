import SwiftUI

// Design tokens for the app, taken from the Figma Make design "Tennis Swing Tracking App"
// (src/index.css). Near-identical shades in the design are merged into one token each; the
// comment on each token lists the design colors it replaces.

enum Theme {
    enum Palette {
        /// Buttons and the main accent. Design: #a9d94f (hover #b3e25d).
        static let lime = Color(hex: 0xA9D94F)
        /// Status dots, indicators, active tab bar. Design: #a4d747, #91c43c, #95c33c.
        static let limeBright = Color(hex: 0xA4D747)
        /// Lime text on dark backgrounds. Design: #caeb91, #c9e98e.
        static let limeOnDark = Color(hex: 0xCAEB91)
        /// Lime text on light backgrounds: links, scores, active tab. Design: #6f8b3b, #70952e, #627f2d.
        static let limeDeep = Color(hex: 0x6F8B3B)
        /// Dark surfaces, gradient start. Design: #183325, #1e382a, #1e372a.
        static let forest = Color(hex: 0x183325)
        /// Dark surfaces, gradient end. Design: #10231a, #0e2218, #0c1b14.
        static let forestDeep = Color(hex: 0x10231A)
        /// App background. Design: #f6f8f4.
        static let canvas = Color(hex: 0xF6F8F4)
        /// Cards. Design: #ffffff.
        static let surface = Color(hex: 0xFFFFFF)
        /// Card borders and dividers. Design: #e7ebe5, #e8ece6.
        static let hairline = Color(hex: 0xE7EBE5)
        /// Primary text. Design: #18251e, #17221c, #203027.
        static let ink = Color(hex: 0x18251E)
        /// Secondary text on light backgrounds. Design: #849087, #829087, #8b958e, #8e9891, #a0a9a3.
        static let inkMuted = Color(hex: 0x849087)
        /// Primary text on dark backgrounds. Design: #f3f8f0, #f5f9f2.
        static let inkOnDark = Color(hex: 0xF3F8F0)
        /// Secondary text on dark backgrounds. Design: #8ea096, #adbbb2, #b8c5bd, #7f9287.
        static let inkOnDarkMuted = Color(hex: 0x8EA096)
        /// Paused and warning states. Design: #dda95d.
        static let amber = Color(hex: 0xDDA95D)
    }

    /// Colors used only inside the racket drawing (RacketShape.swift).
    enum RacketArt {
        static let frameTop = Color(hex: 0xDFFF77)
        static let frameBottom = Color(hex: 0x85B824)
        static let throat = Color(hex: 0x9BCB34)
        static let head = Color(hex: 0x16261E)
        /// Grip wrap lines.
        static let handle = Color(hex: 0x7F8C84)
        static let strings = Color(hex: 0xD5E8D6)
        /// White overgrip.
        static let grip = Color(hex: 0xEEF2EA)
    }

    /// System text styles, so text follows the user's text-size setting. The design's 7–10px
    /// labels map to caption2/caption (11–12pt on iPhone) instead of being copied literally.
    enum Fonts {
        static let eyebrow = Font.system(.caption2, weight: .heavy)
        static let caption = Font.system(.caption, weight: .medium)
        static let label = Font.system(.caption, weight: .semibold)
        static let link = Font.system(.caption, weight: .bold)
        static let captionHeavy = Font.system(.caption, weight: .heavy)
        static let rowTitle = Font.system(.footnote, weight: .bold)
        static let button = Font.system(.subheadline, weight: .heavy)
        static let sectionTitle = Font.system(.headline, weight: .heavy)
        static let badgeDay = Font.system(.title3, weight: .heavy)
        static let title = Font.system(.title2, weight: .heavy)
    }

    enum Radius {
        static let card: CGFloat = 24
        static let button: CGFloat = 20
        static let metric: CGFloat = 19
        static let row: CGFloat = 18
        static let badge: CGFloat = 13
        static let tile: CGFloat = 10
    }

    enum Spacing {
        static let screenEdge: CGFloat = 22
        static let gridGap: CGFloat = 10
    }
}

/// Icon tile colors for the metric cards. Kept exact from the design.
enum MetricAccent: Sendable {
    case lime, blue, orange, violet

    var foreground: Color {
        switch self {
        case .lime: Color(hex: 0x729928)
        case .blue: Color(hex: 0x4F8294)
        case .orange: Color(hex: 0xB87637)
        case .violet: Color(hex: 0x7B6A9E)
        }
    }

    var background: Color {
        switch self {
        case .lime: Color(hex: 0xEFF7DF)
        case .blue: Color(hex: 0xE8F4F6)
        case .orange: Color(hex: 0xFBEFE2)
        case .violet: Color(hex: 0xF0ECF7)
        }
    }
}

extension View {
    /// White card with a hairline border and soft shadow (design: .metric-card, .session-card).
    func cardSurface(cornerRadius: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return background(shape.fill(Theme.Palette.surface))
            .overlay(shape.strokeBorder(Theme.Palette.hairline, lineWidth: 1))
            .shadow(color: Theme.Palette.ink.opacity(0.05), radius: 8, y: 5)
    }
}

extension Color {
    /// sRGB color from a 0xRRGGBB value.
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: 1
        )
    }
}
