import SwiftUI

/// One shot as a list row.
struct ShotRow: View {
    let shot: ShotItem
    let speedUnit: SpeedUnit

    var body: some View {
        HStack(spacing: 12) {
            Text("#\(shot.index)")
                .font(Theme.Fonts.captionHeavy)
                .foregroundStyle(Theme.Palette.inkMuted)
                .frame(width: 36, alignment: .leading)
            VStack(alignment: .leading, spacing: 3) {
                Text(shot.analysed ? "\(shot.stroke) · \(shot.spin)" : "Hit (no analysis)")
                    .font(Theme.Fonts.rowTitle)
                    .foregroundStyle(Theme.Palette.ink)
                Text(shot.receivedAt.formatted(date: .omitted, time: .standard))
                    .font(Theme.Fonts.caption)
                    .foregroundStyle(Theme.Palette.inkMuted)
            }
            Spacer()
            if let sweet = shot.isSweet {
                Image(systemName: sweet ? "target" : "circle.dashed")
                    .foregroundStyle(sweet ? Theme.Palette.limeDeep : Theme.Palette.amber)
                    .accessibilityLabel(sweet ? "Sweet spot" : "Off the sweet spot")
            }
            if shot.analysed {
                Text("\(speedUnit.format(shot.swingSpeed)) \(speedUnit.label)")
                    .font(Theme.Fonts.button)
                    .foregroundStyle(Theme.Palette.limeDeep)
            }
        }
        .contentShape(Rectangle())
    }
}

/// All numbers of one shot, labelled, estimates marked.
struct ShotNumbers: View {
    let shot: ShotItem
    let speedUnit: SpeedUnit

    var body: some View {
        if shot.analysed {
            LabeledContent("Stroke", value: shot.stroke)
            LabeledContent("Spin type", value: shot.spin)
            LabeledContent("Swing speed", value: "\(speedUnit.format(shot.swingSpeed)) \(speedUnit.label)")
            LabeledContent("Ball speed (estimate)", value: "\(speedUnit.format(shot.ballSpeed)) \(speedUnit.label)")
            LabeledContent("Ball spin (estimate)", value: "\(Int((shot.ballSpin * 60 / (2 * .pi)).rounded())) rpm")
            LabeledContent("Face angle", value: Self.degrees(shot.faceAngle) + (shot.faceAngle >= 0 ? " open" : " closed"))
            LabeledContent("Swing path", value: Self.degrees(shot.swingPath) + (shot.swingPath >= 0 ? " low to high" : " high to low"))
            LabeledContent("Hit spot (estimate)", value: Self.spot(shot))
        } else {
            Text("The racket could not analyse this hit (a gap in the samples).")
                .foregroundStyle(Theme.Palette.inkMuted)
        }
        LabeledContent("Sweet spot (audio)", value: shot.isSweet.map { $0 ? "Yes" : "No" } ?? "No audio")
        if shot.saturated {
            Label("A sensor hit its limit on this shot; numbers may read low.", systemImage: "exclamationmark.triangle")
                .foregroundStyle(Theme.Palette.amber)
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
