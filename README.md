# HKLStepSequencer

Play tuplets, polyrhythms and loops of different lengths at one tempo. Each track divides its own loop into equal steps. Edit hits, timing, pan and gain during playback.

**Swift 6 · iOS 15+ · Swift Package Manager** · [API reference](API.md)

<p>
  <img src="images/screenshot_0.png" width="310" alt="Pattern editor showing four independent loops and their playheads">
  <img src="images/screenshot_1.png" width="310" alt="Mixer with pan and gain controls for Kick, Snare, Zap and Noiz">
</p>

## Try the sample

Open [HKLStepSequencer.xcodeproj](HKLStepSequencer.xcodeproj), run the **Sample** scheme and tap **Play**. In **Pattern**, tap pads to toggle hits. Each row’s **steps** menu sets the number of divisions and **beats** sets the loop duration. Switch to **Mixer** to balance the tracks.

## Play three against four

Add `https://github.com/hirohitokato/HKLStepSequencer.git` in Xcode using the `master` branch. Link the `HKLStepSequencer` product and add [kick.wav](Sample/wav/kick.wav) and [snare.wav](Sample/wav/snare.wav) to your app target.

Keep the sequencer alive and call `start()` from an asynchronous context.

```swift
import HKLStepSequencer

let engine = HKLStepSequencer(numberOfTracks: 2)
engine.tempo = 120
engine.sounds = ["kick.wav", "snare.wav"]
engine.setSequence([true, true, true], overBeats: 4, forTrack: 0)
engine.setSequence([true, true, true, true], overBeats: 4, forTrack: 1)
try await engine.start()
```

The kick plays three times while the snare plays four. Change both calls to `overBeats: 1` to hear triplets against sixteenth notes at the same BPM. Call `engine.stop()` to let the last hits ring out.

## License

Hirohito Kato · [BSD 3-Clause](LICENSE) · [KORG WIST SDK](HKLStepSequencer/AudioEngine/COPYING)
