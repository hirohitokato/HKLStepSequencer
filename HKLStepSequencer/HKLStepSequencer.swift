// Copyright 2018 Hirohito Kato. All rights reserved.

/// A step sequencer with one monophonic voice per track.
public final class HKLStepSequencer: Sendable {
    /// Track and step indices start at zero. The timestamp uses the mach_absolute_time clock.
    public typealias TriggerCallback = @Sendable (_ tracks: [Int], _ step: Int, _ hostTime: UInt64) -> Void

    private let sequencer: Sequencer
    private let audio: AudioIO

    /// Track count, step count and steps per beat must all be positive.
    public init(numberOfTracks: Int, numberOfSteps: Int, stepsPerBeat: Int = 1) {
        sequencer = Sequencer(tracks: numberOfTracks, steps: numberOfSteps, stepsPerBeat: stepsPerBeat)
        audio = AudioIO(sequencer: sequencer)
    }

    /// Fires on a serial background queue, including steps with no active tracks.
    public var onTrigger: TriggerCallback? {
        get { sequencer.callback }
        set { sequencer.callback = newValue }
    }

    /// Beats per minute. Defaults to 120.
    public var tempo: Double {
        get { sequencer.settings.tempo }
        set { sequencer.setTempo(newValue) }
    }

    /// Changing the number of tracks stops playback and clears the pattern.
    public var numberOfTracks: Int {
        get { sequencer.settings.tracks.count }
        set { sequencer.setTrackCount(newValue) }
    }

    /// The loop length. Hits outside a shorter loop return when the loop grows again.
    public var numberOfSteps: Int {
        get { sequencer.settings.steps }
        set { sequencer.setStepCount(newValue) }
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

    /// Supply one value per step in the current loop. Hits outside the loop are unchanged.
    /// A true value starts the sound from its beginning.
    public func setStepSequence(_ sequence: [Bool], forTrack track: Int) {
        sequencer.setNotes(sequence, track: track)
    }

    /// Clears the entire track, including any hits beyond the current loop.
    public func clearSequence(forTrack track: Int) {
        sequencer.setNotes(nil, track: track)
    }

    /// Gain from 0 (mute) to 2 (double).
    public func setAmpGain(_ gain: Double, forTrack track: Int) {
        sequencer.setGain(gain, track: track)
    }

    /// Pan from -1 (left) to 1 (right).
    public func setPanPosition(_ position: Double, forTrack track: Int) {
        sequencer.setPan(position, track: track)
    }

    /// Starts from step zero if stopped. Call off the main thread as audio activation is synchronous.
    /// Throws if the audio session or engine cannot start.
    public func start() throws {
        try audio.start()
    }

    /// Stops new triggers and lets sounds already playing finish.
    public func stop() {
        audio.stop()
    }
}
