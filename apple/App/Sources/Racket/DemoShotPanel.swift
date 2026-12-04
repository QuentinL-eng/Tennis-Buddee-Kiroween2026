import SwiftUI
import RacketKit
import TBProtocol

/// Simulated racket only: type the numbers for one hit and play it. For demo footage; the shot is saved as simulated.
struct DemoShotPanel: View {
    let racket: RacketStore
    @State private var stroke: StrokeType = .serve
    @State private var spin: SpinType = .topspin
    @State private var mph = 94.0
    @State private var rpm = 2300.0
    @State private var alongCm = 0.0
    @State private var acrossCm = 0.0
    @State private var sweet = true

    var body: some View {
        Card(padding: 14) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Demo shot").font(Theme.Fonts.rowTitle).foregroundStyle(Theme.Palette.ink)
                Picker("Stroke", selection: $stroke) {
                    Text("Serve").tag(StrokeType.serve)
                    Text("Forehand").tag(StrokeType.forehand)
                    Text("Backhand").tag(StrokeType.backhand)
                    Text("Volley").tag(StrokeType.volley)
                }.pickerStyle(.segmented)
                Picker("Spin", selection: $spin) {
                    Text("Topspin").tag(SpinType.topspin)
                    Text("Flat").tag(SpinType.flat)
                    Text("Slice").tag(SpinType.slice)
                }.pickerStyle(.segmented)
                field("Ball speed (mph)", $mph, "demo.mph")
                field("Ball spin (rpm)", $rpm, "demo.rpm")
                field("Hit spot along strings (cm)", $alongCm, "demo.along")
                field("Hit spot across strings (cm)", $acrossCm, "demo.across")
                Toggle("Sweet spot", isOn: $sweet).tint(Theme.Palette.limeDeep)
                Button { racket.simulateSwing(custom: spec.customShot) } label: { Label("Play this shot", systemImage: "play.fill") }
                    .buttonStyle(LimeButtonStyle())
                    .accessibilityIdentifier("demo.play")
            }
        }
        .padding(.top, 12)
    }

    private func field(_ title: String, _ value: Binding<Double>, _ id: String) -> some View {
        HStack {
            Text(title).font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.inkMuted)
            Spacer()
            TextField("0", value: value, format: .number).keyboardType(.numbersAndPunctuation)
                .multilineTextAlignment(.trailing).frame(width: 90).textFieldStyle(.roundedBorder)
                .accessibilityIdentifier(id)
        }
    }

    private var spec: DemoShotSpec {
        let strokeName = stroke == .serve ? "serve" : stroke == .backhand ? "backhand" : stroke == .volley ? "volley" : "forehand"
        let spinName = spin == .flat ? "flat" : spin == .slice ? "slice" : "topspin"
        return DemoShotSpec(stroke: strokeName, spin: spinName, mph: mph, rpm: rpm, alongCm: alongCm,
                            acrossCm: acrossCm, sweet: sweet)
    }
}
