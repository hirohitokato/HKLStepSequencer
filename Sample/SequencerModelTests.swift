import Combine
import XCTest
@testable import Sample

final class SequencerModelTests: XCTestCase {
    @MainActor
    func testIndependentLoopsAndHiddenSteps() {
        let model = SequencerModel()
        XCTAssertEqual(model.engine.tempo, 120)
        XCTAssertNil(model.engine.sounds)
        XCTAssertEqual(model.tracks.map { $0.steps }, [4, 6, 5, 8])
        XCTAssertEqual(model.tracks.map { $0.beats }, [4, 4, 3, 4])
        model.tempo = 90
        XCTAssertEqual(model.engine.tempo, 90)
        model.resize(track: 3, steps: 1, beats: 2)
        model.toggle(track: 3, step: 7)
        model.toggle(track: 3, step: 0)
        XCTAssertEqual(model.tracks[0].steps, 4)
        XCTAssertEqual(model.tracks[0].beats, 4)
        model.resize(track: 3, steps: 16, beats: 2)
        model.resize(track: 3, steps: 17, beats: 1)
        XCTAssertEqual(model.tracks[3].steps, 16)
        XCTAssertEqual(model.tracks[3].beats, 2)
        XCTAssertTrue(model.tracks[3].pads[0])
        XCTAssertTrue(model.tracks[3].pads[7])
        XCTAssertFalse(model.tracks[3].pads[15])
        model.resize(track: 3, steps: 1, beats: 3)
        model.reset()
        model.resize(track: 3, steps: 8, beats: 3)
        XCTAssertTrue(model.tracks.allSatisfy { !$0.pads.contains(true) })
        model.setGain(1.5, track: 1)
        model.setPan(-0.5, track: 2)
        model.restoreDemo()
        XCTAssertTrue(model.tracks[3].pads[7])
        XCTAssertEqual(model.tracks[3].beats, 4)
        XCTAssertEqual(model.tracks[1].gain, 1.5)
        XCTAssertEqual(model.tracks[2].pan, -0.5)
    }

    @MainActor
    func testStartLoadsBundledSoundsAndStopClearsPlayhead() async throws {
        let model = SequencerModel()
        let started = model.playheads.indices.map { expectation(description: "Track \($0)") }
        let observations = model.playheads.enumerated().map { index, playhead in
            playhead.$step.compactMap { $0 }.first().sink { step in
                XCTAssertEqual(step, 0)
                started[index].fulfill()
            }
        }
        defer { observations.forEach { $0.cancel() } }
        try await model.start()
        XCTAssertTrue(model.soundsLoaded)
        XCTAssertTrue(model.engine.soundsLoaded)
        XCTAssertFalse(model.isStarting)
        XCTAssertEqual(model.engine.sounds, ["kick.wav", "snare.wav", "zap.wav", "noiz.wav"])
        let result = await XCTWaiter.fulfillment(of: started, timeout: 5)
        XCTAssertEqual(result, .completed)
        model.resize(track: 2, steps: 1, beats: 2)
        XCTAssertNil(model.playheads[2].step)
        XCTAssertNotNil(model.playheads[0].step)
        model.stop()
        XCTAssertTrue(model.playheads.allSatisfy { $0.step == nil })
        XCTAssertNil(model.engine.onStep)
        XCTAssertFalse(model.isPlaying)
    }

    @MainActor
    func testMissingSoundIsNotReportedAsLoaded() {
        let model = SequencerModel()
        model.engine.sounds = ["kick.wav", "snare.wav", "missing.wav", "noiz.wav"]
        XCTAssertFalse(model.engine.soundsLoaded)
        XCTAssertNoThrow(try model.setSounds())
        XCTAssertTrue(model.engine.soundsLoaded)
        model.engine.sounds = nil
        XCTAssertFalse(model.engine.soundsLoaded)
    }
}
