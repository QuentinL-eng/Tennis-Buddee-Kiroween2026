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
                Image(systemName: racket.isSimulated ? "wand.and.stars" : "battery.100percent.bolt")
                    .font(.system(size: 14))
                Text(batteryText)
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
            // full racket, head in the card, handle running off the bottom edge
            RacketModelView(orientation: .display(leaning: 28), camera: .front, live: false)
                .frame(width: 170, height: 290)
                .shadow(color: .black.opacity(0.3), radius: 7, y: 10)
                .offset(x: -18, y: 4)
        }
    }

    /// The board has no battery divider yet, so there is no level to show (honest data).
    private var batteryText: String {
        if racket.isSimulated { return "Simulated, no hardware" }
        switch racket.battery {
        case .notFitted: return "Battery level not measured"
        case .volts(let v): return v.formatted(.number.precision(.fractionLength(2))) + " V battery"
        case .unknown: return racket.isConnected ? "Battery unknown" : "Tap to connect"
        }
    }

    private var accessibilityText: String {
        let state = racket.isConnected ? "connected" : "not connected"
        return "\(racket.name), \(state), \(batteryText)"
    }
}

#Preview {
    RacketCard(racket: PlaceholderData.home.racket)
        .padding()
        .background(Theme.Palette.canvas)
}
