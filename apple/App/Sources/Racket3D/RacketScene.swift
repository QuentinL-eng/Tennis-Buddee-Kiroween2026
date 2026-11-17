import SceneKit
import simd

/// The textured racket model in a SceneKit scene, posed from an Orientation (racket frame: x to the tip,
/// y across the face, z face normal; world z up). Display only.
@MainActor
final class RacketScene {
    enum Camera {
        /// Looks 50° down at the racket, so a racket lying flat shows its face (Live, shot replay).
        case elevated
        /// Straight at the face, for the fixed pose on the Home card.
        case front
    }

    static let modelLength: Float = 0.686  // m, a standard 27 in racket

    let scene = SCNScene()
    private let racket = SCNNode()
    private let tipDot: SCNNode
    let loaded: Bool

    init(camera: Camera) {
        let model = SCNNode()
        if let node = Self.loadModel() {
            model.addChildNode(node)
            loaded = true
        } else {
            loaded = false
        }
        model.position = SCNVector3(-Self.modelLength / 2, 0, 0)  // turn about the middle so it stays in view
        tipDot = SCNNode(geometry: SCNSphere(radius: 0.012))
        tipDot.geometry?.firstMaterial?.diffuse.contents = CGColor(srgbRed: 0.87, green: 0.66, blue: 0.36, alpha: 1)
        tipDot.geometry?.firstMaterial?.lightingModel = .constant
        tipDot.position = SCNVector3(Self.modelLength + 0.01, 0, 0)
        tipDot.isHidden = true
        model.addChildNode(tipDot)
        racket.addChildNode(model)
        scene.rootNode.addChildNode(racket)

        let cam = SCNNode()
        cam.camera = SCNCamera()
        cam.camera?.fieldOfView = 38
        cam.camera?.zNear = 0.01
        cam.camera?.zFar = 20
        switch camera {
        case .elevated: cam.position = SCNVector3(0, 0.98 * sin(50 * Float.pi / 180), 0.98 * cos(50 * Float.pi / 180))
        case .front: cam.position = SCNVector3(0, 0, 1.12)
        }
        cam.look(at: SCNVector3(0, 0, 0))
        scene.rootNode.addChildNode(cam)

        let key = SCNNode()
        key.light = SCNLight()
        key.light?.type = .directional
        key.light?.intensity = 1300
        key.eulerAngles = SCNVector3(-0.8, 0.6, 0)
        scene.rootNode.addChildNode(key)
        let fill = SCNNode()
        fill.light = SCNLight()
        fill.light?.type = .ambient
        fill.light?.intensity = 550
        scene.rootNode.addChildNode(fill)
    }

    /// The model file has the head toward -z, the face across x and the face normal along y, 8.87 units long.
    /// Map it into the racket frame at real size with the butt at x = 0 and the tip toward +x.
    private static func loadModel() -> SCNNode? {
        guard let url = Bundle.main.url(forResource: "TennisRacket", withExtension: "glb"),
              let node = try? GLBLoader.load(url: url) else { return nil }
        let s = modelLength / 8.8715
        node.simdTransform = simd_float4x4(columns: (SIMD4(0, -s, 0, 0), SIMD4(0, 0, s, 0),
                                                     SIMD4(-s, 0, 0, 0), SIMD4(4.4358 * s, 0, 0, 1)))
        return node
    }

    /// World (z up) orientation -> SceneKit (y up).
    func update(_ o: Orientation) {
        let q = simd_quatf(ix: Float(o.x), iy: Float(o.y), iz: Float(o.z), r: Float(o.w))
        racket.simdOrientation = simd_quatf(angle: -.pi / 2, axis: SIMD3(1, 0, 0)) * q
    }

    func showTip(_ on: Bool) { tipDot.isHidden = !on }
}

extension Orientation {
    /// Tip up, face toward the front camera, leaning `degrees` to the right (Home card pose).
    static func display(leaning degrees: Double) -> Orientation {
        // racket x -> world z (up), racket z -> world -y (toward the front camera), so racket y -> world -x
        // (x × y = z keeps it a rotation)
        let m = simd_double3x3(columns: (SIMD3(0, 0, 1), SIMD3(-1, 0, 0), SIMD3(0, -1, 0)))
        let lean = simd_quatd(angle: degrees * .pi / 180, axis: SIMD3(0, 1, 0))
        let q = lean * simd_quatd(m)
        return Orientation(w: q.real, x: q.imag.x, y: q.imag.y, z: q.imag.z)
    }
}
