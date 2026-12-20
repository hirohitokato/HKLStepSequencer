# HKLStepSequencer

A Swift 6 step sequencer for iOS 15 and later. Each track plays one sample at a time. The engine mixes stereo audio at 44.1 kHz using an `AVAudioSourceNode` and sends it through `AVAudioEngine`.

## Installation

In Xcode, add `https://github.com/hirohitokato/HKLStepSequencer.git` as a Swift package.
Choose the `master` branch and link the `HKLStepSequencer` product to your app. The existing 1.x tags predate Swift Package Manager support.

## Play a beat

Add [kick.wav](Sample/wav/kick.wav) and [snare.wav](Sample/wav/snare.wav) to your app target's **Copy Bundle Resources** phase. Keep the sequencer alive for the duration of playback.

```swift
import HKLStepSequencer

let engine = HKLStepSequencer(numberOfTracks: 2, numberOfSteps: 8, stepsPerBeat: 2)
engine.tempo = 120
engine.sounds = ["kick.wav", "snare.wav"]
engine.setStepSequence([true, false, false, false, true, false, false, false], forTrack: 0)
engine.setStepSequence([false, false, true, false, false, false, true, false], forTrack: 1)
engine.setAmpGain(1, forTrack: 0)
engine.setPanPosition(0.25, forTrack: 1)
engine.onTrigger = { tracks, step, hostTime in
    print("Step \(step), tracks \(tracks), host time \(hostTime)")
}

do {
    try await Task.detached(priority: .userInitiated) {
        try engine.start()
    }.value
} catch {
    print(error.localizedDescription)
}
```

The pattern loops every four beats. Call `engine.clearSequence(forTrack: 1)` to remove the snare hits. Call `engine.stop()` to stop new hits while playing samples finish. The next `start()` plays from step zero.

## Playback behavior

- Track and step indices start at zero. Counts and `stepsPerBeat` must be positive. The default is one step per beat. Changing the track count stops playback and clears all sequences.
- `numberOfSteps` sets the loop length. Shortening the loop keeps later hits for when you extend it again. New steps start as rests. `setStepSequence` updates only the current loop, while `clearSequence` clears the whole track.
- Provide one mono 16-bit PCM file name per track in the main bundle. A missing or unsupported file leaves that track silent. Check `engine.soundsLoaded` to verify that all tracks decoded successfully. A new hit on the same track restarts its sound. Set `sounds` to `nil` to unload the samples.
- Gain ranges from 0 to 2 with unity at 1. The initial gain is approximately 0.25. Pan ranges from −1 (left) to 1 (right) and starts at the center.
- The first `start()` activates a playback audio session with mixing enabled. Call it off the main thread because activation is synchronous. It throws if audio setup fails. You can retry after the error.
- The `@Sendable` callback runs on a serial background queue for every step, including rests. Its timestamp uses the `mach_absolute_time()` clock. Use the supplied time for synchronization, since callback delivery can be early or late. The [sample model](Sample/SequencerModel.swift) schedules UI updates on the main queue.

## Migrating from 1.x

The Swift module and class are still named `HKLStepSequencer`. The Objective-C bridge and previous Swift spellings have been removed.

| Previous API | Swift 6 API |
| --- | --- |
| `init(numOfTracks:numOfSteps:stepsPerBeat:)` | `init(numberOfTracks:numberOfSteps:stepsPerBeat:)` |
| `TriggerdCallback`, `onTriggerdCallback` | `TriggerCallback`, `onTrigger` |
| `setStepSequence(_:ofTrack:)` | `setStepSequence(_:forTrack:)` |
| `clearSequence(ofTrackNo:)` | `clearSequence(forTrack:)` |
| `setAmpGain(_:ofTrack:)` | `setAmpGain(_:forTrack:)` |
| `setPanPosition(_:ofTrack:)` | `setPanPosition(_:forTrack:)` |
| `engine.start()` | `try engine.start()` |

## Run the SwiftUI sample

Open `HKLStepSequencer.xcodeproj`, select the **Sample** scheme and run it on an iPhone or iPad.

1. **Start** loads Kick, Snare, Zap and Noiz automatically. You can also tap **Set Sounds** to preload them. A checkmark confirms that all four files loaded.
2. Tap cells in **Pattern** to turn individual hits on or off. For a quick beat, try Kick on steps 1, 5 and 9 and Snare on 3, 7 and 11.
3. Tap **Start**. The dots mark the current step. Adjust **BPM** or edit the pattern during playback. Match the row numbers to **Mixer** to change each track's pan and gain.
4. Change **Steps** during playback to shorten or extend the loop. For example, going from 12 to 8 hides steps 9–12, and returning to 12 brings their hits back. **Reset Sequence** clears all hits, including hidden ones. Tap **Stop** to let the last hits ring out.

The [SwiftUI view](Sample/SequencerView.swift) owns a [sequencer model](Sample/SequencerModel.swift) with `@StateObject`, so the audio engine survives view updates.

<img src="images/screenshot_0.png" width="320" alt="SwiftUI sample playing a four-track pattern with pan and gain sliders">

## Credits and license

Created by Hirohito Kato. See the [BSD 3-Clause license](LICENSE) and the [KORG WIST SDK license](HKLStepSequencer/AudioEngine/COPYING) for the original audio algorithms.
