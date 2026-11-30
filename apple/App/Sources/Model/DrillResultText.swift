import Foundation

/// The words the screens use for a drill result. Numbers come from the result, never from a model.
enum DrillResultText {
    static func headline(_ r: DrillResult) -> String {
        switch r.outcome {
        case .passed: "Passed: \(r.counted) of \(r.target)"
        case .notPassed: "Not passed: \(r.counted) of \(r.target)"
        case .noData: "No sweet-spot data"
        }
    }

    static func detail(_ r: DrillResult) -> String {
        switch r.outcome {
        case .passed, .notPassed: r.targetIsCustom ? "Your own target." : "The drill's own target."
        case .noData: "The racket gave no sweet-spot reading for these shots, so this drill can't be judged."
        }
    }
}
