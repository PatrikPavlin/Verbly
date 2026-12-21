import AVFoundation
import XCTest
@testable import Verbly

final class AppStylesTests: XCTestCase {
    func testKnownAndUnknownApps() {
        XCTAssertNotEqual(AppStyles.style(for: "com.apple.mail"), AppStyles.neutral)
        XCTAssertEqual(AppStyles.style(for: "com.example.unknown"), AppStyles.neutral)
    }
}

final class DictationHistoryTests: XCTestCase {
    func testKeepsTheNewest20() {
        var history = DictationHistory()
        for number in 1...25 { history.add("Dictation \(number)") }
        XCTAssertEqual(history.items.count, DictationHistory.limit)
        XCTAssertEqual(history.items.first?.text, "Dictation 25")
        XCTAssertEqual(history.items.last?.text, "Dictation 6")
        history.clear()
        XCTAssertTrue(history.items.isEmpty)
    }

    func testMenuTitles() {
        XCTAssertTrue(Dictation(text: "\n", date: Date()).menuTitle.hasSuffix("(line break)"))
        let long = Dictation(text: String(repeating: "word ", count: 30), date: Date())
        XCTAssertTrue(long.menuTitle.hasSuffix("…"))
    }
}

final class StartSoundTests: XCTestCase {
    func testIDs() {
        XCTAssertEqual(StartSound.with(id: "rise"), .rise)
        XCTAssertNil(StartSound.with(id: nil))
        XCTAssertNil(StartSound.with(id: "missing"))
        XCTAssertNil(StartSound.off.soundName)
        XCTAssertEqual(StopSound.with(id: "fall"), .fall)
        XCTAssertEqual(StopSound.default.soundName, "Pop")
        XCTAssertNil(StopSound.off.soundName)
    }

    /// The app's own sounds are in the app and short enough: DictationController drops the
    /// first 0.15 s of a recording so the mic does not pass the start sound on to Whisper.
    func testBundledSoundsExistAndAreShort() throws {
        let bundled = (StartSound.allCases.compactMap(\.soundName) + StopSound.allCases.compactMap(\.soundName))
            .filter { $0.hasPrefix("Verbly") }
        XCTAssertEqual(bundled.count, 8)
        for name in bundled {
            let url = try XCTUnwrap(Bundle.main.url(forResource: name, withExtension: "wav"), "\(name).wav is not in the app")
            let file = try AVAudioFile(forReading: url)
            let seconds = Double(file.length) / file.fileFormat.sampleRate
            XCTAssertLessThanOrEqual(seconds, 0.15, "\(name) is \(seconds) s long")
        }
    }
}
