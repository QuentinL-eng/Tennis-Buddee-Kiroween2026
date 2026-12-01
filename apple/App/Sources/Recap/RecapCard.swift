import SwiftUI

/// The image people share after a session (DR-5): title, date, the swing-film still of the fastest swing and the
/// numbers that have data. Fixed size so the picture is the same on every device. Needs no account and no network.
struct RecapCardView: View {
    static let size = CGSize(width: 360, height: 450)

    let recap: SessionRecap
    let unit: SpeedUnit
    /// One frame of the best swing's film; nil when the shot has no window.
    let still: CGImage?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                BrandLogo(size: 30)
                Text("Tennis Buddee").font(Theme.Fonts.rowTitle).foregroundStyle(Theme.Palette.inkOnDark)
                Spacer()
            }
            Text(recap.title).font(Theme.Fonts.title).foregroundStyle(Theme.Palette.inkOnDark).padding(.top, 14)
            Text(recap.date.formatted(.dateTime.weekday(.wide).month(.wide).day()).uppercased())
                .font(Theme.Fonts.eyebrow).tracking(1.4).foregroundStyle(Theme.Palette.limeOnDark)
            if let still {
                Image(decorative: still, scale: 1).resizable().scaledToFit()
                    .frame(maxWidth: .infinity).frame(height: 170).padding(.top, 6)
            } else {
                Spacer(minLength: 0)
            }
            Spacer(minLength: 0)
            ForEach(Array(recap.rows(unit: unit).enumerated()), id: \.offset) { _, row in
                HStack {
                    Text(row.label).font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.inkOnDarkMuted)
                    Spacer()
                    Text(row.value).font(Theme.Fonts.rowTitle).foregroundStyle(Theme.Palette.inkOnDark)
                }
                .padding(.vertical, 4)
            }
        }
        .padding(22)
        .frame(width: Self.size.width, height: Self.size.height)
        .background(LinearGradient(colors: [Theme.Palette.forest, Theme.Palette.forestDeep], startPoint: .top, endPoint: .bottom))
    }
}

/// Turns the card into an image for the share sheet.
@MainActor
enum RecapImage {
    static func render(_ recap: SessionRecap, unit: SpeedUnit, still: CGImage?) -> CGImage? {
        let renderer = ImageRenderer(content: RecapCardView(recap: recap, unit: unit, still: still))
        renderer.scale = 3
        return renderer.cgImage
    }
}
