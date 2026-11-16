import SwiftUI

/// The Tennis Buddee logo (the app icon art, asset "Logo"), as a rounded tile.
struct BrandLogo: View {
    var size: CGFloat = 40

    var body: some View {
        Image("Logo")
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.225, style: .continuous))
            .accessibilityLabel("Tennis Buddee")
    }
}
