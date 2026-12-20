// Copyright 2018 Hirohito Kato. All rights reserved.

/// A step sequencer with one monophonic voice per track.
public final class HKLStepSequencer {
    public typealias TriggerdCallback = @Sendable (_ tracks: [Int], _ step: Int, _ hostTime: UInt64) -> Void

    private let sequencer: Sequencer
    private let audio: AudioIO

    public init(numOfTracks: Int, numOfSteps: Int, stepsPerBeat: Int = 1) {
        sequencer = Sequencer(tracks: numOfTracks, steps: numOfSteps, stepsPerBeat: stepsPerBeat)
        audio = AudioIO(sequencer: sequencer)
    }

    /// Fires on a serial background queue, including steps with no active tracks.
    public var onTriggerdCallback: TriggerdCallback? {
        get { sequencer.settings.callback }
        set { sequencer.edit { $0.callback = newValue } }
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

    /// Changing the number of steps clears the pattern.
    public var numberOfSteps: Int {
        get { sequencer.settings.steps }
        set { sequencer.setStepCount(newValue) }
    }

    /// One mono 16-bit PCM resource name per track in the main bundle.
    public var sounds: [String]? {
        get { sequencer.settings.sounds }
        set { sequencer.setSounds(newValue) }
    }

    /// Supply one value per step. A true value starts the sound from its beginning.
    public func setStepSequence(_ sequence: [Bool], ofTrack track: Int) {
        sequencer.setNotes(sequence, track: track)
    }

    public func clearSequence(ofTrackNo track: Int) {
        sequencer.setNotes(nil, track: track)
    }

    /// Gain from 0 (mute) to 2 (double).
    public func setAmpGain(_ gain: Double, ofTrack track: Int) {
        sequencer.setGain(gain, track: track)
    }

    /// Pan from -1 (left) to 1 (right).
    public func setPanPosition(_ position: Double, ofTrack track: Int) {
        sequencer.setPan(position, track: track)
    }

    /// Starts from step zero if stopped. Throws if the audio session or engine cannot start.
    public func start() throws {
        try audio.start()
    }

    /// Stops new triggers and lets sounds already playing finish.
    public func stop() {
        audio.stop()
    }
}
