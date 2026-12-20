# HKLStepSequencer

Play tuplets, polyrhythms and loops of different lengths at one tempo. Each track divides its own loop into equal steps. Edit hits, timing, pan and gain during playback.

**Swift 6 · iOS 15+ · Swift Package Manager** · [Rhythm examples](#rhythm-examples) · [API reference](#api-reference)

<p>
  <img src="images/screenshot_0.png" width="250" alt="Pattern editor showing four independent loops and their playheads">
  <img src="images/screenshot_1.png" width="250" alt="Mixer with pan and gain controls for Kick, Snare, Zap and Noiz">
  <img src="images/screenshot_2.png" width="250" alt="Live Swift code and Copy button below the Noiz track">
</p>

## Try the sample

Open [HKLStepSequencer.xcodeproj](HKLStepSequencer.xcodeproj), run the **Sample** scheme and tap **Play**. In **Pattern**, tap pads to toggle hits. Each row’s **steps** menu sets the number of divisions and **beats** sets the loop duration. Switch to **Mixer** to balance the tracks.

Scroll below **Noiz** to see the Swift code update as you edit. To reuse the rhythm, tap **Copy** and include the [four WAV files](Sample/wav) in your app.

## Setup

Add `https://github.com/hirohitokato/HKLStepSequencer.git` in Xcode using the `master` branch. Link the `HKLStepSequencer` product and add [kick.wav](Sample/wav/kick.wav) and [snare.wav](Sample/wav/snare.wav) to your app target.

## Rhythm examples

In **Sample**, tap **…** to try any of the [eight presets](Sample/SequencerModel.swift), including all four examples below. Unused tracks are silent and match Kick’s step and beat counts.

Keep `engine` alive during playback. Try the backbeat first, then swap the two `setSequence` calls for any pair below.

### Backbeat

The kick plays on beats 1 and 3, the snare on 2 and 4.

```swift
import HKLStepSequencer

let engine = HKLStepSequencer(numberOfTracks: 2, beatsPerBar: 4)
engine.tempo = 120
engine.sounds = ["kick.wav", "snare.wav"]
engine.setSequence([true, false, true, false], forTrack: 0)
engine.setSequence([false, true, false, true], forTrack: 1)
try await engine.start()
```

### Triplets with a rest

The kick marks each beat. The snare plays the first and last notes of each triplet.

```swift
engine.setSequence([true], overBeats: 1, forTrack: 0)
engine.setSequence([true, false, true], overBeats: 1, forTrack: 1)
```

### Polyrhythm · Three against four

Three kicks and four snares share the same four beats.

```swift
engine.setSequence([true, true, true], overBeats: 4, forTrack: 0)
engine.setSequence([true, true, true, true], overBeats: 4, forTrack: 1)
```

### Polymeter · Three and four beats

The kick repeats every three beats and the snare every four. They meet every 12 beats.

```swift
engine.setSequence([true, false, false], overBeats: 3, forTrack: 0)
engine.setSequence([true, false, false, false], overBeats: 4, forTrack: 1)
```

## API reference

[`setSequence(_:overBeats:forTrack:)`](HKLStepSequencer/HKLStepSequencer.swift) divides the loop into equal steps. Each `true` restarts the sample. A `false` lets it ring out. Omit `overBeats` to use one bar. Live edits preserve the shared beat position.

The method returns `false` without changing the loop if the array is empty, the track is invalid, or the duration is nonpositive or out of range. Each beat and step needs at least one frame at 44.1 kHz.

| API | Behavior |
| --- | --- |
| `numberOfTracks` | Positive count. Changing it stops playback and clears all patterns. |
| `beatsPerBar` | Positive, fixed at initialization. Defaults to 4. |
| `tempo` | Shared BPM, initially 120. Minimum 0.1, rounded down to tenths. |
| `sounds` | One mono 16-bit PCM filename per track in the app bundle. Set to `nil` to unload. |
| `soundsLoaded` | True when all files decoded. Missing or unsupported samples leave their tracks silent. |
| `start() async throws` | Enables playback with mixing. Throws on setup failure. Keeps the position if already playing. |
| `stop()` | Lets active sounds finish. The next start returns to beat zero. |
| `clearSequence(forTrack:)` | Replaces hits with rests, preserving the loop length and step count. |
| `setGain(_:forTrack:)` | 0 (mute) to 2 (double amplitude). Default ≈ 0.25. |
| `setPan(_:forTrack:)` | −1 (left) to 1 (right). Default 0 (center). |

### Step events

The `@Sendable` handler runs on a serial background queue for every step, including rests. Simultaneous events arrive in track order. Set `onStep` to `nil` to unsubscribe.

```swift
engine.onStep = { step in
    if step.isHit { print(step.track, step.index, step.hostTime) }
}
```

| `Step` fields | Meaning |
| --- | --- |
| `track`, `index` · `Int` | Track and step within its loop, both zero-based. |
| `bar`, `beat` · `Int` | Bar and whole beat within the bar, both zero-based. |
| `isHit` · `Bool` | A hit in the pattern, even if the track is silent. |
| `hostTime` · `UInt64` | Scheduled render time in `mach_absolute_time()` units. Delivery can be early or late. See the [sample playhead](Sample/SequencerModel.swift). |

## License

Hirohito Kato · [BSD 3-Clause](LICENSE) · [KORG WIST SDK](HKLStepSequencer/AudioEngine/COPYING)
