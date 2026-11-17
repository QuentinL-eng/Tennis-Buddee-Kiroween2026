import SceneKit
import SwiftUI

/// The 3D racket model on a clear background, so it sits on any card. Not interactive.
struct RacketModelView: View {
    let orientation: Orientation
    var camera: RacketScene.Camera = .elevated
    var highlightTip = false
    /// Redraw every frame (live pose); off for still poses.
    var live = true

    @State private var racket: RacketScene?

    var body: some View {
        Group {
            if let racket {
                SceneHost(scene: racket.scene, live: live)
                    .onChange(of: orientation, initial: true) { racket.update(orientation) }
                    .onChange(of: highlightTip, initial: true) { racket.showTip(highlightTip) }
            } else {
                Color.clear
            }
        }
        .onAppear { if racket == nil { racket = RacketScene(camera: camera) } }
        .accessibilityElement()
        .accessibilityLabel("Racket orientation")
    }
}

#if os(iOS)
private struct SceneHost: UIViewRepresentable {
    let scene: SCNScene
    let live: Bool

    func makeUIView(context: Context) -> SCNView {
        let v = SCNView()
        v.scene = scene
        v.backgroundColor = .clear
        v.antialiasingMode = .multisampling4X
        v.isUserInteractionEnabled = false
        v.rendersContinuously = live
        return v
    }

    func updateUIView(_ v: SCNView, context: Context) { v.rendersContinuously = live }
}
#else
private struct SceneHost: NSViewRepresentable {
    let scene: SCNScene
    let live: Bool

    func makeNSView(context: Context) -> SCNView {
        let v = SCNView()
        v.scene = scene
        v.backgroundColor = .clear
        v.antialiasingMode = .multisampling4X
        v.rendersContinuously = live
        return v
    }

    func updateNSView(_ v: SCNView, context: Context) { v.rendersContinuously = live }
}
#endif
