import SceneKit

extension RacketScene {
    /// The racket posed at `orientation`, seen from the elevated camera, on a clear background: one frame of a swing film.
    static func stillImage(_ orientation: Orientation, pixelHeight: Int) -> CGImage? {
        let s = RacketScene(camera: .elevated)
        guard s.loaded else { return nil }
        s.update(orientation)
        s.scene.background.contents = CGColor(gray: 0, alpha: 0)
        let r = SCNRenderer(device: MTLCreateSystemDefaultDevice(), options: nil)
        r.scene = s.scene
        let size = CGSize(width: pixelHeight, height: pixelHeight)
        let img = r.snapshot(atTime: 0, with: size, antialiasingMode: .multisampling4X)
        #if canImport(UIKit)
        return img.cgImage
        #else
        return img.cgImage(forProposedRect: nil, context: nil, hints: nil)
        #endif
    }
}
