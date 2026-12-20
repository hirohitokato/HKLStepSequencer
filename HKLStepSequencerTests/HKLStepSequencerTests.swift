import XCTest
import AVFAudio
@testable import HKLStepSequencer

final class HKLStepSequencerTests: XCTestCase {
    func testInitialConfiguration() {
        let sequencer = HKLStepSequencer(numberOfTracks: 4, numberOfSteps: 16)
        XCTAssertEqual(sequencer.numberOfTracks, 4)
        XCTAssertEqual(sequencer.numberOfSteps, 16)
        XCTAssertEqual(sequencer.tempo, 120)
    }

    private func render(_ sequencer: Sequencer, frames: Int) -> [Int16] {
        var samples = Array(repeating: Int16.max, count: frames * 2)
        sequencer.render(into: &samples, frames: frames, hostTime: 100)
        return samples
    }

    func testWaveAndMissingSound() {
        let sequencer = Sequencer(tracks: 2, steps: 1, stepsPerBeat: 1)
        #if SWIFT_PACKAGE
        let bundle = Bundle.module
        #else
        let bundle = Bundle(for: Self.self)
        #endif
        sequencer.setSounds(["kick.wav", "missing.wav"], bundle: bundle)
        XCTAssertEqual(sequencer.settings.tracks[0].voice?.samples.count, 24_932)
        XCTAssertNil(sequencer.settings.tracks[1].voice)
        sequencer.setNotes([true], track: 0)
        sequencer.start()
        XCTAssertTrue(render(sequencer, frames: 256).contains { $0 != 0 })
        sequencer.setSounds(nil)
        XCTAssertEqual(render(sequencer, frames: 2), [0, 0, 0, 0])
    }

    func testRetriggerPanGainAndTailAfterStop() {
        let sequencer = Sequencer(tracks: 1, steps: 1, stepsPerBeat: 1)
        sequencer.edit { $0.tracks[0].voice = DrumOscillator(samples: [1000, 2000, 3000, 4000]) }
        sequencer.setTempo(1_323_000) // Two frames per step.
        sequencer.setNotes([true], track: 0)
        sequencer.setGain(1, track: 0)
        sequencer.setPan(-1, track: 0)
        sequencer.start()
        XCTAssertEqual(render(sequencer, frames: 3), [998, 0, 1998, 0, 998, 0])
        sequencer.stop()
        sequencer.setPan(1, track: 0)
        XCTAssertEqual(render(sequencer, frames: 4), [0, 1998, 0, 2998, 0, 3998, 0, 0])
        sequencer.start()
        XCTAssertEqual(render(sequencer, frames: 1), [0, 998])
    }

    func testMixClipsAfterEachTrack() {
        let sequencer = Sequencer(tracks: 3, steps: 1, stepsPerBeat: 1)
        for track in 0..<3 {
            sequencer.edit { $0.tracks[track].voice = DrumOscillator(samples: [.max, .min]) }
            sequencer.setNotes([true], track: track)
            sequencer.setGain(2, track: track)
        }
        sequencer.start()
        XCTAssertEqual(render(sequencer, frames: 2), [32767, 32767, -32767, -32767])
    }

    func testClockIncludesRestsAndUsesFrameOffsetAfterResize() {
        let sequencer = Sequencer(tracks: 1, steps: 4, stepsPerBeat: 2)
        let events = (0..<3).map { expectation(description: "step \($0)") }
        sequencer.setStepCount(2)
        sequencer.setNotes([true, false], track: 0)
        sequencer.callback = { tracks, step, time in
            let index = Int((AVAudioTime.seconds(forHostTime: time - 100) * 4).rounded())
            guard events.indices.contains(index) else { return XCTFail("Unexpected timestamp") }
            XCTAssertEqual(step, index % 2)
            XCTAssertEqual(tracks, step == 0 ? [0] : [])
            XCTAssertEqual(AVAudioTime.seconds(forHostTime: time - 100), Double(index) / 4, accuracy: 1e-6)
            events[index].fulfill()
        }
        sequencer.start()
        _ = render(sequencer, frames: 22_051)
        wait(for: events, timeout: 2, enforceOrder: true)
    }

    func testChangingLoopLengthWhilePlayingPreservesHitsUntilCleared() {
        let sequencer = Sequencer(tracks: 2, steps: 4, stepsPerBeat: 1)
        sequencer.setTempo(60 * Sequencer.sampleRate) // One frame per step.
        for track in 0..<2 {
            sequencer.edit { $0.tracks[track].voice = DrumOscillator(samples: [1000]) }
            sequencer.setGain(1, track: track)
            sequencer.setPan(track == 0 ? -1 : 1, track: track)
        }
        sequencer.setNotes([true, false, true, false], track: 0)
        sequencer.setNotes([false, false, false, true], track: 1)
        sequencer.start()
        XCTAssertEqual(render(sequencer, frames: 3), [998, 0, 0, 0, 998, 0])
        sequencer.setStepCount(2)
        XCTAssertEqual(render(sequencer, frames: 4), [0, 0, 998, 0, 0, 0, 998, 0])
        sequencer.setNotes([false, true], track: 0)
        sequencer.setStepCount(5)
        XCTAssertEqual(render(sequencer, frames: 5), [998, 0, 998, 0, 0, 998, 0, 0, 0, 0])
        sequencer.setStepCount(1)
        sequencer.setNotes(nil, track: 0)
        sequencer.setStepCount(4)
        XCTAssertEqual(render(sequencer, frames: 4), [0, 0, 0, 0, 0, 998, 0, 0])
    }

    func testEditsAndInvalidValues() {
        let sequencer = Sequencer(tracks: 1, steps: 1, stepsPerBeat: 1)
        sequencer.setTempo(.nan)
        sequencer.setTempo(0)
        sequencer.setTrackCount(2)
        sequencer.setStepCount(3)
        sequencer.setNotes([false, false, true], track: 1)
        sequencer.setNotes([true], track: 1)
        sequencer.setNotes(nil, track: -1)
        sequencer.setPan(.nan, track: 0)
        sequencer.setGain(3, track: 0)
        XCTAssertEqual(sequencer.settings.tempo, 120)
        XCTAssertEqual(sequencer.settings.tracks[1].notes, [false, false, true])
        sequencer.setNotes(nil, track: 1)
        XCTAssertEqual(sequencer.settings.tracks[1].notes, [false, false, false])
    }

    func testSourceNodeRendersStereoPCM() throws {
        let sequencer = Sequencer(tracks: 1, steps: 1, stepsPerBeat: 1)
        sequencer.edit { $0.tracks[0].voice = DrumOscillator(samples: [16384, -16384]) }
        sequencer.setGain(1, track: 0)
        sequencer.setPan(-1, track: 0)
        sequencer.setNotes([true], track: 0)
        let engine = AVAudioEngine()
        let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2))
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 128)
        AudioIO.connect(sequencer, to: engine)
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 128))
        try engine.start()
        defer { engine.stop() }
        sequencer.start()
        XCTAssertEqual(try engine.renderOffline(128, to: buffer), .success)
        let channels = try XCTUnwrap(buffer.floatChannelData)
        XCTAssertEqual(channels[0][0], 0.5, accuracy: 0.001)
        XCTAssertEqual(channels[0][1], -0.5, accuracy: 0.001)
        XCTAssertEqual(channels[1][0], 0)
    }

    func testPublicCallbackReplacementAndClear() throws {
        let player = HKLStepSequencer(numberOfTracks: 2, numberOfSteps: 1)
        player.setStepSequence([true], forTrack: 0)
        player.setStepSequence([true], forTrack: 1)
        player.clearSequence(forTrack: 1)
        player.onTrigger = { _, _, _ in XCTFail("Replaced callback") }
        let event = expectation(description: "Current callback")
        player.onTrigger = { [weak player] tracks, step, _ in
            XCTAssertFalse(Thread.isMainThread)
            XCTAssertEqual(tracks, [0])
            XCTAssertEqual(step, 0)
            player?.onTrigger = nil
            event.fulfill()
        }
        try player.start()
        wait(for: [event], timeout: 5)
        player.stop()
        XCTAssertNil(player.onTrigger)
    }

    func testStartStopRestartAndRelease() throws {
        for _ in 0..<2 {
            weak var owner: HKLStepSequencer?
            try autoreleasepool {
                let player = HKLStepSequencer(numberOfTracks: 1, numberOfSteps: 1)
                owner = player
                for _ in 0..<2 {
                    let event = expectation(description: "Engine started")
                    player.onTrigger = { _, _, time in
                        XCTAssertGreaterThan(time, 0)
                        event.fulfill()
                    }
                    try player.start()
                    wait(for: [event], timeout: 5)
                    player.stop()
                    player.onTrigger = nil
                }
            }
            XCTAssertNil(owner)
        }
    }
}
