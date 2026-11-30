import SwiftUI

/// Where on the strings the ball met the racket, drawn on the 3D racket model seen face-on (tip up): the sweet
/// spot ring, and either one dot (a single shot) or a soft heat map of many hits plus their average. Hits are in
/// metres from the sweet spot: `along` toward the tip, `across` positive to the left as the player holds it.
struct HitSpotView: View {
    struct Hit: Hashable {
        let along: Double
        let across: Double
    }

    let hits: [Hit]
    /// Shows the average crosshair (many hits) instead of a single bright dot.
    var showAverage = false

    // Where things sit on the model, in metres from the butt (display only).
    private static let viewHeight = Double(RacketScene.faceHeight)
    private static let viewCentre = Double(RacketScene.modelLength) / 2
    /// Sweet spot on the string bed, a little below the head's centre.
    private static let sweetU = 0.50
    private static let sweetRadius = 0.035
    /// The string bed as an ellipse, so the heat map stays on the strings.
    private static let bedCentreU = 0.528
    private static let bedHalfLength = 0.145
    private static let bedHalfWidth = 0.112

    @State private var image: CGImage?
    private static let hot = Color(hex: 0xE0864A)

    var body: some View {
        GeometryReader { geo in
            let h = min(geo.size.height, geo.size.width / RacketScene.faceAspect)
            let rect = CGRect(x: (geo.size.width - h * RacketScene.faceAspect) / 2, y: (geo.size.height - h) / 2,
                              width: h * RacketScene.faceAspect, height: h)
            ZStack {
                if let image {
                    Image(decorative: image, scale: 1)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: rect.width, height: rect.height)
                        .position(x: rect.midX, y: rect.midY)
                }
                Canvas { ctx, _ in draw(ctx, rect) }
            }
        }
        .task { if image == nil { image = RacketScene.faceImage(pixelHeight: 900) } }
        .accessibilityElement()
        .accessibilityLabel(hits.isEmpty ? "No hits yet" : "Where the ball hit the strings")
    }

    private func draw(_ ctx: GraphicsContext, _ rect: CGRect) {
        let k = rect.height / Self.viewHeight
        func pt(_ u: Double, _ v: Double) -> CGPoint {
            CGPoint(x: rect.midX - v * k, y: rect.midY - (u - Self.viewCentre) * k)
        }
        func circle(_ c: CGPoint, _ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)) }
        let bedCentre = pt(Self.bedCentreU, 0)
        let bed = Path(ellipseIn: CGRect(x: bedCentre.x - Self.bedHalfWidth * k, y: bedCentre.y - Self.bedHalfLength * k,
                                         width: 2 * Self.bedHalfWidth * k, height: 2 * Self.bedHalfLength * k))
        func hitPoint(_ h: Hit) -> CGPoint { pt(Self.sweetU + h.along, h.across) }

        if showAverage {
            ctx.drawLayer { layer in
                layer.clip(to: bed)
                layer.addFilter(.blur(radius: 0.018 * k))
                for h in hits {
                    layer.fill(circle(hitPoint(h), 0.022 * k),
                               with: .color(Self.hot.opacity(min(0.6, 2.4 / Double(max(hits.count, 4))))))
                }
            }
        }

        // sweet spot ring, with a light backing so it reads over the strings
        let s = pt(Self.sweetU, 0), r = Self.sweetRadius * k
        ctx.stroke(circle(s, r), with: .color(.white.opacity(0.9)), lineWidth: 5)
        ctx.stroke(circle(s, r), with: .color(Theme.Palette.limeDeep), style: StrokeStyle(lineWidth: 2.5, dash: [5, 4]))

        if showAverage, !hits.isEmpty {
            let a = hits.reduce((0.0, 0.0)) { ($0.0 + $1.along, $0.1 + $1.across) }
            let c = hitPoint(Hit(along: a.0 / Double(hits.count), across: a.1 / Double(hits.count)))
            let rr = 0.016 * k
            ctx.fill(circle(c, rr + 2), with: .color(.white))
            ctx.stroke(circle(c, rr), with: .color(Theme.Palette.ink), lineWidth: 2.5)
            var cross = Path()
            cross.move(to: CGPoint(x: c.x - rr, y: c.y)); cross.addLine(to: CGPoint(x: c.x + rr, y: c.y))
            cross.move(to: CGPoint(x: c.x, y: c.y - rr)); cross.addLine(to: CGPoint(x: c.x, y: c.y + rr))
            ctx.stroke(cross, with: .color(Theme.Palette.ink), lineWidth: 2)
        } else if let h = hits.last {
            let c = hitPoint(h), rr = 0.017 * k
            ctx.fill(circle(c, rr * 2), with: .color(Self.hot.opacity(0.3)))
            ctx.fill(circle(c, rr), with: .color(Self.hot))
            ctx.stroke(circle(c, rr), with: .color(.white), lineWidth: 2)
        }
    }
}

/// Legend under a heat map: sweet spot ring, average, most hits.
struct HitSpotLegend: View {
    var body: some View {
        HStack(spacing: 14) {
            legend(Circle().strokeBorder(Theme.Palette.limeDeep, style: StrokeStyle(lineWidth: 2, dash: [3, 3])), "Sweet spot")
            legend(Circle().strokeBorder(Theme.Palette.ink, lineWidth: 2), "Your average")
            legend(Circle().fill(Color(hex: 0xE0864A)), "Most hits")
        }
        .font(Theme.Fonts.caption)
        .foregroundStyle(Theme.Palette.inkMuted)
    }

    private func legend(_ mark: some View, _ text: String) -> some View {
        HStack(spacing: 6) {
            mark.frame(width: 13, height: 13)
            Text(text)
        }
    }
}
