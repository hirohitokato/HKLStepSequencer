# HKLStepSequencer API

[Installation and sample app](README.md) · [Swift declarations](HKLStepSequencer/HKLStepSequencer.swift)

## Build a loop

Keep the sequencer alive while it plays. Tracks share a tempo and start together. Each track repeats its own sequence.

```swift
import HKLStepSequencer

let engine = HKLStepSequencer(numberOfTracks: 2, beatsPerBar: 4)
engine.tempo = 120
engine.sounds = ["kick.wav", "snare.wav"]

engine.setSequence([true, true, true], overBeats: 4, forTrack: 0)
engine.setSequence([true, true, true, true], forTrack: 1)

if engine.soundsLoaded {
    try await engine.start()
} else {
    print("Check the sample files in the app bundle.")
}
```

**`setSequence(_:overBeats:forTrack:)`** replaces one track's loop. The array divides the duration into equal steps. A `true` restarts that track's sample from the beginning. A `false` leaves room for the previous hit to ring out. Omitting `overBeats` uses one bar.

| Pattern | Beats | Result at 120 BPM |
| --- | ---: | --- |
| `[true, true]` | 1 | Two hits, 250 ms apart |
| `[true, true, true]` | 1 | A triplet, about 167 ms apart |
| `[true, false, true]` | 1 | The first and last hits of a triplet |
| `[true, true, true, true]` | 1 | Four hits, 125 ms apart |

**Polyrhythm.** The example above plays three kicks against four snares. Both loops start together again after four beats.

**Polymeter.** To hear different loop lengths, replace those two sequences with these. Each track accents its first beat. They line up every 12 beats, even across bar lines.

```swift
engine.setSequence([true, false, false], overBeats: 3, forTrack: 0)
engine.setSequence([true, false, false, false], overBeats: 4, forTrack: 1)
```

## Playback and live edits

- **`start() async throws`** activates a playback audio session with mixing enabled. Handle setup errors with `do`/`catch` or propagate them. Calling it while playing keeps the current position.
- **`stop()`** stops new hits and lets active sounds finish. The next start returns all tracks to beat zero.
- **Editing** keeps the shared beat position. A new sequence follows its own grid from that position. Changing `tempo` changes the speed of every track together.
- **`clearSequence(forTrack:)`** replaces the hits with rests and keeps the step count and loop duration.

## Follow playback

`onStep` is a `@Sendable (HKLStepSequencer.Step) -> Void` callback. It runs on a serial background queue for **every step**, including rests. Simultaneous steps arrive in track order.

```swift
engine.onStep = { step in
    if step.isHit {
        print("Track \(step.track), step \(step.index), time \(step.hostTime)")
    }
}
```

| Step field | Type | Meaning |
| --- | --- | --- |
| `track`, `index` | `Int` | Track number and step within its loop |
| `bar`, `beat` | `Int` | Global bar number and whole beat within that bar |
| `isHit` | `Bool` | The pattern requests a hit, even if the track is silent |
| `hostTime` | `UInt64` | Scheduled render time in `mach_absolute_time()` units |

All indices start at zero. Delivery can be early or late. For a playhead, use `hostTime` to schedule the update on the main actor. The [sample model](Sample/SequencerModel.swift) also discards stale updates after edits. Set `onStep` to `nil` to unsubscribe.

## Settings and input limits

| API | Range or behavior |
| --- | --- |
| `numberOfTracks` | Positive integer. Changing it stops playback and resets all patterns. |
| `beatsPerBar` | Positive integer, fixed at initialization. Defaults to 4. |
| `tempo` | Defaults to 120 BPM. Rounded down to tenths, minimum 0.1. |
| `sounds` | One mono 16-bit PCM filename per track in the main app bundle. Set to `nil` to unload. |
| `soundsLoaded` | True when all files decoded. A missing or unsupported file silences its track. |
| `setGain(_:forTrack:)` | 0–2. Default ≈ 0.25. Unity gain is 1. |
| `setPan(_:forTrack:)` | −1 (left) to 1 (right). Default 0 (center). |

`setSequence` returns `false` and keeps the previous loop for an empty pattern, invalid track, nonpositive beat count or unrepresentable timing. Each beat and step must span at least one frame at 44.1 kHz. Invalid tempo, gain, pan and track assignments are ignored.
