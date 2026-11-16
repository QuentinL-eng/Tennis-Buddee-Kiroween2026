import SwiftUI

/// The racket drawn in 3D from an orientation (racket frame: x along the shaft toward the tip, y across the
/// face, z out of the face; world z up). Fixed orthographic camera looking along world +x, tipped 50° down,
/// so a racket lying flat (identity) shows its face with the tip at the top. Display only.
struct RacketPoseView: View {
    let orientation: Orientation
    var highlightTip = false

    /// The racket turns about its middle so every pose stays in view.
    private static let pivot = RacketGeometry.length / 2
    private static let elevation = 50.0 * .pi / 180

    var body: some View {
        Canvas { ctx, size in
            let k = min(size.width, size.height) / 0.78
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let se = sin(Self.elevation), ce = cos(Self.elevation)
            func project(_ p: RacketGeometry.Point) -> CGPoint {
                let (x, y, z) = orientation.rotate((p.u - Self.pivot, p.v, 0))
                return CGPoint(x: c.x + k * y, y: c.y - k * (x * se + z * ce))
            }
            // Which side of the face points at the camera (toward the camera = (-cos e, 0, sin e)).
            let n = orientation.rotate((0, 0, 1))
            let front = -n.0 * ce + n.2 * se >= 0
            RacketRenderer(project: project, scale: k,
                           stringBed: front ? Theme.RacketArt.head : Theme.RacketArt.head.opacity(0.65),
                           stringOpacity: front ? 0.75 : 0.35).draw(in: ctx)
            if highlightTip {
                let tip = project(RacketGeometry.Point(u: RacketGeometry.length, v: 0))
                ctx.fill(Path(ellipseIn: CGRect(x: tip.x - 5, y: tip.y - 5, width: 10, height: 10)),
                         with: .color(Theme.Palette.amber))
            }
        }
        .accessibilityLabel("Racket orientation")
    }
}
