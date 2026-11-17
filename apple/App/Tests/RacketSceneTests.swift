import Foundation
import SceneKit
import Testing
@testable import TennisBuddee

/// The bundled racket model loads and is mapped to real size along the racket frame's x axis.
@MainActor @Suite struct RacketSceneTests {
    @Test func modelLoadsAtRealSize() throws {
        let s = RacketScene(camera: .elevated)
        #expect(s.loaded)
        s.update(Orientation())
        let (lo, hi) = s.scene.rootNode.boundingBox
        #expect(abs((hi.x - lo.x) - RacketScene.modelLength) < 0.03)
        #expect(hi.y - lo.y < 0.32)  // head width ~27 cm
    }

    @Test func displayPoseIsUnit() {
        let o = Orientation.display(leaning: 28)
        #expect(abs(o.w * o.w + o.x * o.x + o.y * o.y + o.z * o.z - 1) < 1e-9)
        let tip = o.rotate((1, 0, 0))
        #expect(tip.2 > 0.8)  // tip points mostly up
    }
}
