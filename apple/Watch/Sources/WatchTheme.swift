import SwiftUI

/// Colors and type for the watch screens, from the dark watch design (black ground, lime, blue, orange).
enum WatchTheme {
    static let lime = Color(red: 0.663, green: 0.851, blue: 0.310)
    static let blue = Color(red: 0.494, green: 0.710, blue: 0.800)
    static let orange = Color(red: 0.878, green: 0.647, blue: 0.420)
    /// Dark green-black panel (the opponent's score pane, the dark ring behind START).
    static let panel = Color(red: 0.090, green: 0.110, blue: 0.090)
    /// Dark brown pill (END & SAVE, the pause button).
    static let brown = Color(red: 0.200, green: 0.150, blue: 0.090)
    static let muted = Color(white: 0.62)
    static let violet = Color(red: 0.72, green: 0.62, blue: 0.90)

    /// Heavy condensed numbers and labels, like the design's display face.
    static func display(_ size: CGFloat) -> Font {
        .system(size: size, weight: .heavy, design: .default).width(.condensed)
    }

    static func label(_ size: CGFloat) -> Font {
        .system(size: size, weight: .bold, design: .default).width(.condensed)
    }
}
