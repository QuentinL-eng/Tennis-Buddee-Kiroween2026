import SwiftUI

/// Dark card at the top of Home: connection pill, racket name, battery, racket illustration.
struct RacketCard: View {
    let racket: RacketStatus

    var body: some View {
        copy
            .padding(.top, 25)
            .padding(.leading, 23)
            .padding(.trailing, 100)  // keeps text clear of the illustration
            .padding(.bottom, 20)
            .frame(maxWidth: .infinity, minHeight: 181, alignment: .topLeading)
            .background(alignment: .topTrailing) { backdrop }
            .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
            .shadow(color: Theme.Palette.forest.opacity(0.18), radius: 15, y: 13)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilityText)
    }

    private var copy: some View {
        VStack(alignment: .leading, spacing: 0) {
            StatusPill(
                title: racket.isConnected ? "RACKET CONNECTED" : "RACKET NOT CONNECTED",
                dotColor: racket.isConnected ? Theme.Palette.limeBright : Theme.Palette.amber
            )
            Text(racket.name)
                .font(Theme.Fonts.title)
                .tracking(-0.9)
                .foregroundStyle(Theme.Palette.inkOnDark)
                .padding(.top, 14)
            HStack(spacing: 7) {
                Image(systemName: batterySymbol)
                    .font(.system(size: 14))
                Text("\(racket.batteryPercent)% battery")
                    .font(Theme.Fonts.caption)
            }
            .foregroundStyle(Theme.Palette.inkOnDarkMuted)
            .padding(.top, 7)
        }
    }

    private var backdrop: some View {
        ZStack(alignment: .topTrailing) {
            LinearGradient(
                colors: [Theme.Palette.forest, Theme.Palette.forestDeep],
                startPoint: .leading,
                endPoint: .trailing
            )
            Circle()
                .fill(Theme.Palette.limeBright.opacity(0.13))
                .frame(width: 210, height: 210)
                .blur(radius: 3)
                .offset(x: 34, y: -55)
            RacketArt()
                .frame(width: 157, height: 196)
                .shadow(color: .black.opacity(0.28), radius: 7, y: 12)
                .offset(x: 8, y: -9)
        }
    }

    private var batterySymbol: String {
        switch racket.batteryPercent {
        case ..<13: "battery.0percent"
        case ..<38: "battery.25percent"
        case ..<63: "battery.50percent"
        case ..<88: "battery.75percent"
        default: "battery.100percent"
        }
    }

    private var accessibilityText: String {
        let state = racket.isConnected ? "connected" : "not connected"
        return "\(racket.name), \(state), \(racket.batteryPercent)% battery"
    }
}

#Preview {
    RacketCard(racket: PlaceholderData.home.racket)
        .padding()
        .background(Theme.Palette.canvas)
}
