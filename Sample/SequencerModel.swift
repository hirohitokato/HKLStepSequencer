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
        var sequence: [Bool] { Array(pads.prefix(steps)) }

        init(_ sound: String, beats: Int, _ pattern: [Bool]) {
            self.sound = sound
            self.beats = beats
            steps = pattern.count
            pads = pattern + Array(repeating: false, count: range.upperBound - pattern.count)
        }

        func sequenceCode(for index: Int) -> String {
            let rows = stride(from: 0, to: steps, by: 4).map { start in
                pads[start..<min(start + 4, steps)].map(String.init).joined(separator: ", ")
            }
            return """
            engine.setSequence(
                [\(rows.joined(separator: ",\n     "))],
                overBeats: \(beats), forTrack: \(index)
            )
            """
        }
    }

    struct Preset {
        let name: String
        let tracks: [Track]
    }

    // Only the pads need to redraw at audio-clock boundaries.
    final class Playhead: ObservableObject {
        @Published var step: Int?
    }

    nonisolated static let range = 1...16
    static let demo = [
        Track("Kick", beats: 4, [true, false, true, true]),
        Track("Snare", beats: 4, [false, true, false, false, true, false]),
        Track("Zap", beats: 3, [true, false, true, false, false]),
        Track("Noiz", beats: 4, [false, true, true, true, false, true, false, true])
    ]

    static let presets = [
        Preset(name: "2/4 · March", tracks: [
            Track("Kick", beats: 2, [true, false]),
            Track("Snare", beats: 2, [false, false, true, true])
        ]),
        Preset(name: "3/4 · Waltz", tracks: [
            Track("Kick", beats: 3, [true, false, false]),
            Track("Snare", beats: 3, [false, true, true])
        ]),
        Preset(name: "4/4 · Four on the floor", tracks: [
            Track("Kick", beats: 4, [true, true, true, true]),
            Track("Snare", beats: 4, [false, true, false, true])
        ]),
        Preset(name: "6/8 · Jig", tracks: [
            Track("Kick", beats: 2, [true, false, true, false, false, false]),
            Track("Snare", beats: 2, [false, false, false, true, false, true])
        ]),
        Preset(name: "Backbeat", tracks: [
            Track("Kick", beats: 4, [true, false, true, false]),
            Track("Snare", beats: 4, [false, true, false, true])
        ]),
        Preset(name: "Triplets with a rest", tracks: [
            Track("Kick", beats: 1, [true]),
            Track("Snare", beats: 1, [true, false, true])
        ]),
        Preset(name: "Polyrhythm · 3 against 4", tracks: [
            Track("Kick", beats: 4, [true, true, true]),
            Track("Snare", beats: 4, [true, true, true, true])
        ]),
        Preset(name: "Polymeter · 3 & 4 beats", tracks: [
            Track("Kick", beats: 3, [true, false, false]),
            Track("Snare", beats: 4, [true, false, false, false])
        ])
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
    private(set) var hasPatternEdits = false
    private var revision = 0

    init() {
        for index in tracks.indices { update(index) }
    }

    private var soundFiles: [String] { tracks.map { $0.sound.lowercased() + ".wav" } }

    var code: String {
        let parts = tracks.enumerated().map { index, track in
            """
            // \(track.sound)
            \(track.sequenceCode(for: index))
            engine.setGain(\(track.gain), forTrack: \(index))
            engine.setPan(\(track.pan), forTrack: \(index))
            """
        }
        return """
        import HKLStepSequencer

        let engine = HKLStepSequencer(
            numberOfTracks: \(tracks.count)
        )
        engine.tempo = \(tempo)
        engine.sounds = [
            \(soundFiles.map { String(reflecting: $0) }.joined(separator: ",\n    "))
        ]

        \(parts.joined(separator: "\n\n"))

        try await engine.start()
        """
    }

    func setSounds() throws {
        guard !soundsLoaded else { return }
        engine.sounds = soundFiles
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
        hasPatternEdits = true
        update(track)
    }

    func resize(track: Int, steps: Int, beats: Int) {
        guard tracks.indices.contains(track), Self.range.contains(steps), Self.range.contains(beats) else { return }
        guard tracks[track].steps != steps || tracks[track].beats != beats else { return }
        hasPatternEdits = true
        setTiming(track: track, steps: steps, beats: beats)
        if isStarting || isPlaying { observeSteps() }
    }

    private func setTiming(track: Int, steps: Int, beats: Int) {
        tracks[track].steps = steps
        tracks[track].beats = beats
        playheads[track].step = nil
        update(track)
    }

    private func update(_ index: Int) {
        let track = tracks[index]
        engine.setSequence(track.sequence, overBeats: track.beats, forTrack: index)
    }

    func setGain(_ gain: Double, track: Int) {
        tracks[track].gain = gain
        engine.setGain(gain, forTrack: track)
    }

    func setPan(_ pan: Double, track: Int) {
        tracks[track].pan = pan
        engine.setPan(pan, forTrack: track)
    }

    func replacePatterns(with patterns: [Track]) {
        for i in tracks.indices {
            let pattern = patterns.indices.contains(i) ? patterns[i] : nil
            tracks[i].pads = pattern?.pads ?? Array(repeating: false, count: Self.range.upperBound)
            if let timing = pattern ?? patterns.first {
                setTiming(track: i, steps: timing.steps, beats: timing.beats)
            } else {
                engine.clearSequence(forTrack: i)
            }
        }
        hasPatternEdits = false
        if !patterns.isEmpty && (isStarting || isPlaying) { observeSteps() }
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
