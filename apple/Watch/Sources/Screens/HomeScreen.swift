import SwiftUI

/// Home: racket state, one big START, and a hint that Match is a swipe away.
struct HomeScreen: View {
    let model: WatchModel

    var body: some View {
        let ready = model.snapshot.racketReady
        VStack(spacing: 6) {
            HStack(spacing: 5) {
                Circle().fill(ready ? WatchTheme.lime : WatchTheme.muted).frame(width: 7, height: 7)
                Text(ready ? "RACKET READY" : "NO RACKET")
                    .font(WatchTheme.label(13))
                    .tracking(0.8)
                    .foregroundStyle(.white)
            }
            Button { model.send(.start) } label: {
                ZStack {
                    Circle().fill(WatchTheme.panel)
                    Circle().fill(WatchTheme.lime).padding(5)
                    VStack(spacing: 0) {
                        Image(systemName: "play.fill").font(.system(size: 14)).foregroundStyle(.black)
                        Text("START").font(WatchTheme.display(34)).foregroundStyle(.black)
                    }
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Start session")
            Text(model.note ?? "Swipe up for Match")
                .font(WatchTheme.label(13))
                .foregroundStyle(model.note == nil ? .white : WatchTheme.orange)
                .multilineTextAlignment(.center)
                .lineLimit(2)
        }
        .padding(.horizontal, 6)
    }
}
