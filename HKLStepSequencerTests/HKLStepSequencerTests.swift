import XCTest
import HKLStepSequencer

final class HKLStepSequencerTests: XCTestCase {
    func testInitialConfiguration() {
        let sequencer = HKLStepSequencer(numOfTracks: 4, numOfSteps: 16)
        XCTAssertEqual(sequencer.numberOfTracks, 4)
        XCTAssertEqual(sequencer.numberOfSteps, 16)
        XCTAssertEqual(sequencer.tempo, 120)
    }
}
