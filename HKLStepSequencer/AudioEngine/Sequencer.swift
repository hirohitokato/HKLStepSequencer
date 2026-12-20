// Adapted from WISTSample, Copyright 2011 KORG INC. See COPYING.
import AVFAudio

// The lock protects edits. Only the source node touches the active pattern and clock.
final class Sequencer: @unchecked Sendable {
    static let sampleRate = 44_100.0

    struct Track: Sendable {
        var notes: [Bool]
        var voice: DrumOscillator?
        var gain = 32767 >> 2
        var pan = 16384
    }

    struct Pattern: Sendable {
        var tracks: [Track]
        var steps: Int
        var tempo = 120.0
        var sounds: [String]?
        var callbackID: Int?
        var playing = false
        var generation = 0
    }

    private let stepsPerBeat: Int
    private let lock = NSLock()
    private let notifications = DispatchQueue(label: "HKLStepSequencer.triggers")
    private var handler: HKLStepSequencer.TriggerCallback?
    private var registration = 0
    private var pattern: Pattern
    private var active: Pattern
    private var retired: Pattern?
    private var changed = false
    private var step = 0
    private var remaining = 0.0

    init(tracks: Int, steps: Int, stepsPerBeat: Int) {
        precondition(tracks > 0 && steps > 0 && stepsPerBeat > 0)
        self.stepsPerBeat = stepsPerBeat
        let track = Track(notes: Array(repeating: false, count: steps))
        pattern = Pattern(tracks: Array(repeating: track, count: tracks), steps: steps)
        active = pattern
    }

    var settings: Pattern { lock.withLock { pattern } }

    var callback: HKLStepSequencer.TriggerCallback? {
        get { lock.withLock { handler } }
        set {
            edit { pattern in
                handler = newValue
                registration &+= 1
                pattern.callbackID = newValue == nil ? nil : registration
            }
        }
    }

    func edit(_ change: (inout Pattern) -> Void) {
        lock.withLock {
            retired = nil
            change(&pattern)
            changed = true
        }
    }

    func setTempo(_ tempo: Double) {
        guard tempo.isFinite, tempo >= 0.1, tempo <= Self.sampleRate * 60 / Double(stepsPerBeat) else { return }
        edit { $0.tempo = (tempo * 10).rounded(.down) / 10 }
    }

    func setStepCount(_ count: Int) {
        guard count > 0 else { return }
        edit { pattern in
            guard count != pattern.steps else { return }
            pattern.steps = count
            for i in pattern.tracks.indices {
                let extra = count - pattern.tracks[i].notes.count
                if extra > 0 {
                    pattern.tracks[i].notes.append(contentsOf: repeatElement(false, count: extra))
                }
            }
        }
    }

    func setTrackCount(_ count: Int) {
        guard count > 0 else { return }
        edit { pattern in
            guard count != pattern.tracks.count else { return }
            pattern.playing = false
            let empty = Array(repeating: false, count: pattern.steps)
            pattern.tracks = (0..<count).map { i in
                var track = pattern.tracks.indices.contains(i) ? pattern.tracks[i] : Track(notes: empty)
                track.notes = empty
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

    func setNotes(_ notes: [Bool]?, track: Int) {
        edit { pattern in
            guard pattern.tracks.indices.contains(track), notes == nil || notes?.count == pattern.steps else { return }
            if let notes, notes.count < pattern.tracks[track].notes.count {
                pattern.tracks[track].notes.replaceSubrange(0..<notes.count, with: notes)
            } else {
                pattern.tracks[track].notes = notes ?? Array(repeating: false, count: pattern.steps)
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
            step = 0
            remaining = 0
        } else {
            step %= pattern.steps
            remaining *= active.tempo / pattern.tempo
        }
        // Release replaced sample buffers on the next editing thread.
        retired = active
        active = pattern
        changed = false
    }

    func render(into output: UnsafeMutablePointer<Int16>, frames: Int, hostTime: UInt64) {
        applyEdits()
        output.update(repeating: 0, count: frames * 2)
        let interval = max(1, Self.sampleRate * 60 / active.tempo / Double(stepsPerBeat))
        var offset = 0
        while offset < frames {
            if active.playing && remaining <= 0 {
                for track in active.tracks where track.notes[step] { track.voice?.trigger() }
                if let id = active.callbackID {
                    let time = hostTime &+ AVAudioTime.hostTime(forSeconds: Double(offset) / Self.sampleRate)
                    notifications.async { [weak self, step, tracks = active.tracks] in
                        guard let self else { return }
                        let callback = lock.withLock { registration == id ? handler : nil }
                        callback?(tracks.indices.filter { tracks[$0].notes[step] }, step, time)
                    }
                }
                step = (step + 1) % active.steps
                remaining += interval
            }
            let count = active.playing ? min(frames - offset, Int(remaining.rounded(.up))) : frames - offset
            for track in active.tracks {
                track.voice?.mix(into: output + offset * 2, frames: count, gain: track.gain, pan: track.pan)
            }
            offset += count
            if active.playing { remaining -= Double(count) }
        }
    }
}
