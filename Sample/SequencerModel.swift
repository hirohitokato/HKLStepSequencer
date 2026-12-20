// Copyright 2016 Hirohito Kato. All rights reserved.
import AVFAudio
import Combine
import Foundation
import HKLStepSequencer

@MainActor
final class SequencerModel: ObservableObject {
    static let sounds = ["kick", "snare", "zap", "noiz"]
    static let stepRange = 1...16
    private static let emptyPattern = Array(repeating: Array(repeating: false, count: stepRange.upperBound),
                                            count: sounds.count)

    let engine: HKLStepSequencer
    @Published private(set) var pattern = SequencerModel.emptyPattern
    @Published private(set) var soundsLoaded = false
    @Published private(set) var currentStep: Int?
    @Published private(set) var isStarting = false
    @Published private(set) var isPlaying = false
    @Published var tempo = 165.0 {
        didSet { engine.tempo = tempo }
    }
    @Published var steps: Int {
        didSet {
            guard steps != oldValue else { return }
            guard Self.stepRange.contains(steps) else {
                steps = oldValue
                return
            }
            for track in pattern.indices { update(track: track) }
            currentStep = nil
            if isStarting || isPlaying { observeSteps() }
        }
    }

    private var revision = 0

    init() {
        engine = HKLStepSequencer(numberOfTracks: Self.sounds.count, beatsPerBar: 4)
        steps = 12
        engine.tempo = tempo
        for track in pattern.indices { update(track: track) }
    }

    func setSounds() throws {
        guard !soundsLoaded else { return }
        engine.sounds = Self.sounds.map { $0 + ".wav" }
        guard engine.soundsLoaded else {
            throw CocoaError(.fileReadCorruptFile, userInfo: [
                NSLocalizedDescriptionKey: "Could not load all four bundled WAV files."
            ])
        }
        soundsLoaded = true
    }

    func toggle(track: Int, step: Int) {
        guard pattern.indices.contains(track), (0..<steps).contains(step) else { return }
        pattern[track][step].toggle()
        update(track: track)
    }

    private func update(track: Int) {
        engine.setSequence(Array(pattern[track].prefix(steps)), forTrack: track)
    }

    func reset() {
        pattern = Self.emptyPattern
        for track in pattern.indices { engine.clearSequence(forTrack: track) }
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
        currentStep = nil
    }

    private func observeSteps() {
        // A main-queue update can outlive the pattern or playback that scheduled it.
        revision += 1
        engine.onStep = { [weak self, revision] event in
            guard event.track == 0 else { return }
            let hostTime = event.hostTime
            let now = mach_absolute_time()
            let delay = hostTime > now ? AVAudioTime.seconds(forHostTime: hostTime - now) : 0
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                guard let self, self.isStarting || self.isPlaying,
                      self.revision == revision, event.index < self.steps else { return }
                self.currentStep = event.index
            }
        }
    }
}
