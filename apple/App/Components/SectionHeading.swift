import SwiftUI

/// Section title with a text link on the right ("This week" / "View insights").
struct SectionHeading: View {
    let title: String
    let linkTitle: String
    let action: () -> Void

    var body: some View {
        HStack {
            Text(title)
                .font(Theme.Fonts.sectionTitle)
                .tracking(-0.6)
                .foregroundStyle(Theme.Palette.ink)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 12)
            Button(linkTitle, action: action)
                .buttonStyle(.plain)
                .font(Theme.Fonts.link)
                .foregroundStyle(Theme.Palette.limeDeep)
        }
        .padding(.top, 25)
        .padding(.bottom, 12)
    }
}

#Preview {
    SectionHeading(title: "This week", linkTitle: "View insights") {}
        .padding()
        .background(Theme.Palette.canvas)
}
