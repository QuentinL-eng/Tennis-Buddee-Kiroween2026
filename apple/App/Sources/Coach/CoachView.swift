import AgentKit
import SwiftUI

/// The coach chat (CO-5). Opens from every "Ask coach" button with that button's question ready to send.
struct CoachView: View {
    let stores: AppStores
    let request: CoachRequest?
    @State private var draft = ""
    @State private var sentInitial = false
    @Environment(\.dismiss) private var dismiss

    private var coach: CoachStore { stores.coach }

    static let suggestions = [
        "How is my forehand?",
        "What should I work on?",
        "Make me a sweet spot drill",
        "Am I getting better this month?",
        "How was my last session?",
    ]

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    header
                    if !coach.isReady {
                        CoachModelCard(stores: stores)
                    } else if coach.messages.isEmpty {
                        intro
                    }
                    ForEach(coach.messages) { m in
                        bubble(m).id(m.id)
                    }
                    if coach.thinking {
                        HStack(spacing: 8) {
                            ProgressView().tint(Theme.Palette.limeDeep)
                            Text(thinkingText).font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.inkMuted)
                        }
                        .id("thinking")
                    }
                }
                .padding(.horizontal, Theme.Spacing.screenEdge)
                .padding(.bottom, 20)
            }
            .scrollIndicators(.hidden)
            .background(Theme.Palette.canvas.ignoresSafeArea())
            .onChange(of: coach.messages.count) {
                withAnimation { proxy.scrollTo(coach.messages.last?.id, anchor: .bottom) }
            }
            .safeAreaInset(edge: .bottom) { inputBar }
        }
        .onAppear(perform: sendInitialIfReady)
        .onChange(of: coach.isReady) { sendInitialIfReady() }
    }

    private var thinkingText: String {
        if case .loading = coach.state { return "Waking up the coach..." }
        return "Thinking..."
    }

    private func sendInitialIfReady() {
        guard !sentInitial, coach.isReady else { return }
        sentInitial = true
        if let q = request?.question { coach.ask(q) }
    }

    private var header: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 5) {
                Text("ON-DEVICE AI").font(Theme.Fonts.eyebrow).tracking(1.4).foregroundStyle(Theme.Palette.inkMuted)
                Text("Coach").font(Theme.Fonts.title).tracking(-0.9).foregroundStyle(Theme.Palette.ink)
            }
            Spacer()
            if !coach.messages.isEmpty {
                Button("Clear") { coach.clear() }
                    .buttonStyle(.plain).font(Theme.Fonts.link).foregroundStyle(Theme.Palette.limeDeep)
                    .accessibilityIdentifier("coach.clear")
            }
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.Palette.ink)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(Theme.Palette.surface))
                    .overlay(Circle().strokeBorder(Theme.Palette.hairline))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")
            .accessibilityIdentifier("coach.close")
        }
        .padding(.top, 18)
        .padding(.bottom, 8)
    }

    private var intro: some View {
        FeatureCard {
            HStack(spacing: 12) {
                BrandLogo(size: 40)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Ask about your game").font(Theme.Fonts.sectionTitle).foregroundStyle(Theme.Palette.inkOnDark)
                    Text("Your coach reads your racket's data and makes drills.")
                        .font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.inkOnDarkMuted)
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Self.suggestions, id: \.self) { s in
                    Button(s) { coach.ask(s) }
                        .buttonStyle(.plain)
                        .font(Theme.Fonts.rowTitle)
                        .foregroundStyle(Theme.Palette.inkOnDark)
                        .padding(.horizontal, 14).padding(.vertical, 10)
                        .background(Capsule().fill(Color.white.opacity(0.09)))
                        .accessibilityIdentifier("coach.suggestion")
                }
            }
            .padding(.top, 14)
        }
    }

    @ViewBuilder private func bubble(_ m: CoachStore.Message) -> some View {
        switch m.role {
        case .player:
            HStack {
                Spacer(minLength: 50)
                Text(m.text)
                    .font(Theme.Fonts.rowTitle)
                    .foregroundStyle(Theme.Palette.ink)
                    .padding(.horizontal, 14).padding(.vertical, 11)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.Palette.lime))
            }
        case .coach:
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 10) {
                    BrandLogo(size: 28)
                    Text(m.text)
                        .font(.system(.subheadline))
                        .foregroundStyle(Theme.Palette.ink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                        .accessibilityIdentifier("coach.answer")
                }
                ForEach(Array(m.cards.enumerated()), id: \.offset) { _, card in cardView(card) }
                if let note = m.note {
                    Text(note).font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.inkMuted)
                }
            }
            .padding(14)
            .cardSurface(cornerRadius: Theme.Radius.row)
        }
    }

    @ViewBuilder private func cardView(_ card: CoachCard) -> some View {
        switch card {
        case .none: EmptyView()
        case .stats(let title, let rows):
            VStack(alignment: .leading, spacing: 0) {
                Text(title.uppercased()).font(Theme.Fonts.eyebrow).tracking(1.2).foregroundStyle(Theme.Palette.inkMuted)
                    .padding(.bottom, 4)
                ForEach(rows) { InfoRow($0.label, $0.value) }
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.Palette.canvas))
        case .drill(let d):
            DrillCardView(drill: d) {
                stores.session.startDrill(d, simulated: stores.racket.isSimulated)
                if !stores.racket.isConnected { stores.racket.connect() }
                stores.router.tab = .live
                dismiss()
            }
        }
    }

    private var inputBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "sparkle").foregroundStyle(Theme.Palette.limeDeep)
            TextField("Ask your coach", text: $draft)
                .font(Theme.Fonts.rowTitle)
                .submitLabel(.send)
                .onSubmit(send)
                .accessibilityIdentifier("coach.input")
            Button(action: send) {
                Image(systemName: "arrow.up").font(.system(size: 16, weight: .heavy)).foregroundStyle(Theme.Palette.ink)
                    .frame(width: 42, height: 42)
                    .background(Circle().fill(Theme.Palette.lime))
            }
            .buttonStyle(.plain)
            .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty || coach.thinking || !coach.isReady)
            .opacity(draft.trimmingCharacters(in: .whitespaces).isEmpty || !coach.isReady ? 0.5 : 1)
            .accessibilityLabel("Send")
            .accessibilityIdentifier("coach.send")
        }
        .padding(.leading, 16).padding(.trailing, 6).padding(.vertical, 6)
        .background(Capsule().fill(Theme.Palette.surface))
        .overlay(Capsule().strokeBorder(Theme.Palette.hairline))
        .shadow(color: Theme.Palette.ink.opacity(0.06), radius: 10, y: 4)
        .padding(.horizontal, Theme.Spacing.screenEdge)
        .padding(.bottom, 8)
        .background(Theme.Palette.canvas.opacity(0.95))
    }

    private func send() {
        let q = draft
        draft = ""
        coach.ask(q)
    }
}

/// A drill from the coach with its numbers (all from the drill library) and Start (CO-4, CO-8).
struct DrillCardView: View {
    let drill: Drill
    let start: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                StatusPill(title: "DRILL")
                Spacer()
                Text("\(drill.sets) × \(drill.reps) · \(drill.restSeconds) s rest")
                    .font(Theme.Fonts.captionHeavy).foregroundStyle(Theme.Palette.inkOnDarkMuted)
            }
            Text(drill.title).font(Theme.Fonts.sectionTitle).foregroundStyle(Theme.Palette.inkOnDark)
            ForEach(Array(drill.steps.enumerated()), id: \.offset) { i, step in
                HStack(alignment: .top, spacing: 8) {
                    Text("\(i + 1)").font(Theme.Fonts.captionHeavy).foregroundStyle(Theme.Palette.ink)
                        .frame(width: 20, height: 20).background(Circle().fill(Theme.Palette.limeOnDark))
                    Text(step).font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.inkOnDark)
                }
            }
            Text("Target: \(drill.target)").font(Theme.Fonts.captionHeavy).foregroundStyle(Theme.Palette.limeOnDark)
            Button(action: start) { Label("Start drill", systemImage: "play.fill") }
                .buttonStyle(LimeButtonStyle())
                .accessibilityIdentifier("coach.startDrill")
        }
        .padding(16)
        .background(LinearGradient(colors: [Theme.Palette.forest, Theme.Palette.forestDeep],
                                   startPoint: .topLeading, endPoint: .bottomTrailing))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

/// Lime outlined "Ask coach" button used across the app (CO-6).
struct AskCoachButton: View {
    let title: String
    let action: () -> Void

    init(_ title: String = "Ask coach", action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: "sparkle")
        }
        .buttonStyle(PillButtonStyle())
    }
}
