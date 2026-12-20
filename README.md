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

Press **Play** to hear the four tracks. Tap pads in **Pattern** to toggle hits. Use each row’s **steps** and **beats** menus to edit its loop. Switch to **Mixer** to adjust pan and gain.

## Credits and license

Created by Hirohito Kato. See the [BSD 3-Clause license](LICENSE) and the [KORG WIST SDK license](HKLStepSequencer/AudioEngine/COPYING) for the original audio algorithms.
