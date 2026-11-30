import SwiftUI

/// The 2 s flash after each hit: ball speed in a ring that shows how close it was to the session's best.
struct ShotFlashScreen: View {
    let shot: WatchShot
    let mph: Bool

    var body: some View {
        VStack(spacing: 4) {
            ZStack {
                Circle().stroke(WatchTheme.blue.opacity(0.2), lineWidth: 8)
                Circle().trim(from: 0, to: max(0.001, shot.shareOfBest))
                    .stroke(WatchTheme.blue, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Circle().fill(WatchTheme.lime).padding(14)
                VStack(spacing: -4) {
                    Text(WatchMath.speedText(shot.ballSpeed, mph: mph))
                        .font(WatchTheme.display(52)).foregroundStyle(.black).minimumScaleFactor(0.6)
                    Text(WatchMath.unitText(mph: mph).uppercased())
                        .font(WatchTheme.label(12)).tracking(1).foregroundStyle(.black.opacity(0.7))
                }
            }
            .aspectRatio(1, contentMode: .fit)
            Text("\(shot.stroke.uppercased()) · \(WatchMath.percent(shot.shareOfBest)) OF BEST")
                .font(WatchTheme.label(12)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6)
            if let sweet = shot.isSweet {
                Text(sweet ? "SWEET SPOT ✓" : "OFF CENTRE")
                    .font(WatchTheme.display(13)).tracking(0.5).foregroundStyle(.black)
                    .padding(.horizontal, 10).padding(.vertical, 2)
                    .background(sweet ? WatchTheme.orange : WatchTheme.muted, in: Capsule())
            }
        }
        .padding(.horizontal, 6)
    }
}
