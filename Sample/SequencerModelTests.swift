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
        model.replacePatterns(with: [])
        XCTAssertEqual(model.tracks[3].steps, 1)
        XCTAssertEqual(model.tracks[3].beats, 3)
        model.resize(track: 3, steps: 8, beats: 3)
        XCTAssertTrue(model.tracks.allSatisfy { !$0.pads.contains(true) })
        model.setGain(1.5, track: 1)
        model.setPan(-0.5, track: 2)
        model.replacePatterns(with: SequencerModel.demo)
        XCTAssertTrue(model.tracks[3].pads[7])
        XCTAssertEqual(model.tracks[3].beats, 4)
        XCTAssertEqual(model.tracks[1].gain, 1.5)
        XCTAssertEqual(model.tracks[2].pan, -0.5)
    }

    @MainActor
    func testRhythmPresetsReplaceAllHitsAndKeepTheMix() {
        let model = SequencerModel()
        model.tempo = 98
        model.setGain(1.5, track: 1)
        model.setPan(-0.5, track: 2)
        XCTAssertFalse(model.hasPatternEdits)
        let examples = [
            ([2, 2], [[true, false], [false, false, true, true]]),
            ([3, 3], [[true, false, false], [false, true, true]]),
            ([4, 4], [[true, true, true, true], [false, true, false, true]]),
            ([2, 2], [[true, false, true, false, false, false], [false, false, false, true, false, true]]),
            ([4, 4], [[true, false, true, false], [false, true, false, true]]),
            ([1, 1], [[true], [true, false, true]]),
            ([4, 4], [[true, true, true], [true, true, true, true]]),
            ([3, 4], [[true, false, false], [true, false, false, false]])
        ]
        XCTAssertEqual(SequencerModel.presets.count, examples.count)
        for (preset, (beats, patterns)) in zip(SequencerModel.presets, examples) {
            for i in model.tracks.indices {
                model.resize(track: i, steps: 16, beats: 2)
                model.toggle(track: i, step: 15)
                model.resize(track: i, steps: 1, beats: 2)
            }
            XCTAssertTrue(model.hasPatternEdits)
            model.replacePatterns(with: preset.tracks)
            XCTAssertFalse(model.hasPatternEdits)
            XCTAssertEqual(model.tracks.prefix(2).map(\.beats), beats, preset.name)
            XCTAssertEqual(model.tracks.prefix(2).map(\.sequence), patterns, preset.name)
            for track in model.tracks.dropFirst(2) {
                XCTAssertEqual(track.steps, patterns[0].count, preset.name)
                XCTAssertEqual(track.beats, beats[0], preset.name)
            }
            XCTAssertTrue(model.tracks.allSatisfy { !$0.pads.dropFirst($0.steps).contains(true) })
            XCTAssertTrue(model.tracks.dropFirst(2).allSatisfy { !$0.pads.contains(true) })
            XCTAssertEqual(model.tempo, 98)
            XCTAssertEqual(model.tracks[1].gain, 1.5)
            XCTAssertEqual(model.tracks[2].pan, -0.5)
        }
    }

    @MainActor
    func testCodeFollowsTheCurrentPatternAndMix() {
        let model = SequencerModel()
        let demo = model.code
        XCTAssertTrue(demo.contains("numberOfTracks: 4"))
        XCTAssertTrue(demo.contains("\"kick.wav\",\n    \"snare.wav\",\n    \"zap.wav\",\n    \"noiz.wav\""))
        XCTAssertTrue(demo.contains("[false, true, true, true,\n     false, true, false, true]"))
        XCTAssertTrue(demo.hasSuffix("try await engine.start()"))
        model.toggle(track: 0, step: 1)
        XCTAssertTrue(model.hasPatternEdits)
        XCTAssertTrue(model.code.contains("[true, true, true, true]"))
        model.resize(track: 0, steps: 2, beats: 3)
        XCTAssertTrue(model.code.contains("[true, true],\n    overBeats: 3, forTrack: 0"))
        model.replacePatterns(with: SequencerModel.presets[0].tracks)
        model.tempo = 97
        model.setGain(0.6, track: 1)
        model.setPan(-0.75, track: 3)
        let code = model.code
        XCTAssertTrue(code.contains("engine.tempo = 97"))
        XCTAssertTrue(code.contains("engine.setGain(0.6, forTrack: 1)"))
        XCTAssertTrue(code.contains("engine.setPan(-0.75, forTrack: 3)"))
        XCTAssertTrue(code.contains("[false, false],\n    overBeats: 2, forTrack: 3"))
        model.replacePatterns(with: [])
        XCTAssertFalse(model.code.contains("true"))
        model.replacePatterns(with: SequencerModel.demo)
        XCTAssertTrue(model.code.contains("[true, false, true, true]"))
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
