import SwiftUI

/// Draws the racket from RacketGeometry through any projection (flat for the art, 3D for the pose view).
/// `project` maps a racket point (metres) to the canvas; `scale` is canvas points per metre, used for widths.
struct RacketRenderer {
    let project: (RacketGeometry.Point) -> CGPoint
    let scale: CGFloat
    var stringBed: Color = Theme.RacketArt.head
    var stringOpacity: Double = 0.6

    private typealias G = RacketGeometry
    private typealias P = RacketGeometry.Point

    private func path(_ points: [P], closed: Bool = false) -> Path {
        var p = Path()
        for (i, pt) in points.enumerated() {
            if i == 0 { p.move(to: project(pt)) } else { p.addLine(to: project(pt)) }
        }
        if closed { p.closeSubpath() }
        return p
    }

    private func bar(from u0: Double, to u1: Double, width: Double, in ctx: GraphicsContext, _ shading: GraphicsContext.Shading,
                     cap: CGLineCap = .butt) {
        ctx.stroke(path([P(u: u0, v: 0), P(u: u1, v: 0)]), with: shading,
                   style: StrokeStyle(lineWidth: max(1, CGFloat(width) * scale), lineCap: cap))
    }

    func draw(in ctx: GraphicsContext) {
        let frame = GraphicsContext.Shading.linearGradient(
            Gradient(colors: [Theme.RacketArt.frameTop, Theme.RacketArt.frameBottom]),
            startPoint: project(P(u: G.length, v: G.headHalfWidth)), endPoint: project(P(u: G.shaftBottom, v: -G.headHalfWidth)))

        // handle, butt cap and grip wrap
        bar(from: G.buttLength, to: G.shaftBottom, width: G.handleWidth, in: ctx, .color(Theme.RacketArt.grip))
        var wrap = Path()
        var u = G.buttLength + 0.008
        while u < G.shaftBottom - 0.02 {
            wrap.move(to: project(P(u: u, v: -G.handleWidth / 2)))
            wrap.addLine(to: project(P(u: u + 0.014, v: G.handleWidth / 2)))
            u += 0.017
        }
        ctx.stroke(wrap, with: .color(Theme.RacketArt.handle.opacity(0.55)), lineWidth: max(0.5, 0.0035 * scale))
        bar(from: 0, to: G.buttLength, width: G.buttWidth, in: ctx, frame)
        bar(from: G.shaftBottom - 0.006, to: G.shaftBottom, width: G.handleWidth * 1.08, in: ctx, frame)

        // shaft and throat arms
        bar(from: G.shaftBottom, to: G.shaftTop + 0.004, width: G.shaftWidth, in: ctx, frame)
        let arm = StrokeStyle(lineWidth: max(1, CGFloat(G.frameThickness) * scale), lineCap: .round, lineJoin: .round)
        ctx.stroke(path(G.throatArm(side: 1)), with: frame, style: arm)
        ctx.stroke(path(G.throatArm(side: -1)), with: frame, style: arm)

        // string bed and strings
        let inner = path(G.headLoop(inset: G.frameThickness), closed: true)
        ctx.fill(inner, with: .color(stringBed))
        var strings = Path()
        for (a, b) in G.strings {
            strings.move(to: project(a))
            strings.addLine(to: project(b))
        }
        ctx.stroke(strings, with: .color(Theme.RacketArt.strings.opacity(stringOpacity)), lineWidth: max(0.5, 0.0018 * scale))

        // frame ring, with a thin highlight line along it
        var ring = path(G.headLoop(), closed: true)
        ring.addPath(inner)
        ctx.fill(ring, with: frame, style: FillStyle(eoFill: true))
        ctx.stroke(path(G.headLoop(inset: G.frameThickness * 0.45), closed: true),
                   with: .color(.white.opacity(0.28)), lineWidth: max(0.5, 0.0016 * scale))
    }
}

/// The racket illustration on the Home card: the whole racket, tip up, tilted. Decorative only.
struct RacketArt: View {
    var tilt: Double = 24

    var body: some View {
        Canvas { ctx, size in
            // fit the 0.30 m x 0.70 m racket box, tip at the top
            let k = min(size.width / 0.30, size.height / 0.70)
            let cx = size.width / 2, top = (size.height - 0.70 * k) / 2
            RacketRenderer(project: { p in
                CGPoint(x: cx + CGFloat(p.v) * k, y: top + CGFloat(0.70 - p.u) * k)
            }, scale: k).draw(in: ctx)
        }
        .rotationEffect(.degrees(tilt))
        .accessibilityHidden(true)
    }
}

#Preview {
    RacketArt()
        .frame(width: 150, height: 300)
        .padding()
        .background(Theme.Palette.forest)
}
