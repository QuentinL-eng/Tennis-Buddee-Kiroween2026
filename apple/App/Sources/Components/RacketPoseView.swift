import SwiftUI

/// The live racket in 3D (Live tab, shot replay): the textured model posed from the racket's orientation.
struct RacketPoseView: View {
    let orientation: Orientation
    var highlightTip = false

    var body: some View {
        RacketModelView(orientation: orientation, camera: .elevated, highlightTip: highlightTip)
    }
}
