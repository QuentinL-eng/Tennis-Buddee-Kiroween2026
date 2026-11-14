import SwiftUI

/// One layer of the racket drawing. Coordinates come from the design's SVG (a 150 × 190 box)
/// and are scaled to fit the rect while keeping the aspect ratio.
struct RacketShape: Shape {
    enum Part: Sendable {
        case head, frame, stringBed, strings, throat, handle, grip
    }

    let part: Part

    private static let designSize = CGSize(width: 150, height: 190)

    func path(in rect: CGRect) -> Path {
        let size = Self.designSize
        let scale = min(rect.width / size.width, rect.height / size.height)
        let transform = CGAffineTransform(
            translationX: rect.midX - size.width * scale / 2,
            y: rect.midY - size.height * scale / 2
        ).scaledBy(x: scale, y: scale)
        return designPath.applying(transform)
    }

    private var designPath: Path {
        var path = Path()
        switch part {
        case .head:
            path.addEllipse(in: Self.ellipse(rx: 46, ry: 57))
        case .frame:
            // A ring: filled with the even-odd rule so the inside stays open.
            path.addEllipse(in: Self.ellipse(rx: 44, ry: 55))
            path.addEllipse(in: Self.ellipse(rx: 38, ry: 49))
        case .stringBed:
            path.addEllipse(in: Self.ellipse(rx: 38, ry: 49))
        case .strings:
            for x in stride(from: 39.0, through: 111.0, by: 9.0) {
                path.move(to: CGPoint(x: x, y: -5))
                path.addLine(to: CGPoint(x: x, y: 112))
            }
            for y in stride(from: 12.0, through: 96.0, by: 12.0) {
                path.move(to: CGPoint(x: 30, y: y))
                path.addLine(to: CGPoint(x: 120, y: y))
            }
        case .throat:
            path.move(to: CGPoint(x: 60, y: 106))
            path.addLine(to: CGPoint(x: 90, y: 106))
            path.addLine(to: CGPoint(x: 85, y: 130))
            path.addLine(to: CGPoint(x: 65, y: 130))
            path.closeSubpath()
        case .handle:
            path.addRoundedRect(
                in: CGRect(x: 66, y: 125, width: 18, height: 65),
                cornerSize: CGSize(width: 7, height: 7)
            )
        case .grip:
            for y in stride(from: 133.0, through: 169.0, by: 9.0) {
                path.move(to: CGPoint(x: 68, y: y))
                path.addLine(to: CGPoint(x: 82, y: y))
            }
        }
        return path
    }

    /// Ellipse centered on the racket head, (75, 53) in design coordinates.
    private static func ellipse(rx: CGFloat, ry: CGFloat) -> CGRect {
        CGRect(x: 75 - rx, y: 53 - ry, width: rx * 2, height: ry * 2)
    }
}

/// The full racket illustration, tilted 17° as in the design. Decorative only.
struct RacketArt: View {
    var body: some View {
        ZStack {
            RacketShape(part: .head)
                .fill(Theme.RacketArt.head)
            RacketShape(part: .strings)
                .stroke(Theme.RacketArt.strings, lineWidth: 1)
                .opacity(0.55)
                .clipShape(RacketShape(part: .stringBed))
            RacketShape(part: .frame)
                .fill(
                    LinearGradient(
                        colors: [Theme.RacketArt.frameTop, Theme.RacketArt.frameBottom],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    style: FillStyle(eoFill: true)
                )
            RacketShape(part: .throat)
                .fill(Theme.RacketArt.throat)
            RacketShape(part: .handle)
                .fill(Theme.RacketArt.handle)
            RacketShape(part: .grip)
                .stroke(Theme.RacketArt.grip, lineWidth: 2)
        }
        .rotationEffect(.degrees(17))
        .accessibilityHidden(true)
    }
}

#Preview {
    RacketArt()
        .frame(width: 157, height: 196)
        .padding()
        .background(Theme.Palette.forest)
}
