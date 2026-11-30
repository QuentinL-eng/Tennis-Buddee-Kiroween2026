import AgentKit
import Foundation
import Testing
@testable import TennisBuddee

/// The app's coach tools and drill sessions (CO-3, CO-4, CO-8), with a scripted model in place of LFM2.5.
@MainActor @Suite struct CoachAppTests {
    func makeStores() throws -> AppStores {
        try AppStores(inMemory: true, defaults: UserDefaults(suiteName: "test-\(UUID())")!)
    }

    func swing(_ s: AppStores, times: Int) async throws {
        s.racket.connect()
        for _ in 0..<300 where !s.racket.isConnected { try await Task.sleep(for: .milliseconds(10)) }
        let want = s.session.liveShots.count + times
        for _ in 0..<times { s.racket.simulateSwing() }
        for _ in 0..<1500 where s.session.liveShots.count < want { try await Task.sleep(for: .milliseconds(10)) }
        #expect(s.session.liveShots.count == want)
    }

    @Test func toolsGiveNumbersOnlyAsPlaceholders() async throws {
        let s = try makeStores()
        try await swing(s, times: 2)
        s.refreshDerived()
        let tools = CoachTools(insights: s.insights, history: s.history, settings: s.settings)
        for call: ToolCall in [.strokeLab(stroke: .all), .lastShot, .sessionSummary,
                               .comparePeriods(stroke: .forehand, period: .week),
                               .makeDrill(focus: .sweetSpot, stroke: .forehand)] {
            let r = tools.run(call)
            #expect(!r.fallback.isEmpty, "\(call.name)")
            // nothing the model reads as plain words may hold a digit (CO-2)
            for (k, v) in r.words { #expect(!v.contains { $0.isNumber }, "\(call.name).\(k) = \(v)") }
            #expect(r.card != .none, "\(call.name)")
        }
        let lab = tools.run(.strokeLab(stroke: .forehand))
        #expect(lab.numbers["shots"] == "2")
        #expect(lab.numbers["ball_speed"]?.hasSuffix("mph") == true)
    }

    @Test func emptyDataStillAnswers() throws {
        let s = try makeStores()
        let tools = CoachTools(insights: s.insights, history: s.history, settings: s.settings)
        #expect(tools.run(.lastShot).fallback.contains("no shots"))
    }

    @Test func coachReplyUsesCodeNumbers() async throws {
        let s = try makeStores()
        try await swing(s, times: 1)
        s.refreshDerived()
        let tools = CoachTools(insights: s.insights, history: s.history, settings: s.settings)
        let runtime = Scripted(["<|tool_call_start|>[last_shot()]<|tool_call_end|>",
                                "That {stroke} left the strings at {ball_speed}."])
        let engine = CoachEngine(runtime: runtime, tools: tools)
        let r = try await engine.ask("How was my last shot?")
        let speed = s.settings.speedUnit.format(s.session.liveShots[0].ballSpeed)
        #expect(r.text == "That forehand left the strings at \(speed) mph.")
    }

    @Test func drillCountsMatchingHits() async throws {
        let s = try makeStores()
        let d = DrillLibrary.drill(focus: .consistency, stroke: .forehand)
        s.session.startDrill(d, simulated: true)
        #expect(s.session.drill == d && s.session.drillCount == 0)
        try await swing(s, times: 3)
        #expect(s.session.drillCount == 3)  // the simulated racket plays forehands
        let backhands = DrillLibrary.drill(focus: .consistency, stroke: .backhand)
        s.session.startDrill(backhands, simulated: true)
        try await swing(s, times: 1)
        #expect(s.session.drillCount == 0)
        s.session.stop()
        #expect(s.session.drill == nil)
    }

    /// A forehand lab with nothing standing out, then edited by the test.
    func lab(_ edit: (inout StrokeLab) -> Void = { _ in }) -> StrokeLab {
        var l = StrokeLab(filter: .forehand)
        l.shotCount = 40
        l.averageAlong = 0.002
        l.averageAcross = 0.002
        l.sweetRate = 0.6
        l.averageBall = 20
        l.averageSpinRpm = 1500
        l.flatShare = 0.4
        l.ballSpread = 0.1
        edit(&l)
        return l
    }

    func diag(_ tools: CoachTools, _ lab: StrokeLab, _ level: PlayerLevel, stroke: ToolStroke = .forehand,
              gaps: [Gap]? = nil, previous: Double? = nil) -> ToolResult {
        tools.diagnoseResult(lab, stroke: stroke, level: level, gaps: { _ in gaps }, previous: { _ in previous })
    }

    @Test func diagnoseGivesTheLevelsCueAndCodeNumbers() throws {
        let s = try makeStores()
        let tools = CoachTools(insights: s.insights, history: s.history, settings: s.settings)
        let toward = lab { $0.averageAlong = 0.03 }
        let club = diag(tools, toward, .club)
        #expect(club.words["advice"] == TipLibrary.all.first { $0.id == "tip.hits_toward_tip" }?.cueClub)
        // only what the texts use reaches the model: the main issue, the exact change and the steps (no gaps, no history here)
        #expect(club.numbers == ["along_cm": "3 cm", "target_change": "3 cm"])
        #expect(club.words.keys.sorted() == ["advice", "steps", "target"])
        #expect(club.words["target"]?.contains("{target_change}") == true && club.words["steps"]?.hasPrefix("Try this: ") == true)
        #expect(club.fallback.contains("3 cm toward the tip") && club.fallback.contains("3 cm closer") && !club.fallback.contains("{"))
        if case .drill(let d) = club.card { #expect(d.focus == "contact_height") } else { Issue.record("no drill card") }

        let new = diag(tools, toward, .new)
        #expect(new.words["advice"] != club.words["advice"])
        #expect(new.numbers == club.numbers)  // same facts at every level (CQ-2)
        #expect(TermGuard.check(new.fallback, level: .new) == .ok)
        for (k, v) in club.words where k != "advice" { #expect(!v.contains { $0.isNumber }, "\(k)") }
    }

    @Test func measuredGapsAreReportedOnlyAboveTheirFloors() throws {
        let s = try makeStores()
        let tools = CoachTools(insights: s.insights, history: s.history, settings: s.settings)
        let toward = lab { $0.shotCount = 80; $0.averageAlong = 0.03 }
        let loud = diag(tools, toward, .club, gaps: [Gap(.swingSpeed, -2.0), Gap(.swingPath, 3.0), Gap(.faceAngle, 5.5), Gap(.ballSpin, 100)])
        let line = try #require(loud.words["measured"])
        #expect(line.hasPrefix("Your data shows: on your shots near the middle"))
        #expect(line.contains("racket face angle is {gap1_by} more open") && line.contains("swing speed is {gap2_by} slower"))
        #expect(!line.contains("swing path") && !line.contains("spin"))  // under their floors, or beyond the two biggest
        #expect(loud.numbers["gap1_by"] == "6\u{00B0}" && loud.numbers["gap2_by"] == "4 mph")
        // nothing over a floor: the coach says the racket data does not explain it, and keeps the coached steps
        let quiet = diag(tools, toward, .club, gaps: [Gap(.swingSpeed, 0.4), Gap(.swingPath, -1), Gap(.faceAngle, 2)])
        #expect(quiet.words["measured"]?.hasPrefix("The racket data does not explain") == true)
        #expect(quiet.words["steps"] != nil && !quiet.numbers.keys.contains("gap1_by"))
        // too few shots to compare, or a tip with no metric: no measured line at all
        #expect(diag(tools, lab { $0.shotCount = 25; $0.averageAlong = 0.03 }, .club, gaps: nil).words["measured"] == nil)
        #expect(diag(tools, lab { $0.drop = (afterShot: 60, fraction: 0.08) }, .club, gaps: [Gap(.swingSpeed, -3)]).words["measured"] == nil)
    }

    @Test func progressComesFromCodeNumbersOnly() throws {
        let s = try makeStores()
        let tools = CoachTools(insights: s.insights, history: s.history, settings: s.settings)
        let toward = lab { $0.averageAlong = 0.03 }  // 3 cm now
        func line(_ prev: Double) -> String? { diag(tools, toward, .club, previous: prev).words["progress"] }
        #expect(line(4.5)?.hasSuffix("which is better.") == true)
        #expect(line(1.0)?.hasSuffix("which is worse.") == true)
        #expect(line(3.2)?.hasSuffix("which is about the same.") == true)
        #expect(diag(tools, toward, .club).words["progress"] == nil)
        #expect(diag(tools, toward, .club, previous: 4.5).numbers["prev_value"] == "5 cm")
    }

    @Test func adviceCardShowsTheSameThreeLayersWithNumbersFilled() throws {
        let s = try makeStores()
        s.settings.setPlayerLevel(.new)
        let tools = CoachTools(insights: s.insights, history: s.history, settings: s.settings)
        let stroke = ToolStroke.forehand
        let out = tools.diagnoseOutput(lab { $0.shotCount = 80; $0.averageAlong = 0.03 }, stroke: stroke, level: .new,
                                       gaps: { _ in [Gap(.swingSpeed, -2.0)] }, previous: { _ in 4.5 })
        let advice = try #require(CoachTools.makeAdvice(tip: out.tip, result: out.result, level: .new, stroke: stroke))
        #expect(advice.title == "Hits land toward the tip" && advice.isIssue)
        #expect(advice.issue.contains("3 cm") && advice.target == "Aim to move your hits 3 cm closer to the middle of the strings.")
        #expect(advice.measured?.contains("swing speed is 4 mph slower") == true)
        #expect(advice.progress?.hasSuffix("which is better.") == true)
        #expect(advice.steps.count == 3 && advice.steps[0].hasPrefix("Move your feet toward the ball"))
        #expect(advice.drillQuestion == "Make me a drill for hitting nearer the middle of the strings on my forehand.")
        // nothing on the card holds a placeholder, a digit the model could have made, or a word above the level
        for text in [advice.issue, advice.target, advice.measured, advice.progress].compactMap({ $0 }) + advice.steps {
            #expect(!text.contains("{") && TermGuard.check(text, level: .new) == .ok, "\(text)")
        }
        // no tip: no card
        let none = tools.diagnoseOutput(lab(), stroke: stroke, level: .new, gaps: { _ in nil }, previous: { _ in nil })
        #expect(CoachTools.makeAdvice(tip: none.tip, result: none.result, level: .new, stroke: stroke) == nil)
    }

    @Test func nearMiddleDrillCountsHitsByDistanceFromTheSweetSpot() {
        func hit(_ along: Double, _ across: Double, analysed: Bool = true) -> ShotItem {
            ShotItem(id: "x", index: 1, receivedAt: Date(), analysed: analysed, stroke: "Forehand", spin: "Flat", swingSpeed: 10,
                     ballSpeed: 20, ballSpin: 100, faceAngle: 0, swingPath: 0, impactAlong: along, impactAcross: across, isSweet: nil,
                     saturated: false)
        }
        let d = DrillLibrary.drill(focus: .contactHeight, stroke: .forehand)
        #expect(d.counts == .nearMiddle && d.target == "30 forehands near the middle")
        #expect(SessionStore.counts(hit(0.01, 0.01), for: d))
        #expect(!SessionStore.counts(hit(0.03, 0), for: d))
        #expect(!SessionStore.counts(hit(0, 0, analysed: false), for: d))  // no measured hit spot, no count
    }

    @Test func tipChecksAreKeptPerDayAndCompareWithAnEarlierDay() throws {
        let s = try makeStores()
        let p = s.persistence
        let day1 = Calendar.current.startOfDay(for: Date(timeIntervalSince1970: 1_800_000_000))
        let day2 = day1.addingTimeInterval(86_400)
        #expect(p.lastTipCheck(tipId: "tip.a", stroke: "forehand", before: day1) == nil)
        p.recordTipCheck(tipId: "tip.a", stroke: "forehand", day: day1, value: 4)
        p.recordTipCheck(tipId: "tip.a", stroke: "forehand", day: day1, value: 5)  // same day: updated, not doubled
        #expect(p.lastTipCheck(tipId: "tip.a", stroke: "forehand", before: day1) == nil)  // never compared with itself
        #expect(p.lastTipCheck(tipId: "tip.a", stroke: "forehand", before: day2) == 5)
        #expect(p.lastTipCheck(tipId: "tip.a", stroke: "backhand", before: day2) == nil)
        #expect(p.lastTipCheck(tipId: "tip.b", stroke: "forehand", before: day2) == nil)
        p.recordTipCheck(tipId: "tip.a", stroke: "forehand", day: day2, value: 3)
        #expect(p.lastTipCheck(tipId: "tip.a", stroke: "forehand", before: day2.addingTimeInterval(86_400)) == 3)
    }

    @Test func diagnoseSaysSoWhenNothingStandsOutOrShotsAreFew() throws {
        let s = try makeStores()
        let tools = CoachTools(insights: s.insights, history: s.history, settings: s.settings)
        let quiet = diag(tools, lab(), .club)
        #expect(quiet.words["advice"] == nil && quiet.card == .none && quiet.fallback.contains("Nothing stands out"))
        let few = diag(tools, lab { $0.shotCount = 5; $0.averageAlong = 0.05 }, .club)
        #expect(few.words["advice"] == nil && few.fallback.contains("at least \(TipLibrary.minShots)"))
    }

    @Test func diagnoseUsesFadeSpinAndSpeedStats() throws {
        let s = try makeStores()
        let tools = CoachTools(insights: s.insights, history: s.history, settings: s.settings)
        let fade = diag(tools, lab { $0.drop = (afterShot: 60, fraction: 0.08) }, .club)
        #expect(fade.numbers["fade_pct"] == "8%" && fade.numbers["fade_after_shot"] == "60")
        #expect(fade.fallback.contains("8%") && fade.fallback.contains("60"))
        let slower = diag(tools, lab { $0.ballChange = -2 }, .pro)  // 20 vs 22 m/s before
        #expect(slower.numbers["ball_change"] != nil && slower.words["advice"]?.contains("{ball_change}") == true)
        let spin = diag(tools, lab { $0.averageSpinRpm = 700 }, .new)
        #expect(spin.numbers["spin_rpm"] == "700 rpm" && spin.fallback.contains("700 rpm"))
    }

    @Test func drillWordsFollowThePlayersLevel() throws {
        let s = try makeStores()
        let tools = CoachTools(insights: s.insights, history: s.history, settings: s.settings)
        s.settings.setPlayerLevel(.new)
        for f in ToolFocus.allCases {
            let r = tools.run(.makeDrill(focus: f, stroke: .forehand))
            #expect(TermGuard.check(r.words["drill_title"] ?? "", level: .new) == .ok, "\(f)")
            #expect(TermGuard.check(r.numbers["target"] ?? "", level: .new) == .ok, "\(f)")
            #expect(TermGuard.check(r.fallback, level: .new) == .ok, "\(f)")
        }
        #expect(tools.run(.makeDrill(focus: .sweetSpot, stroke: .forehand)).numbers["target"]
            == "30 forehands on the middle of the strings")
        s.settings.setPlayerLevel(.club)
        #expect(tools.run(.makeDrill(focus: .sweetSpot, stroke: .forehand)).numbers["target"] == "30 forehands on the sweet spot")
    }

    /// The dataset generator's tool simulator (agent/dataset/toolsim.py) must say what the app says: the same inputs
    /// through CoachTools give the numbers, words and fallback text in agent/dataset/golden_tools.json.
    @Test func toolResultsMatchTheDatasetGenerator() throws {
        let root = (0..<4).reduce(URL(fileURLWithPath: #filePath)) { u, _ in u.deletingLastPathComponent() }
        let data = try Data(contentsOf: root.appendingPathComponent("agent/dataset/golden_tools.json"))
        let cases = try #require((try JSONSerialization.jsonObject(with: data) as? [String: Any])?["cases"] as? [[String: Any]])
        #expect(cases.count >= 26)
        let s = try makeStores()
        let tools = CoachTools(insights: s.insights, history: s.history, settings: s.settings)
        for c in cases {
            let name = c["name"] as? String ?? "?"
            s.settings.setSpeedUnit(SpeedUnit(rawValue: c["unit"] as? String ?? "") ?? .mph)
            let level = try #require(PlayerLevel(rawValue: c["level"] as? String ?? ""))
            let stroke = ToolStroke(rawValue: c["stroke"] as? String ?? "all") ?? .all
            let filter = CoachTools.filter(stroke)
            let lab = Self.lab(from: c["lab"] as? [String: Any] ?? [:], filter: filter)
            let raw: ToolResult
            switch c["tool"] as? String {
            case "stroke_lab": raw = tools.strokeLabResult(lab, filter)
            case "compare_periods": raw = tools.compareResult(lab, filter, days: c["days"] as? Int ?? 30)
            case "last_shot": raw = tools.lastShotResult(Self.shot(from: c["shot"] as? [String: Any] ?? [:]))
            case "diagnose":
                let gaps = (c["gaps"] as? [[Any]])?.compactMap { row -> Gap? in
                    guard let q = GapQuantity(rawValue: row[0] as? String ?? ""), let d = row[1] as? Double else { return nil }
                    return Gap(q, d)
                }
                let prev = c["prev"] as? Double
                raw = tools.diagnoseResult(lab, stroke: stroke, level: level, gaps: { _ in gaps }, previous: { _ in prev })
            case "session_summary":
                let d = c["session"] as? [String: Any] ?? [:]
                raw = tools.sessionSummaryResult(title: d["title"] as? String ?? "", shots: d["shots"] as? Int ?? 0,
                                                 seconds: d["seconds"] as? Double ?? 0, swing: d["swing"] as? Double,
                                                 ball: d["ball"] as? Double, topStroke: d["top_stroke"] as? String)
            default: Issue.record("unknown tool in \(name)"); continue
            }
            let want = try #require(c["expect"] as? [String: Any])
            let got = tools.forLevel(raw, level)
            #expect(got.numbers == want["numbers"] as? [String: String], "\(name) numbers")
            #expect(got.words == want["words"] as? [String: String], "\(name) words")
            #expect(got.fallback == want["fallback"] as? String, "\(name) fallback")
        }
    }

    static func lab(from d: [String: Any], filter: StrokeLab.Filter) -> StrokeLab {
        var l = StrokeLab(filter: filter)
        l.shotCount = d["shot_count"] as? Int ?? 0
        l.sweetRate = d["sweet_rate"] as? Double
        l.averageAlong = d["average_along"] as? Double
        l.averageAcross = d["average_across"] as? Double
        l.averageBall = d["average_ball"] as? Double
        l.ballChange = d["ball_change"] as? Double
        l.averageSpinRpm = d["average_spin_rpm"] as? Double
        l.spinChangeRpm = d["spin_change_rpm"] as? Double
        l.flatShare = d["flat_share"] as? Double
        l.ballSpread = d["ball_spread"] as? Double
        if let m = d["most_spin"] as? [Any], let name = m[0] as? String, let share = m[1] as? Double { l.mostSpin = (name, share) }
        if let f = d["drop"] as? [Any], let after = f[0] as? Int, let frac = f[1] as? Double { l.drop = (after, frac) }
        return l
    }

    static func shot(from d: [String: Any]) -> StrokeLab.Shot {
        StrokeLab.Shot(date: Date(), session: UUID(), indexInSession: 0, stroke: d["stroke"] as? Int ?? 0, spin: d["spin"] as? Int ?? 0,
                       ballSpeed: d["ball_speed"] as? Double ?? 0, ballSpin: 0, swingSpeed: 0, along: d["along"] as? Double ?? 0,
                       across: d["across"] as? Double ?? 0, isSweet: nil)
    }

    @Test func playerLevelDefaultsToClubAndPersists() {
        let defaults = UserDefaults(suiteName: "test-\(UUID())")!
        let a = SettingsStore(defaults: defaults)
        #expect(a.playerLevel == .club)
        a.setPlayerLevel(.new)
        #expect(SettingsStore(defaults: defaults).playerLevel == .new)
    }

    @Test func engineHonoursTheSavedLevel() async throws {
        let s = try makeStores()
        s.settings.setPlayerLevel(.new)
        let tools = CoachTools(insights: s.insights, history: s.history, settings: s.settings)
        let runtime = Scripted(["<|tool_call_start|>[last_shot()]<|tool_call_end|>", "Try for more topspin.", "Aim for the middle."])
        let engine = CoachEngine(runtime: runtime, tools: tools)
        let r = try await engine.ask("How was my last shot?", level: s.settings.playerLevel)
        #expect(r.trace.termRejections == 1 && r.text == "Aim for the middle.")
    }

    @Test func routerOpensCoachWithQuestion() throws {
        let s = try makeStores()
        s.router.askCoach("How is my forehand?")
        #expect(s.router.coach?.question == "How is my forehand?")
    }
}

struct Scripted: LocalModelRuntime {
    let label = "script"
    final class Q: @unchecked Sendable {
        var items: [String]
        init(_ i: [String]) { items = i }
    }
    let q: Q
    init(_ items: [String]) { q = Q(items) }
    func complete(_ messages: [ChatMessage], toolsJSON: String?, maxTokens: Int) async throws -> String {
        q.items.isEmpty ? "" : q.items.removeFirst()
    }
}
