import SwiftUI

// Building blocks taken from the Home screen's look (Figma design): canvas background, a big heavy title with
// an eyebrow above it, white hairline cards, lime primary buttons, dark forest feature cards. Every screen is built
// from these so they all match Home.

/// A scrolling screen with Home's background, edge padding and title block.
struct Screen<Content: View, Trailing: View>: View {
    let eyebrow: String?
    let title: String
    let trailing: Trailing
    let content: Content

    init(_ title: String, eyebrow: String? = nil, @ViewBuilder trailing: () -> Trailing = { EmptyView() },
         @ViewBuilder content: () -> Content) {
        self.title = title
        self.eyebrow = eyebrow
        self.trailing = trailing()
        self.content = content()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 5) {
                        if let eyebrow {
                            Text(eyebrow.uppercased())
                                .font(Theme.Fonts.eyebrow)
                                .tracking(1.4)
                                .foregroundStyle(Theme.Palette.inkMuted)
                        }
                        Text(title)
                            .font(Theme.Fonts.title)
                            .tracking(-0.9)
                            .foregroundStyle(Theme.Palette.ink)
                            .accessibilityAddTraits(.isHeader)
                    }
                    Spacer(minLength: 12)
                    trailing
                }
                .padding(.top, 15)
                .padding(.bottom, 19)
                content
            }
            .padding(.horizontal, Theme.Spacing.screenEdge)
            .padding(.bottom, 28)
        }
        .scrollIndicators(.hidden)
        .background(Theme.Palette.canvas.ignoresSafeArea())
        .hiddenNavigationBar()
    }
}

/// A pushed screen: same look, with a back button instead of the tab title position.
struct DetailScreen<Content: View, Trailing: View>: View {
    let title: String
    let eyebrow: String?
    let trailing: Trailing
    let content: Content
    @Environment(\.dismiss) private var dismiss

    init(_ title: String, eyebrow: String? = nil, @ViewBuilder trailing: () -> Trailing = { EmptyView() },
         @ViewBuilder content: () -> Content) {
        self.title = title
        self.eyebrow = eyebrow
        self.trailing = trailing()
        self.content = content()
    }

    var body: some View {
        Screen(title, eyebrow: eyebrow, trailing: { trailing }) {
            content
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            HStack {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Theme.Palette.ink)
                        .frame(width: 38, height: 38)
                        .background(Circle().fill(Theme.Palette.surface))
                        .overlay(Circle().strokeBorder(Theme.Palette.hairline))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Back")
                .accessibilityIdentifier("nav.back")
                Spacer()
            }
            .padding(.horizontal, Theme.Spacing.screenEdge)
            .padding(.top, 6)
            .background(Theme.Palette.canvas)
        }
    }
}

/// White card with Home's border and shadow.
struct Card<Content: View>: View {
    var padding: CGFloat = 16
    var radius: CGFloat = Theme.Radius.card
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardSurface(cornerRadius: radius)
    }
}

/// Home's dark gradient card (racket card), for the one feature block on a screen.
struct FeatureCard<Content: View>: View {
    var padding: CGFloat = 20
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                LinearGradient(colors: [Theme.Palette.forest, Theme.Palette.forestDeep],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            )
            .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
            .shadow(color: Theme.Palette.forest.opacity(0.18), radius: 15, y: 13)
    }
}

/// Section title without a link (SectionHeading has the link version).
struct SectionTitle: View {
    let title: String
    var trailing: String?

    init(_ title: String, trailing: String? = nil) {
        self.title = title
        self.trailing = trailing
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(Theme.Fonts.sectionTitle)
                .tracking(-0.6)
                .foregroundStyle(Theme.Palette.ink)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            if let trailing {
                Text(trailing).font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.inkMuted)
            }
        }
        .padding(.top, 25)
        .padding(.bottom, 12)
    }
}

/// Lime filled button, like Home's start button.
struct LimeButtonStyle: ButtonStyle {
    var tall = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.Fonts.button)
            .foregroundStyle(Theme.Palette.ink)
            .frame(maxWidth: .infinity, minHeight: tall ? 64 : 50)
            .background(
                RoundedRectangle(cornerRadius: Theme.Radius.button, style: .continuous)
                    .fill(Theme.Palette.lime.opacity(configuration.isPressed ? 0.8 : 1))
            )
            .shadow(color: Theme.Palette.limeDeep.opacity(0.17), radius: 9, y: 7)
            .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.button, style: .continuous))
    }
}

/// White outlined button for secondary actions.
struct SoftButtonStyle: ButtonStyle {
    var destructive = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.Fonts.button)
            .foregroundStyle(destructive ? Theme.Palette.amber : Theme.Palette.ink)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(
                RoundedRectangle(cornerRadius: Theme.Radius.button, style: .continuous)
                    .fill(Theme.Palette.surface.opacity(configuration.isPressed ? 0.7 : 1))
            )
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.button, style: .continuous)
                .strokeBorder(Theme.Palette.hairline))
            .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.button, style: .continuous))
    }
}

/// Small capsule button with a lime outline ("Make drill").
struct PillButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.Fonts.link)
            .foregroundStyle(Theme.Palette.limeDeep)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(Capsule().fill(MetricAccent.lime.background.opacity(configuration.isPressed ? 1 : 0.6)))
            .overlay(Capsule().strokeBorder(Theme.Palette.lime, lineWidth: 1.5))
    }
}

/// Filter chips ("All", "Forehand", ...). The selected one is lime.
struct ChipRow<Value: Hashable>: View {
    let items: [(Value, String)]
    @Binding var selection: Value

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(items, id: \.0) { value, label in
                    let on = value == selection
                    Button(label) { selection = value }
                        .buttonStyle(.plain)
                        .font(Theme.Fonts.rowTitle)
                        .foregroundStyle(Theme.Palette.ink)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(Capsule().fill(on ? Theme.Palette.lime : Theme.Palette.surface))
                        .overlay(Capsule().strokeBorder(on ? Color.clear : Theme.Palette.hairline))
                        .accessibilityAddTraits(on ? .isSelected : [])
                        .accessibilityIdentifier("chip.\(label)")
                }
            }
        }
        .scrollIndicators(.hidden)
    }
}

/// A label and value line inside a card.
struct InfoRow: View {
    let label: String
    let value: String

    init(_ label: String, _ value: String) {
        self.label = label
        self.value = value
    }

    var body: some View {
        HStack {
            Text(label).font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.inkMuted)
            Spacer(minLength: 12)
            Text(value).font(Theme.Fonts.rowTitle).foregroundStyle(Theme.Palette.ink).multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 7)
        .accessibilityElement(children: .combine)
    }
}

/// A tappable settings-style row: icon tile, title, subtitle, chevron.
struct NavRow: View {
    let symbol: String
    let accent: MetricAccent
    let title: String
    var subtitle: String?

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(accent.foreground)
                .frame(width: 36, height: 36)
                .background(RoundedRectangle(cornerRadius: Theme.Radius.tile, style: .continuous).fill(accent.background))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Theme.Fonts.rowTitle).foregroundStyle(Theme.Palette.ink)
                if let subtitle {
                    Text(subtitle).font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.inkMuted).lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.Palette.ink)
        }
        .padding(12)
        .cardSurface(cornerRadius: Theme.Radius.row)
        .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.row))
    }
}

/// A big number with its unit and an optional change badge ("51 mph ▲3").
struct StatTile: View {
    let label: String
    let value: String
    var unit: String = ""
    var change: Double?
    var changeText: String?
    var footnote: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(Theme.Fonts.label).foregroundStyle(Theme.Palette.inkMuted)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value).font(Theme.Fonts.title).tracking(-0.9).foregroundStyle(Theme.Palette.ink)
                    .minimumScaleFactor(0.6).lineLimit(1)
                if !unit.isEmpty { Text(unit).font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.inkMuted) }
            }
            if let change, let changeText {
                Label(changeText, systemImage: change >= 0 ? "arrowtriangle.up.fill" : "arrowtriangle.down.fill")
                    .font(Theme.Fonts.captionHeavy)
                    .foregroundStyle(change >= 0 ? Theme.Palette.limeDeep : Theme.Palette.amber)
                    .labelStyle(.titleAndIcon)
            } else if let footnote {
                Text(footnote).font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.inkMuted).lineLimit(1)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 104, alignment: .topLeading)
        .cardSurface(cornerRadius: Theme.Radius.metric)
        .accessibilityElement(children: .combine)
    }
}

/// Title of a card ("Where your backhand lands") with a muted note on the right.
struct CardHeader: View {
    let title: String
    var note: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(Theme.Fonts.sectionTitle).tracking(-0.5).foregroundStyle(Theme.Palette.ink)
            Spacer(minLength: 8)
            if let note { Text(note).font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.inkMuted) }
        }
    }
}
