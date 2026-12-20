import Combine
import XCTest
@testable import Sample

final class SequencerModelTests: XCTestCase {
    @MainActor
    func testEditingAndStepCount() {
        let model = SequencerModel()
        XCTAssertEqual(model.engine.tempo, 165)
        XCTAssertEqual(model.steps, 12)
        XCTAssertNil(model.engine.sounds)
        model.tempo = 90
        XCTAssertEqual(model.engine.tempo, 90)
        model.toggle(track: 0, step: 0)
        model.toggle(track: 3, step: 11)
        model.steps = 12
        XCTAssertTrue(model.pattern[3][11])
        model.steps = 1
        model.toggle(track: 3, step: 11)
        XCTAssertEqual(model.engine.numberOfSteps, 1)
        XCTAssertTrue(model.pattern[0][0])
        model.toggle(track: 3, step: 0)
        model.steps = 16
        model.steps = 17
        XCTAssertEqual(model.steps, 16)
        XCTAssertEqual(model.engine.numberOfSteps, 16)
        XCTAssertTrue(model.pattern[3][0])
        XCTAssertTrue(model.pattern[3][11])
        XCTAssertFalse(model.pattern[0][15])
        model.toggle(track: 0, step: 15)
        model.steps = 1
        model.reset()
        model.steps = 16
        XCTAssertTrue(model.pattern.allSatisfy { $0.count == 16 && !$0.contains(true) })
    }

    @MainActor
    func testStartLoadsBundledSoundsAndStopClearsPlayhead() async throws {
        let model = SequencerModel()
        model.toggle(track: 0, step: 0)
        let started = expectation(description: "First step displayed")
        let observation = model.$currentStep.compactMap { $0 }.first().sink { step in
            XCTAssertEqual(step, 0)
            started.fulfill()
        }
        defer { observation.cancel() }
        try await model.start()
        XCTAssertTrue(model.soundsLoaded)
        XCTAssertTrue(model.engine.soundsLoaded)
        XCTAssertFalse(model.isStarting)
        XCTAssertEqual(model.engine.sounds, ["kick.wav", "snare.wav", "zap.wav", "noiz.wav"])
        let result = await XCTWaiter.fulfillment(of: [started], timeout: 5)
        XCTAssertEqual(result, .completed)
        model.stop()
        XCTAssertNil(model.currentStep)
        XCTAssertNil(model.engine.onTrigger)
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
