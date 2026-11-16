import Foundation

/// The outline of a standard 27 in racket, in metres, for drawing only (no maths uses these numbers).
/// Coordinates: `u` along the racket from the butt (0) to the tip (`length`), `v` across the face.
/// The 2D art and the 3D pose view both draw from this one description.
enum RacketGeometry {
    static let length = 0.686
    /// Head: an ellipse, 32 cm long and 25.5 cm wide.
    static let headCenter = 0.526
    static let headHalfLength = 0.160
    static let headHalfWidth = 0.1275
    static let frameThickness = 0.013
    /// Where the throat arms leave the head, as an angle from the head's bottom point.
    static let throatAngle = 42.0 * .pi / 180
    static let shaftTop = 0.285
    static let shaftBottom = 0.215
    static let shaftWidth = 0.022
    static let handleWidth = 0.031
    static let buttLength = 0.012
    static let buttWidth = 0.037
    static let stringSpacingMain = 0.0155
    static let stringSpacingCross = 0.018

    struct Point { var u: Double; var v: Double }

    /// Head ellipse, `inset` metres inside the outer edge, as a closed loop.
    static func headLoop(inset: Double = 0, steps: Int = 72) -> [Point] {
        let a = headHalfLength - inset, b = headHalfWidth - inset
        return (0...steps).map { k in
            let t = Double(k) / Double(steps) * 2 * .pi
            return Point(u: headCenter + a * cos(t), v: b * sin(t))
        }
    }

    /// One throat arm (side = +1 or -1): a curve from the head's frame down to the top of the shaft.
    static func throatArm(side: Double, steps: Int = 16) -> [Point] {
        let a = headHalfLength - frameThickness / 2, b = headHalfWidth - frameThickness / 2
        let start = Point(u: headCenter - a * cos(throatAngle), v: side * b * sin(throatAngle))
        let end = Point(u: shaftTop, v: side * shaftWidth / 2 * 0.6)
        let control = Point(u: end.u + 0.035, v: side * 0.036)
        return (0...steps).map { k in
            let t = Double(k) / Double(steps), s = 1 - t
            return Point(u: s * s * start.u + 2 * s * t * control.u + t * t * end.u,
                         v: s * s * start.v + 2 * s * t * control.v + t * t * end.v)
        }
    }

    /// Main strings (along the racket) and cross strings, each a segment ending on the inner frame.
    static var strings: [(Point, Point)] {
        let a = headHalfLength - frameThickness, b = headHalfWidth - frameThickness
        var out: [(Point, Point)] = []
        var v = -b + stringSpacingMain / 2
        while v < b {
            let h = a * (1 - (v / b) * (v / b)).squareRoot()
            out.append((Point(u: headCenter - h, v: v), Point(u: headCenter + h, v: v)))
            v += stringSpacingMain
        }
        var u = headCenter - a + stringSpacingCross / 2
        while u < headCenter + a {
            let d = (u - headCenter) / a
            let w = b * (1 - d * d).squareRoot()
            out.append((Point(u: u, v: -w), Point(u: u, v: w)))
            u += stringSpacingCross
        }
        return out
    }
}
