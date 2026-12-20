import Combine
import XCTest

final class SequencerModelTests: XCTestCase {
    @MainActor
    func testEditingAndStepCount() {
        let model = SequencerModel()
        XCTAssertEqual(model.engine.tempo, 165)
        XCTAssertEqual(model.steps, 12)
        XCTAssertNil(model.engine.sounds)
        model.tempo = 90
        XCTAssertEqual(model.engine.tempo, 90)
        model.toggle(track: 3, step: 11)
        model.steps = 12
        XCTAssertTrue(model.pattern[3][11])
        model.steps = 1
        model.toggle(track: 3, step: 11)
        XCTAssertEqual(model.engine.numberOfSteps, 1)
        XCTAssertEqual(model.pattern, [[false], [false], [false], [false]])
        model.steps = 16
        model.toggle(track: 0, step: 15)
        model.reset()
        XCTAssertTrue(model.pattern.allSatisfy { $0.count == 16 && !$0.contains(true) })
    }

    @MainActor
    func testStopClearsPlayhead() throws {
        let model = SequencerModel()
        let started = expectation(description: "First step displayed")
        let observation = model.$currentStep.compactMap { $0 }.first().sink { step in
            XCTAssertEqual(step, 0)
            started.fulfill()
        }
        defer { observation.cancel() }
        try model.start()
        wait(for: [started], timeout: 5)
        model.stop()
        XCTAssertNil(model.currentStep)
        XCTAssertNil(model.engine.onTrigger)
        XCTAssertFalse(model.isPlaying)
    }
}
