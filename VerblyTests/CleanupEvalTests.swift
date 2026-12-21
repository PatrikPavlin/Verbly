import XCTest
@testable import Verbly

/// Runs the real AI cleanup model over the test set in CleanupEvalCases.swift and writes a
/// report: which dictations came out right, which did not and why, and how long each took.
///
/// Skipped unless VERBLY_EVAL is set, because it needs the model on this Mac and takes a few
/// minutes. Run it with scripts/eval-cleanup.sh (see TESTING.md). Never runs on GitHub.
/// It reports problems instead of failing, since a small model is never perfect: compare the
/// score before and after a change to the prompt or the code.
final class CleanupEvalTests: XCTestCase {
    func testCleanupSet() async throws {
        let env = ProcessInfo.processInfo.environment
        guard let choice = env["VERBLY_EVAL"], !choice.isEmpty else {
            throw XCTSkip("Set VERBLY_EVAL to run the AI cleanup test set (scripts/eval-cleanup.sh).")
        }
        let models = choice == "all" ? CleanupModel.all : [CleanupModel.with(id: choice) ?? .default]

        var report = "# Verbly AI cleanup test\n\n"
        report += "\(Date().formatted(date: .abbreviated, time: .shortened)), "
        report += "\(ProcessInfo.processInfo.physicalMemory / 1_073_741_824) GB memory, "
        #if DEBUG
        report += "Debug build (slower than the real app)\n"
        #else
        report += "Release build\n"
        #endif

        for model in models {
            let cleaner = LLMCleaner()
            try await cleaner.load(model, onProgress: { _ in })

            var passed = 0
            var total = 0.0
            var details = ""
            for test in CleanupEvalCases.all {
                let input = Cleaner.basic(test.spoken)
                let start = Date()
                let result = await cleaner.cleanReport(input, style: test.style)
                let seconds = Date().timeIntervalSince(start)
                total += seconds

                var problems = test.problems(in: result.text)
                for (index, piece) in result.pieces.enumerated() {
                    switch piece.result {
                    case .cleaned, .skipped: break
                    case .timedOut: problems.append("piece \(index + 1) too slow, typed without AI cleanup")
                    case .rejected(let why): problems.append("piece \(index + 1) answer thrown away (\(why))")
                    }
                }
                if problems.isEmpty { passed += 1 }

                details += "\n### \(problems.isEmpty ? "PASS" : "FAIL"): \(test.name) "
                details += String(format: "(%.1f s, %d pieces)\n\n", seconds, result.pieces.count)
                for problem in problems { details += "- \(problem)\n" }
                details += "\nSpoken:\n\n" + Self.quote(test.spoken)
                details += "\nTyped:\n\n" + Self.quote(result.text)
                details += "\nPieces:\n\n"
                for (index, piece) in result.pieces.enumerated() {
                    details += "\(index + 1). \(piece.summary)\n"
                }
                for (index, piece) in result.pieces.enumerated() {
                    if case .rejected = piece.result, let output = piece.modelOutput {
                        details += "\nModel's thrown-away answer for piece \(index + 1):\n\n" + Self.quote(output)
                    }
                }
            }
            await cleaner.unload()

            let count = CleanupEvalCases.all.count
            report += "\n## \(model.title): \(passed) of \(count) passed, "
            report += String(format: "%.1f s per dictation on average\n", total / Double(count))
            report += details
        }

        print(report)
        if let path = env["VERBLY_EVAL_REPORT"], !path.isEmpty {
            try report.write(toFile: path, atomically: true, encoding: .utf8)
        }
    }

    private static func quote(_ text: String) -> String {
        text.components(separatedBy: "\n").map { "> " + $0 }.joined(separator: "\n") + "\n"
    }
}
