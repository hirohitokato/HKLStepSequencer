// Adapted from WISTSample, Copyright 2011 KORG INC. See COPYING.
import AVFAudio

// The lock protects edits. Only the source node touches the active pattern and clock.
final class Sequencer: @unchecked Sendable {
    static let sampleRate = 44_100.0

    // Each frame advances by the BPM in tenths. Fractional step lengths never accumulate rounding error.
    private static let ticksPerBeat = Int(sampleRate) * 600
    let beatsPerBar: Int

    struct Track: Sendable {
        var notes = [false]
        var loopTicks: Int
        var voice: DrumOscillator?
        var gain = 32767 >> 2
        var pan = 16384
    }

    struct Pattern: Sendable {
        var tracks: [Track]
        var rate = 1200
        var sounds: [String]?
        var callbackID: Int?
        var playing = false
        var generation = 0
    }

    private let lock = NSLock()
    private let notifications = DispatchQueue(label: "HKLStepSequencer.triggers")
    private var handler: (@Sendable (HKLStepSequencer.Step) -> Void)?
    private var registration = 0
    private var pattern: Pattern
    private var active: Pattern
    private var retired: Pattern?
    private var changed = false
    private var clock = 0
    private var previousRate = 1

    init(tracks: Int, beatsPerBar: Int = 4) {
        precondition(tracks > 0 && beatsPerBar > 0 && beatsPerBar <= Int.max / Self.ticksPerBeat)
        self.beatsPerBar = beatsPerBar
        let track = Track(loopTicks: beatsPerBar * Self.ticksPerBeat)
        pattern = Pattern(tracks: Array(repeating: track, count: tracks))
        active = pattern
    }

    var settings: Pattern { lock.withLock { pattern } }

    var callback: (@Sendable (HKLStepSequencer.Step) -> Void)? {
        get { lock.withLock { handler } }
        set {
            edit { pattern in
                handler = newValue
                registration &+= 1
                pattern.callbackID = newValue == nil ? nil : registration
            }
        }
    }

    func edit<T>(_ change: (inout Pattern) -> T) -> T {
        lock.withLock {
            retired = nil
            changed = true
            return change(&pattern)
        }
    }

    func setTempo(_ tempo: Double) {
        guard tempo >= 0.1, tempo <= Self.sampleRate * 60 else { return }
        let rate = Int(tempo * 10)
        edit { pattern in
            guard pattern.tracks.allSatisfy({ $0.loopTicks / $0.notes.count >= rate }) else { return }
            pattern.rate = rate
        }
    }

    @discardableResult
    func setSequence(_ notes: [Bool], beats: Int, track: Int) -> Bool {
        guard !notes.isEmpty, beats > 0, beats <= Int.max / Self.ticksPerBeat / notes.count else { return false }
        let duration = beats * Self.ticksPerBeat
        return edit { pattern in
            guard pattern.tracks.indices.contains(track), duration / notes.count >= pattern.rate else { return false }
            pattern.tracks[track].notes = notes
            pattern.tracks[track].loopTicks = duration
            return true
        }
    }

    func clearSequence(track: Int) {
        edit { pattern in
            guard pattern.tracks.indices.contains(track) else { return }
            let count = pattern.tracks[track].notes.count
            pattern.tracks[track].notes = Array(repeating: false, count: count)
        }
    }

    func setTrackCount(_ count: Int) {
        guard count > 0 else { return }
        edit { pattern in
            guard count != pattern.tracks.count else { return }
            pattern.playing = false
            let empty = Track(loopTicks: beatsPerBar * Self.ticksPerBeat)
            pattern.tracks = (0..<count).map { i in
                var track = pattern.tracks.indices.contains(i) ? pattern.tracks[i] : empty
                track.notes = empty.notes
                track.loopTicks = empty.loopTicks
                return track
            }
            pattern.sounds = pattern.sounds.map { Array($0.prefix(count)) }
        }
    }

    func setSounds(_ sounds: [String]?, bundle: Bundle = .main) {
        let voices = sounds?.map { name in
            bundle.url(forResource: name, withExtension: nil).flatMap(DrumOscillator.init(url:))
        } ?? []
        edit { pattern in
            guard sounds == nil || voices.count == pattern.tracks.count else { return }
            pattern.sounds = sounds
            for i in pattern.tracks.indices {
                pattern.tracks[i].voice = sounds == nil ? nil : voices[i]
            }
        }
    }

    func setGain(_ gain: Double, track: Int) {
        guard (0...2).contains(gain) else { return }
        edit { pattern in
            guard pattern.tracks.indices.contains(track) else { return }
            pattern.tracks[track].gain = Int(gain * 32767)
        }
    }

    func setPan(_ pan: Double, track: Int) {
        guard (-1...1).contains(pan) else { return }
        let offset = min(Int((pan + 1) * 64), 127) - 64
        edit { pattern in
            guard pattern.tracks.indices.contains(track) else { return }
            pattern.tracks[track].pan = min(32767, max(0, (0x400000 + 66577 * offset) >> 8))
        }
    }

    func start() {
        edit { pattern in
            if !pattern.playing { pattern.generation &+= 1 }
            pattern.playing = true
        }
    }

    func stop() {
        edit { $0.playing = false }
    }

    private func applyEdits() {
        guard lock.try() else { return }
        defer { lock.unlock() }
        guard changed else { return }
        if pattern.generation != active.generation {
            clock = 0
            previousRate = 1
        }
        // Release replaced sample buffers on the next editing thread.
        retired = active
        active = pattern
        changed = false
    }

    private func notify(track: Int, step: Int, hit: Bool, hostTime: UInt64, offset: Int) {
        guard let id = active.callbackID else { return }
        let beat = clock / Self.ticksPerBeat
        let time = hostTime &+ AVAudioTime.hostTime(forSeconds: Double(offset) / Self.sampleRate)
        let event = HKLStepSequencer.Step(track: track, index: step, isHit: hit,
                                          bar: beat / beatsPerBar, beat: beat % beatsPerBar, hostTime: time)
        notifications.async { [weak self] in
            guard let self else { return }
            let callback = lock.withLock { registration == id ? handler : nil }
            callback?(event)
        }
    }

    func render(into output: UnsafeMutablePointer<Int16>, frames: Int, hostTime: UInt64) {
        applyEdits()
        output.update(repeating: 0, count: frames * 2)
        var offset = 0
        while offset < frames {
            var count = frames - offset
            if active.playing {
                for i in active.tracks.indices {
                    let track = active.tracks[i]
                    let divisions = track.notes.count
                    // Scale first so even a seventh of a beat has an exact boundary.
                    let position = (clock % track.loopTicks) * divisions
                    let elapsed = position % track.loopTicks
                    if elapsed / divisions < previousRate {
                        let step = position / track.loopTicks
                        let hit = track.notes[step]
                        if hit { track.voice?.trigger() }
                        notify(track: i, step: step, hit: hit, hostTime: hostTime, offset: offset)
                    }
                    let untilNext = 1 + (track.loopTicks - elapsed - 1) / (active.rate * divisions)
                    count = min(count, untilNext)
                }
                clock += count * active.rate
                previousRate = active.rate
            }
            for track in active.tracks {
                track.voice?.mix(into: output + offset * 2, frames: count, gain: track.gain, pan: track.pan)
            }
            offset += count
        }
    }
}
