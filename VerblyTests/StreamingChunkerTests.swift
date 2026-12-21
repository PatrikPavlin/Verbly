import XCTest
@testable import Verbly

final class StreamingChunkerTests: XCTestCase {
    private let rate = StreamingChunker.sampleRate

    /// "Speech": a 220 Hz tone.
    private func speech(_ seconds: Double, amplitude: Float = 0.1) -> [Float] {
        (0..<Int(seconds * Double(rate))).map { i in
            amplitude * Float(sin(2 * Double.pi * 220 * Double(i) / Double(rate)))
        }
    }

    /// A pause, with a little room noise (RMS = `noise`).
    private func pause(_ seconds: Double, noise: Float = 0.001) -> [Float] {
        (0..<Int(seconds * Double(rate))).map { i in i % 2 == 0 ? noise : -noise }
    }

    private func seconds(_ samples: Int?) -> Double? {
        samples.map { Double($0) / Double(rate) }
    }

    func testKeepsListeningWhileShort() {
        XCTAssertNil(StreamingChunker.cut(in: speech(3)))
        XCTAssertNil(StreamingChunker.cut(in: []))
    }

    func testCutsInTheMiddleOfAPause() throws {
        let audio = speech(5) + pause(1) + speech(1)
        let cut = try XCTUnwrap(seconds(StreamingChunker.cut(in: audio)))
        XCTAssertEqual(cut, 5.5, accuracy: 0.11)
    }

    func testPauseTooEarlyIsNotACut() {
        // The pause is 2.5 s in: a piece would be shorter than 4 s.
        XCTAssertNil(StreamingChunker.cut(in: speech(2) + pause(1) + speech(2)))
    }

    func testShortGapBetweenWordsIsNotAPause() {
        XCTAssertNil(StreamingChunker.cut(in: speech(5) + pause(0.3) + speech(1)))
    }

    func testLastPauseWins() throws {
        let audio = speech(5) + pause(1) + speech(3) + pause(1) + speech(0.5)
        let cut = try XCTUnwrap(seconds(StreamingChunker.cut(in: audio)))
        XCTAssertEqual(cut, 9.5, accuracy: 0.11)
    }

    func testPauseInANoisyRoom() throws {
        // Room noise above the silence floor still counts as a pause next to loud speech.
        let audio = speech(5, amplitude: 0.3) + pause(1, noise: 0.01) + speech(1, amplitude: 0.3)
        let cut = try XCTUnwrap(seconds(StreamingChunker.cut(in: audio)))
        XCTAssertEqual(cut, 5.5, accuracy: 0.11)
    }

    func testLongSpeechIsCutAtItsQuietestMoment() {
        // 26 s without a pause, a little softer for 0.2 s at 10 s.
        let audio = speech(10) + speech(0.2, amplitude: 0.04) + speech(15.8)
        let cut = StreamingChunker.cut(in: audio)
        XCTAssertNotNil(cut)
        XCTAssertLessThanOrEqual(cut ?? .max, StreamingChunker.maxPiece)
        XCTAssertEqual(seconds(cut) ?? 0, 10.1, accuracy: 0.11)
    }

    func testSpeechUnderTheLimitIsNotCut() {
        XCTAssertNil(StreamingChunker.cut(in: speech(20)))
    }

    func testIsQuiet() {
        XCTAssertTrue(StreamingChunker.isQuiet([]))
        XCTAssertTrue(StreamingChunker.isQuiet(pause(1)))
        XCTAssertFalse(StreamingChunker.isQuiet(pause(1) + speech(0.3)))
    }

    func testJoinSkipsEmptyPieces() {
        XCTAssertEqual(StreamingChunker.join(["Hello there.", "", " How are you? ", " "]),
                       "Hello there. How are you?")
        XCTAssertEqual(StreamingChunker.join([]), "")
    }
}
