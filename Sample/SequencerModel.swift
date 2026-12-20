// Copyright 2016 Hirohito Kato. All rights reserved.
import AVFAudio
import Combine
import Foundation
import HKLStepSequencer

@MainActor
final class SequencerModel: ObservableObject {
    struct Track {
        let sound: String
        var steps: Int
        var beats: Int
        var pads: [Bool]
        var gain = 0.25
        var pan = 0.0

        init(_ sound: String, beats: Int, _ pattern: [Bool]) {
            self.sound = sound
            self.beats = beats
            steps = pattern.count
            pads = pattern + Array(repeating: false, count: range.upperBound - pattern.count)
        }
    }

    // Only the pads need to redraw at audio-clock boundaries.
    final class Playhead: ObservableObject {
        @Published var step: Int?
    }

    nonisolated static let range = 1...16
    private static let demo = [
        Track("Kick", beats: 4, [true, false, true, true]),
        Track("Snare", beats: 4, [false, true, false, false, true, false]),
        Track("Zap", beats: 3, [true, false, true, false, false]),
        Track("Noiz", beats: 4, [false, true, true, true, false, true, false, true])
    ]

    let engine = HKLStepSequencer(numberOfTracks: demo.count)
    let playheads = demo.map { _ in Playhead() }
    @Published private(set) var tracks = demo
    @Published private(set) var soundsLoaded = false
    @Published private(set) var isStarting = false
    @Published private(set) var isPlaying = false
    @Published var tempo = 120.0 {
        didSet { engine.tempo = tempo }
    }
    private var revision = 0

    init() {
        for index in tracks.indices { update(index) }
    }

    func setSounds() throws {
        guard !soundsLoaded else { return }
        engine.sounds = tracks.map { $0.sound.lowercased() + ".wav" }
        guard engine.soundsLoaded else {
            throw CocoaError(.fileReadCorruptFile, userInfo: [
                NSLocalizedDescriptionKey: "Could not load all four bundled WAV files."
            ])
        }
        soundsLoaded = true
    }

    func toggle(track: Int, step: Int) {
        guard tracks.indices.contains(track), (0..<tracks[track].steps).contains(step) else { return }
        tracks[track].pads[step].toggle()
        update(track)
    }

    func resize(track: Int, steps: Int, beats: Int) {
        guard tracks.indices.contains(track), Self.range.contains(steps), Self.range.contains(beats) else { return }
        tracks[track].steps = steps
        tracks[track].beats = beats
        playheads[track].step = nil
        update(track)
        if isStarting || isPlaying { observeSteps() }
    }

    private func update(_ index: Int) {
        let track = tracks[index]
        engine.setSequence(Array(track.pads.prefix(track.steps)), overBeats: track.beats, forTrack: index)
    }

    func setGain(_ gain: Double, track: Int) {
        tracks[track].gain = gain
        engine.setGain(gain, forTrack: track)
    }

    func setPan(_ pan: Double, track: Int) {
        tracks[track].pan = pan
        engine.setPan(pan, forTrack: track)
    }

    func reset() {
        for i in tracks.indices {
            tracks[i].pads = Array(repeating: false, count: Self.range.upperBound)
            engine.clearSequence(forTrack: i)
        }
    }

    func restoreDemo() {
        for i in tracks.indices {
            let demo = Self.demo[i]
            tracks[i].pads = demo.pads
            resize(track: i, steps: demo.steps, beats: demo.beats)
        }
    }

    func start() async throws {
        guard !isStarting else { return }
        try setSounds()
        isStarting = true
        defer { isStarting = false }
        observeSteps()
        do {
            try await engine.start()
            isPlaying = true
        } catch {
            stop()
            throw error
        }
    }

    func stop() {
        engine.stop()
        engine.onStep = nil
        isPlaying = false
        for i in tracks.indices { playheads[i].step = nil }
    }

    private func observeSteps() {
        // A scheduled highlight can outlive the pattern or playback that produced it.
        revision += 1
        engine.onStep = { [weak self, revision] event in
            let now = mach_absolute_time()
            let delay = event.hostTime > now ? AVAudioTime.seconds(forHostTime: event.hostTime - now) : 0
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                guard let self, self.isStarting || self.isPlaying, self.revision == revision,
                      event.index < self.tracks[event.track].steps else { return }
                self.playheads[event.track].step = event.index
            }
        }
    }
}
