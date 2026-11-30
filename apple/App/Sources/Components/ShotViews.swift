import SwiftUI

/// One shot as a card row.
struct ShotRow: View {
    let shot: ShotItem
    let speedUnit: SpeedUnit

    var body: some View {
        HStack(spacing: 12) {
            Text("#\(shot.index)")
                .font(Theme.Fonts.captionHeavy)
                .foregroundStyle(Theme.Palette.inkMuted)
                .frame(width: 46, height: 48)
                .background(RoundedRectangle(cornerRadius: Theme.Radius.badge, style: .continuous)
                    .fill(MetricAccent.lime.background))
            VStack(alignment: .leading, spacing: 4) {
                Text(shot.analysed ? "\(shot.stroke) · \(shot.spin)" : "Hit")
                    .font(Theme.Fonts.rowTitle)
                    .foregroundStyle(Theme.Palette.ink)
                Text(shot.receivedAt.formatted(date: .omitted, time: .standard))
                    .font(Theme.Fonts.caption)
                    .foregroundStyle(Theme.Palette.inkMuted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if shot.analysed {
                VStack(spacing: 0) {
                    Text(speedUnit.format(shot.ballSpeed))
                        .font(Theme.Fonts.sectionTitle)
                        .foregroundStyle(Theme.Palette.limeDeep)
                    Text("ball \(speedUnit.label)").font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.inkMuted)
                }
            }
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.Palette.ink)
        }
        .padding(12)
        .cardSurface(cornerRadius: Theme.Radius.row)
        .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.row))
        .accessibilityElement(children: .combine)
    }
}

/// The last shot at a glance (Live): stroke, spin type, ball speed and where it hit the strings.
struct LastShotCard: View {
    let shot: ShotItem
    let speedUnit: SpeedUnit
    var onAskCoach: (() -> Void)?

    var body: some View {
        Card(padding: 18) {
            HStack(alignment: .center, spacing: 16) {
                VStack(alignment: .leading, spacing: 14) {
                    big("Stroke", shot.analysed ? shot.stroke : "Hit")
                    big("Spin", shot.analysed ? shot.spin : "--")
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Ball speed").font(Theme.Fonts.label).foregroundStyle(Theme.Palette.inkMuted)
                        HStack(alignment: .firstTextBaseline, spacing: 5) {
                            Text(shot.analysed ? speedUnit.format(shot.ballSpeed) : "--")
                                .font(.system(size: 40, weight: .heavy)).tracking(-1.5)
                                .foregroundStyle(Theme.Palette.limeDeep)
                            Text(speedUnit.label).font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.inkMuted)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                HitSpotView(hits: shot.analysed ? [HitSpotView.Hit(along: shot.impactAlong, across: shot.impactAcross)] : [])
                    .frame(width: 128, height: 210)
            }
            if let onAskCoach {
                AskCoachButton("Ask coach about this shot", action: onAskCoach)
                    .padding(.top, 12)
                    .accessibilityIdentifier("shot.askCoach")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("live.lastShot")
    }

    private func big(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(Theme.Fonts.label).foregroundStyle(Theme.Palette.inkMuted)
            Text(value).font(Theme.Fonts.title).tracking(-0.9).foregroundStyle(Theme.Palette.ink)
        }
    }
}

/// All numbers of one shot (shot detail).
struct ShotNumbers: View {
    let shot: ShotItem
    let speedUnit: SpeedUnit

    var body: some View {
        VStack(spacing: 0) {
            if shot.analysed {
                InfoRow("Stroke", shot.stroke)
                InfoRow("Spin type", shot.spin)
                InfoRow("Ball speed", "\(speedUnit.format(shot.ballSpeed)) \(speedUnit.label)")
                InfoRow("Swing speed", "\(speedUnit.format(shot.swingSpeed)) \(speedUnit.label)")
                InfoRow("Ball spin", "\(Int((shot.ballSpin * 60 / (2 * .pi)).rounded())) rpm")
                InfoRow("Face angle", Self.degrees(shot.faceAngle) + (shot.faceAngle >= 0 ? " open" : " closed"))
                InfoRow("Swing path", Self.degrees(shot.swingPath) + (shot.swingPath >= 0 ? " low to high" : " high to low"))
                InfoRow("Hit spot", Self.spot(shot))
            } else {
                Text("The racket could not read this hit.")
                    .font(Theme.Fonts.caption)
                    .foregroundStyle(Theme.Palette.inkMuted)
            }
            InfoRow("Sweet spot", shot.isSweet.map { $0 ? "Yes" : "No" } ?? "No audio")
            if shot.saturated {
                Label("A sensor hit its limit on this shot.", systemImage: "exclamationmark.triangle")
                    .font(Theme.Fonts.caption)
                    .foregroundStyle(Theme.Palette.amber)
                    .padding(.top, 6)
            }
        }
    }

    static func degrees(_ rad: Double) -> String { "\(Int(abs(rad * 180 / .pi).rounded()))°" }

    static func spot(_ s: ShotItem) -> String {
        let along = Int((s.impactAlong * 100).rounded()), across = Int((s.impactAcross * 100).rounded())
        let a = along == 0 ? "centred" : along > 0 ? "\(along) cm to tip" : "\(-along) cm to throat"
        let b = across == 0 ? "centred" : "\(abs(across)) cm \(across > 0 ? "left" : "right")"
        return "\(a), \(b)"
    }
}
