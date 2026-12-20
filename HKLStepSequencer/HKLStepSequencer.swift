// Copyright 2018 Hirohito Kato. All rights reserved.

/// A shared beat clock with independently looping, monophonic sample tracks.
public final class HKLStepSequencer: Sendable {
    /// One step boundary, including rests. All indices are zero-based.
    public struct Step: Sendable {
        public let track: Int
        public let index: Int
        public let isHit: Bool
        public let bar: Int
        /// The whole beat containing this step, within its bar.
        public let beat: Int
        /// The scheduled render time in mach_absolute_time units.
        public let hostTime: UInt64
    }

    private let sequencer: Sequencer
    private let audio: AudioIO

    /// Both counts must be positive. The default bar has four beats.
    public init(numberOfTracks: Int, beatsPerBar: Int = 4) {
        sequencer = Sequencer(tracks: numberOfTracks, beatsPerBar: beatsPerBar)
        audio = AudioIO(sequencer: sequencer)
    }

    /// Receives each track's steps on a serial background queue, in track order for ties.
    public var onStep: (@Sendable (Step) -> Void)? {
        get { sequencer.callback }
        set { sequencer.callback = newValue }
    }

    /// Shared beats per minute. Defaults to 120, with 0.1 BPM resolution.
    public var tempo: Double {
        get { Double(sequencer.settings.rate) / 10 }
        set { sequencer.setTempo(newValue) }
    }

    /// The default sequence length and the unit for counting bars.
    public var beatsPerBar: Int { sequencer.beatsPerBar }

    /// Changing the track count stops playback and resets all sequences.
    public var numberOfTracks: Int {
        get { sequencer.settings.tracks.count }
        set { sequencer.setTrackCount(newValue) }
    }

    /// One mono 16-bit PCM resource name per track in the main bundle.
    public var sounds: [String]? {
        get { sequencer.settings.sounds }
        set { sequencer.setSounds(newValue) }
    }

    /// True when every track has a successfully decoded sample.
    public var soundsLoaded: Bool {
        sequencer.settings.tracks.allSatisfy { $0.voice != nil }
    }

    /// Spaces the steps evenly across the given beats, defaulting to one bar.
    /// True retriggers the sample. False is a rest. Returns false for an invalid pattern or track.
    @discardableResult
    public func setSequence(_ steps: [Bool], overBeats beats: Int? = nil, forTrack track: Int) -> Bool {
        sequencer.setSequence(steps, beats: beats ?? beatsPerBar, track: track)
    }

    /// Replaces the track's hits with rests, keeping its length and spacing.
    public func clearSequence(forTrack track: Int) {
        sequencer.clearSequence(track: track)
    }

    /// Gain from 0 (mute) to 2 (double).
    public func setGain(_ gain: Double, forTrack track: Int) {
        sequencer.setGain(gain, track: track)
    }

    /// Pan from -1 (left) to 1 (right).
    public func setPan(_ position: Double, forTrack track: Int) {
        sequencer.setPan(position, track: track)
    }

    /// Starts all tracks at beat zero if stopped. Throws if audio setup fails.
    public func start() async throws {
        try await audio.start()
    }

    /// Stops new triggers and lets sounds already playing finish.
    public func stop() {
        audio.stop()
    }
}
