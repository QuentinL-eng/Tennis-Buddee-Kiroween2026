import SwiftUI

/// The racket drawn in 3D from an orientation (racket frame: x along the shaft toward the tip, y across the
/// face, z out of the face; world z up). Projection is a fixed camera looking from the player's side.
struct RacketPoseView: View {
    let orientation: Orientation
    var highlightTip = false

    var body: some View {
        Canvas { ctx, size in
            let c = CGPoint(x: size.width / 2, y: size.height * 0.62)
            let scale = min(size.width, size.height) * 0.42
            func project(_ v: (Double, Double, Double)) -> CGPoint {
                let (x, y, z) = orientation.rotate(v)
                // camera: screen x = world y, screen up = world z, small depth tilt from world x
                return CGPoint(x: c.x + scale * (y + 0.25 * x), y: c.y - scale * (z + 0.15 * x))
            }
            // handle and throat
            var shaft = Path()
            shaft.move(to: project((-0.35, 0, 0)))
            shaft.addLine(to: project((0.35, 0, 0)))
            ctx.stroke(shaft, with: .color(Theme.RacketArt.handle), style: StrokeStyle(lineWidth: 9, lineCap: .round))
            // head: ellipse in the face plane, centred at the sweet spot
            var head = Path()
            for k in 0...48 {
                let t = Double(k) / 48 * 2 * .pi
                let p = project((0.62 + 0.27 * cos(t), 0.2 * sin(t), 0))
                if k == 0 { head.move(to: p) } else { head.addLine(to: p) }
            }
            ctx.fill(head, with: .color(Theme.RacketArt.strings.opacity(0.35)))
            ctx.stroke(head, with: .color(Theme.Palette.limeDeep), style: StrokeStyle(lineWidth: 6, lineJoin: .round))
            // face normal: shows which way the strings point
            var normal = Path()
            normal.move(to: project((0.62, 0, 0)))
            normal.addLine(to: project((0.62, 0, 0.22)))
            ctx.stroke(normal, with: .color(Theme.Palette.amber), style: StrokeStyle(lineWidth: 3, lineCap: .round))
            if highlightTip {
                let tip = project((0.89, 0, 0))
                ctx.fill(Path(ellipseIn: CGRect(x: tip.x - 6, y: tip.y - 6, width: 12, height: 12)),
                         with: .color(Theme.Palette.limeBright))
            }
        }
        .accessibilityLabel("Racket orientation")
    }
}
