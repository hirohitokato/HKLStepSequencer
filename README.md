# HKLStepSequencer

A Swift 6 step sequencer for iOS 15 and later. Each track plays one sample at a time. The engine mixes stereo audio at 44.1 kHz using an `AVAudioSourceNode` and sends it through `AVAudioEngine`.

## Installation

In Xcode, add `https://github.com/hirohitokato/HKLStepSequencer.git` as a Swift package.
Choose the `master` branch and link the `HKLStepSequencer` product to your app. The existing 1.x tags predate Swift Package Manager support.

## Play a beat

Add [kick.wav](Sample/wav/kick.wav) and [snare.wav](Sample/wav/snare.wav) to your app target's **Copy Bundle Resources** phase. Keep the sequencer alive for the duration of playback.

```swift
import HKLStepSequencer

let engine = HKLStepSequencer(numberOfTracks: 2, beatsPerBar: 4)
engine.tempo = 120
engine.sounds = ["kick.wav", "snare.wav"]
engine.setSequence([true, true, true], overBeats: 4, forTrack: 0)
engine.setSequence([true, true, true, true], overBeats: 4, forTrack: 1)
try await engine.start()
```

Three kicks and four snares share four beats. Each track repeats independently. Use `engine.stop()` to stop new hits while playing samples finish.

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
