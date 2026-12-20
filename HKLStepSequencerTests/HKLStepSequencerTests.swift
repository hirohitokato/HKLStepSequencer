import XCTest
import AVFAudio
@testable import HKLStepSequencer

final class HKLStepSequencerTests: XCTestCase {
    func testInitialConfiguration() {
        let sequencer = HKLStepSequencer(numberOfTracks: 4, beatsPerBar: 3)
        XCTAssertEqual(sequencer.numberOfTracks, 4)
        XCTAssertEqual(sequencer.beatsPerBar, 3)
        XCTAssertEqual(sequencer.tempo, 120)
    }

    private func render(_ sequencer: Sequencer, frames: Int) -> [Int16] {
        var samples = Array(repeating: Int16.max, count: frames * 2)
        sequencer.render(into: &samples, frames: frames, hostTime: 100)
        return samples
    }

    func testWaveAndMissingSound() {
        let sequencer = Sequencer(tracks: 2)
        #if SWIFT_PACKAGE
        let bundle = Bundle.module
        #else
        let bundle = Bundle(for: Self.self)
        #endif
        sequencer.setSounds(["kick.wav", "missing.wav"], bundle: bundle)
        XCTAssertEqual(sequencer.settings.tracks[0].voice?.samples.count, 24_932)
        XCTAssertNil(sequencer.settings.tracks[1].voice)
        sequencer.setSequence([true], beats: 1, track: 0)
        sequencer.start()
        XCTAssertTrue(render(sequencer, frames: 256).contains { $0 != 0 })
        sequencer.setSounds(nil)
        XCTAssertEqual(render(sequencer, frames: 2), [0, 0, 0, 0])
    }

    func testRetriggerPanGainAndTailAfterStop() {
        let sequencer = Sequencer(tracks: 1)
        sequencer.edit { $0.tracks[0].voice = DrumOscillator(samples: [1000, 2000, 3000, 4000]) }
        sequencer.setTempo(1_323_000) // Two frames per step.
        sequencer.setSequence([true], beats: 1, track: 0)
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
        let sequencer = Sequencer(tracks: 3)
        for track in 0..<3 {
            sequencer.edit { $0.tracks[track].voice = DrumOscillator(samples: [.max, .min]) }
            sequencer.setSequence([true], beats: 1, track: track)
            sequencer.setGain(2, track: track)
        }
        sequencer.start()
        XCTAssertEqual(render(sequencer, frames: 2), [32767, 32767, -32767, -32767])
    }

    func testTwoThreeAndFourShareOneBeat() {
        let sequencer = Sequencer(tracks: 3)
        sequencer.setTempo(220_500) // 12 frames per beat.
        for track in 0..<3 {
            sequencer.edit { $0.tracks[track].voice = DrumOscillator(samples: [1000]) }
            sequencer.setSequence(Array(repeating: true, count: track + 2), beats: 1, track: track)
        }
        sequencer.start()
        let output = render(sequencer, frames: 13)
        let hits = (0..<13).map { output[2 * $0] }
        let single = hits[3]
        XCTAssertGreaterThan(single, 0)
        XCTAssertEqual(hits, [3, 0, 0, 1, 1, 0, 2, 0, 1, 1, 0, 0, 3].map { $0 * single })
    }

    func testThreeAndFourBeatLoopsMeetAgainAcrossBars() {
        let sequencer = Sequencer(tracks: 2)
        sequencer.setTempo(60 * Sequencer.sampleRate)
        for track in 0..<2 {
            sequencer.edit { $0.tracks[track].voice = DrumOscillator(samples: [1000]) }
            sequencer.setPan(track == 0 ? -1 : 1, track: track)
            sequencer.setSequence([true], beats: track + 3, track: track)
        }
        sequencer.start()
        let output = render(sequencer, frames: 13)
        XCTAssertEqual((0..<13).filter { output[$0 * 2] != 0 }, [0, 3, 6, 9, 12])
        XCTAssertEqual((0..<13).filter { output[$0 * 2 + 1] != 0 }, [0, 4, 8, 12])
    }

    func testSeventhsStayOnTheClockAcrossBuffers() {
        let sequencer = Sequencer(tracks: 1)
        sequencer.setTempo(137.5)
        sequencer.setSequence(Array(repeating: true, count: 7), beats: 1, track: 0)
        sequencer.edit { $0.tracks[0].voice = DrumOscillator(samples: [1000]) }
        sequencer.start()
        var frames = [Int]()
        for buffer in 0..<301 {
            let output = render(sequencer, frames: 257)
            for i in 0..<257 where output[2 * i] != 0 { frames.append(buffer * 257 + i) }
        }
        XCTAssertEqual(frames, (0...28).map { Int((Double($0) * 44_100 * 60 / 137.5 / 7).rounded(.up)) })
    }

    func testLiveChangesKeepTheCommonBeat() {
        let sequencer = Sequencer(tracks: 1)
        sequencer.setTempo(220_500)
        sequencer.setSequence([true, true], beats: 1, track: 0)
        sequencer.edit { $0.tracks[0].voice = DrumOscillator(samples: [1000]) }
        sequencer.start()
        let initial = render(sequencer, frames: 3)
        XCTAssertGreaterThan(initial[0], 0)
        sequencer.setTempo(110_250) // At 1/4 beat, six more frames to the half beat.
        let slower = render(sequencer, frames: 7)
        XCTAssertEqual(slower.firstIndex(where: { $0 != 0 }), 12)
        sequencer.setSequence([true, true, true], beats: 2, track: 0)
        let edited = render(sequencer, frames: 8)
        XCTAssertEqual(edited.firstIndex(where: { $0 != 0 }), 6)
        sequencer.clearSequence(track: 0)
        XCTAssertEqual(sequencer.settings.tracks[0].notes, [false, false, false])
        XCTAssertFalse(render(sequencer, frames: 64).contains { $0 != 0 })
    }

    func testClockIncludesRestsAndUsesFrameOffset() {
        let sequencer = Sequencer(tracks: 1, beatsPerBar: 2)
        let events = (0..<5).map { expectation(description: "step \($0)") }
        sequencer.setSequence([true, false], beats: 1, track: 0)
        sequencer.callback = { event in
            let seconds = AVAudioTime.seconds(forHostTime: event.hostTime - 100)
            let index = Int((seconds * 4).rounded())
            guard events.indices.contains(index) else { return XCTFail("Unexpected timestamp") }
            XCTAssertEqual(event.index, index % 2)
            XCTAssertEqual(event.bar, index / 4)
            XCTAssertEqual(event.beat, index / 2 % 2)
            XCTAssertEqual(event.isHit, event.index == 0)
            XCTAssertEqual(seconds, Double(index) / 4, accuracy: 1e-6)
            events[index].fulfill()
        }
        sequencer.start()
        _ = render(sequencer, frames: 44_101)
        wait(for: events, timeout: 2, enforceOrder: true)
    }

    func testEditsAndInvalidValues() {
        let player = HKLStepSequencer(numberOfTracks: 1)
        player.tempo = .nan
        player.tempo = 0
        XCTAssertEqual(player.tempo, 120)
        player.numberOfTracks = 2
        XCTAssertTrue(player.setSequence([true, false], forTrack: 1))
        XCTAssertFalse(player.setSequence([], forTrack: 1))
        XCTAssertFalse(player.setSequence([true], overBeats: 0, forTrack: 1))
        XCTAssertFalse(player.setSequence([true], overBeats: .max, forTrack: 1))
        XCTAssertFalse(player.setSequence([true], forTrack: -1))
        player.setPan(.nan, forTrack: 0)
        player.setGain(3, forTrack: 0)
        player.tempo = 60 * Sequencer.sampleRate
        XCTAssertFalse(player.setSequence([true, true], overBeats: 1, forTrack: 1))
    }

    func testSourceNodeRendersStereoPCM() throws {
        let sequencer = Sequencer(tracks: 1)
        sequencer.edit { $0.tracks[0].voice = DrumOscillator(samples: [16384, -16384]) }
        sequencer.setGain(1, track: 0)
        sequencer.setPan(-1, track: 0)
        sequencer.setSequence([true], beats: 1, track: 0)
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

    @MainActor
    func testPublicCallbackReplacementAndClear() async throws {
        let player = HKLStepSequencer(numberOfTracks: 2)
        player.setSequence([true], forTrack: 0)
        player.setSequence([true], forTrack: 1)
        player.clearSequence(forTrack: 1)
        player.onStep = { _ in XCTFail("Replaced callback") }
        let events = [expectation(description: "Hit"), expectation(description: "Rest")]
        player.onStep = { step in
            XCTAssertFalse(Thread.isMainThread)
            XCTAssertEqual(step.isHit, step.track == 0)
            XCTAssertEqual(step.index, 0)
            events[step.track].fulfill()
        }
        try await player.start()
        let result = await XCTWaiter.fulfillment(of: events, timeout: 5, enforceOrder: true)
        XCTAssertEqual(result, .completed)
        player.stop()
        player.onStep = nil
        XCTAssertNil(player.onStep)
    }

    @MainActor
    func testStartStopRestartAndRelease() async throws {
        weak var owner: HKLStepSequencer?
        do {
            let player = HKLStepSequencer(numberOfTracks: 1)
            owner = player
            for _ in 0..<2 {
                let event = expectation(description: "Engine started")
                player.onStep = { step in
                    XCTAssertGreaterThan(step.hostTime, 0)
                    XCTAssertEqual(step.bar, 0)
                    XCTAssertEqual(step.index, 0)
                    event.fulfill()
                }
                try await player.start()
                let result = await XCTWaiter.fulfillment(of: [event], timeout: 5)
                XCTAssertEqual(result, .completed)
                player.stop()
                player.onStep = nil
            }
        }
        XCTAssertNil(owner)
    }
}
