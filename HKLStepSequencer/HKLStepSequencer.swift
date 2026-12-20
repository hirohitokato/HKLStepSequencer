// Copyright 2018 Hirohito Kato. All rights reserved.

/// Plays repeating sample patterns that share a tempo but can have different rhythms and lengths.
///
/// Give each instrument a track. Each track plays one sample at a time, so a new hit
/// restarts that sound. Hits on different tracks can ring out together.
///
/// ## Rhythm examples
///
/// Add `kick.wav` and `snare.wav` to the app target as mono 16-bit PCM files.
/// Keep `drums` alive during playback. Swap the two `setSequence` calls for
/// any pair below to change the rhythm. Call ``stop()`` to finish.
///
/// ### Backbeat
///
/// The kick plays on beats 1 and 3, the snare on 2 and 4.
///
/// ```swift
/// import HKLStepSequencer
///
/// let drums = HKLStepSequencer(numberOfTracks: 2, beatsPerBar: 4)
/// drums.tempo = 120
/// drums.sounds = ["kick.wav", "snare.wav"]
/// drums.setSequence([true, false, true, false], forTrack: 0)
/// drums.setSequence([false, true, false, true], forTrack: 1)
///
/// if drums.soundsLoaded {
///     try await drums.start()
/// } else {
///     print("Check the audio files in the app bundle.")
/// }
/// ```
///
/// ### Triplets with a rest
///
/// The kick marks each beat. The snare skips the middle note of each triplet.
///
/// ```swift
/// drums.setSequence([true], overBeats: 1, forTrack: 0)
/// drums.setSequence([true, false, true], overBeats: 1, forTrack: 1)
/// ```
///
/// ### Polyrhythm · Three against four
///
/// The kick divides the two-second bar into thirds while the snare marks all four beats.
///
/// ```swift
/// drums.setSequence([true, true, true], overBeats: 4, forTrack: 0)
/// drums.setSequence([true, true, true, true], overBeats: 4, forTrack: 1)
/// ```
///
/// ### Polymeter · Three and four beats
///
/// The two loops start together every 12 beats.
///
/// ```swift
/// drums.setSequence([true, false, false], overBeats: 3, forTrack: 0)
/// drums.setSequence([true, false, false, false], overBeats: 4, forTrack: 1)
/// ```
public final class HKLStepSequencer: Sendable {
    /// The start of one step on one track, including rests.
    ///
    /// Use ``track`` and ``index`` to highlight a pad. Use ``bar`` and ``beat``
    /// to locate that step in the music, even when the track loops across bars.
    public struct Step: Sendable {
        /// The zero-based track number, also the position of its sample in the sound list.
        public let track: Int

        /// The zero-based position in this track's pattern. It returns to zero each time the track loops.
        public let index: Int

        /// Whether the pattern requests a new hit. A muted track or a missing sample can still report `true`.
        public let isHit: Bool

        /// The number of complete bars since playback started. The first bar is zero.
        public let bar: Int

        /// The zero-based beat within the bar. All three steps of a triplet on the first beat report zero.
        public let beat: Int

        /// The scheduled render time on the `mach_absolute_time()` clock, in host ticks.
        ///
        /// Callback delivery can be early or late. To time a visual update, compare this value
        /// with the current host time and convert a positive difference to seconds using
        /// `AVAudioTime.seconds(forHostTime:)`. If the time has passed, update immediately.
        public let hostTime: UInt64
    }

    private let sequencer: Sequencer
    private let audio: AudioIO

    /// Creates a stopped sequencer at 120 BPM with one rest per track and no sounds loaded.
    ///
    /// Assign ``sounds`` and give at least one track a hit with
    /// ``setSequence(_:overBeats:forTrack:)`` before starting playback.
    ///
    /// - Parameters:
    ///   - numberOfTracks: The number of independent sample parts. For example, use two
    ///     tracks to play a kick and a snare together. Their track numbers are `0` and `1`.
    ///   - beatsPerBar: The number of beats in a bar and the default duration of a loop.
    ///     With the default of `4`, an eight-step pattern plays two steps per beat.
    /// - Precondition: Both counts must be positive and the bar duration must fit the beat clock.
    public init(numberOfTracks: Int, beatsPerBar: Int = 4) {
        sequencer = Sequencer(tracks: numberOfTracks, beatsPerBar: beatsPerBar)
        audio = AudioIO(sequencer: sequencer)
    }

    /// A handler that receives one event per track at the start of each of its steps.
    ///
    /// Rests advance the playhead too. Check ``Step/isHit`` to react only to hits.
    /// When several tracks step together, the handler receives separate events in
    /// ascending track order with the same ``Step/hostTime``.
    ///
    /// To follow just the kick in the two-track example, filter by track and hit.
    ///
    /// ```swift
    /// drums.onStep = { step in
    ///     guard step.track == 0, step.isHit else { return }
    ///     print("Kick on step \(step.index + 1) of bar \(step.bar + 1)")
    /// }
    /// ```
    ///
    /// The `@Sendable` handler runs on a serial background queue. Perform UI updates
    /// on the main actor. Set this property to `nil` to stop receiving events.
    public var onStep: (@Sendable (Step) -> Void)? {
        get { sequencer.callback }
        set { sequencer.callback = newValue }
    }

    /// The speed of all tracks in beats per minute, initially `120`.
    ///
    /// At 120 BPM, a beat lasts half a second. Raising the tempo brings hits closer
    /// together while preserving the current beat position and the pitch of each sample.
    /// To play triplets at the same tempo, put three steps in one beat.
    ///
    /// Values round down to tenths of a BPM. The sequencer ignores nonfinite values,
    /// values below `0.1`, and tempos that leave less than one audio frame per beat or step.
    public var tempo: Double {
        get { Double(sequencer.settings.rate) / 10 }
        set { sequencer.setTempo(newValue) }
    }

    /// The fixed number of beats in a bar, used when a sequence omits `overBeats`.
    ///
    /// Tracks with explicit loop lengths continue across bar lines. A three-beat loop
    /// and a four-beat loop return to their first steps together every twelve beats.
    public var beatsPerBar: Int { sequencer.beatsPerBar }

    /// The number of available sample tracks. Valid indices are `0..<numberOfTracks`.
    ///
    /// Changing this count stops playback and resets **every** pattern to one rest
    /// per bar. Surviving tracks keep their samples, gain and pan. Assign ``sounds``
    /// again to populate new tracks. Zero and negative counts are ignored.
    public var numberOfTracks: Int {
        get { sequencer.settings.tracks.count }
        set { sequencer.setTrackCount(newValue) }
    }

    /// The audio filenames in track order, or `nil` to unload all samples.
    ///
    /// Include the extension and supply exactly one mono 16-bit PCM file per track
    /// in the main app bundle. For example, `["kick.wav", "snare.wav"]` assigns the
    /// kick to track `0` and the snare to track `1`. Use the same filename twice
    /// on separate tracks to let two copies of a sound overlap.
    ///
    /// Assignment loads the files synchronously. A list of the wrong length leaves
    /// the current sounds unchanged. A missing or unsupported file silences its
    /// track while the other tracks can still play.
    public var sounds: [String]? {
        get { sequencer.settings.sounds }
        set { sequencer.setSounds(newValue) }
    }

    /// Whether every track has a decoded sample ready to play.
    ///
    /// Check this after assigning ``sounds``. Playback can start with silent tracks,
    /// and a loaded track still needs a hit and a nonzero gain to produce sound.
    public var soundsLoaded: Bool {
        sequencer.settings.tracks.allSatisfy { $0.voice != nil }
    }

    /// Replaces one track's repeating pattern with evenly spaced hits and rests.
    ///
    /// The array length sets the number of steps, including rests. `overBeats` sets
    /// the loop duration. At 120 BPM, two steps over one beat are 250 ms apart,
    /// three are about 167 ms apart, and four are 125 ms apart.
    ///
    /// ```swift
    /// drums.setSequence([true, false, true], overBeats: 1, forTrack: 0)
    /// ```
    ///
    /// This plays the first and last notes of a triplet. At 120 BPM the kick
    /// lands at 0 ms and about 333 ms, then the loop repeats at 500 ms.
    /// Use `overBeats: 2` to stretch the same rhythm across two beats.
    ///
    /// During playback, the new pattern follows the shared beat position. Its
    /// next step falls where it would have landed had it been playing from the start.
    ///
    /// - Parameters:
    ///   - steps: A nonempty array in playback order. Each `true` restarts the sample
    ///     from the beginning, cutting off any previous hit on this track. A `false`
    ///     lets the previous hit ring out without starting a new one.
    ///   - beats: The positive number of beats for the **entire loop**. Omit this
    ///     argument or pass `nil` to use one bar (``beatsPerBar``).
    ///   - track: The zero-based index of the track to change. Other tracks keep
    ///     their own patterns and loop lengths.
    /// - Returns: `true` if the pattern was accepted. An invalid track, an empty
    ///   pattern, a nonpositive duration or timing outside the clock's range
    ///   returns `false` and leaves the previous pattern intact. Each step must
    ///   last at least one frame at 44.1 kHz.
    @discardableResult
    public func setSequence(_ steps: [Bool], overBeats beats: Int? = nil, forTrack track: Int) -> Bool {
        sequencer.setSequence(steps, beats: beats ?? beatsPerBar, track: track)
    }

    /// Removes every hit from a track, keeping its sample, step count and loop duration.
    ///
    /// The last hit can finish, and ``onStep`` continues to report rests during playback.
    /// For a temporary mute that preserves the hits, set the track's gain to zero.
    ///
    /// - Parameter track: The zero-based track to clear. Invalid indices are ignored.
    public func clearSequence(forTrack track: Int) {
        sequencer.clearSequence(track: track)
    }

    /// Adjusts one track's amplitude before panning and mixing.
    ///
    /// Boosting a loud sample or combining several hits can cause clipping.
    /// Lower the gain if overlapping hits sound distorted.
    ///
    /// - Parameters:
    ///   - gain: A linear multiplier from `0` to `2`, initially about `0.25`.
    ///     Use `0` to mute without losing the rhythm, `1` for the original amplitude,
    ///     or `2` for twice the amplitude before clipping.
    ///   - track: The zero-based track to adjust.
    ///
    /// An invalid gain or track leaves the mix unchanged.
    public func setGain(_ gain: Double, forTrack track: Int) {
        sequencer.setGain(gain, track: track)
    }

    /// Places a mono sample in the stereo mix.
    ///
    /// - Parameters:
    ///   - position: A value from `-1` (left only) through `0` (center, the default)
    ///     to `1` (right only). At the center, each channel receives about half the
    ///     sample amplitude. Use `-0.5` to favor the left while keeping some sound on the right.
    ///   - track: The zero-based track to position.
    ///
    /// An invalid position or track leaves the mix unchanged.
    public func setPan(_ position: Double, forTrack track: Int) {
        sequencer.setPan(position, track: track)
    }

    /// Starts all tracks together at the beginning of the first bar.
    ///
    /// Call `try await drums.start()` after setting the sounds and patterns.
    /// The first call activates a playback audio session that mixes with other apps.
    /// Calling this method again during playback keeps the current position.
    ///
    /// - Throws: An audio session or engine startup error. You can retry after
    ///   resolving the problem. Check ``soundsLoaded`` separately for missing samples.
    public func start() async throws {
        try await audio.start()
    }

    /// Stops the beat clock and lets the last hits ring out.
    ///
    /// Sounds, patterns and mixer settings stay in place. The next call to
    /// ``start()`` begins at the first step of every track.
    public func stop() {
        audio.stop()
    }
}
