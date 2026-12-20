// Copyright 2016 Hirohito Kato. All rights reserved.
import AVFAudio
import UIKit
import HKLStepSequencer

final class ViewController: UIViewController {
    @IBOutlet private weak var bpmLabel: UILabel!
    @IBOutlet private weak var bpmSlider: UISlider!
    @IBOutlet private weak var stepLabel: UILabel!
    @IBOutlet private weak var stepSlider: UISlider!
    @IBOutlet private var tracks: [UIStackView]!

    private let engine = HKLStepSequencer(numberOfTracks: 4, numberOfSteps: 12)
    private var sequences = [[Bool]]()

    override func viewDidLoad() {
        super.viewDidLoad()
        bpmSliderUpdated(bpmSlider)
        stepSliderUpdated(stepSlider)

        engine.onTrigger = { [weak self] _, step, hostTime in
            let now = mach_absolute_time()
            let delay = hostTime > now ? AVAudioTime.seconds(forHostTime: hostTime - now) : 0
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                self?.blink(step: step)
            }
        }
    }

    @IBAction private func setSounds(_ sender: Any) {
        engine.sounds = ["kick.wav", "snare.wav", "zap.wav", "noiz.wav"]
    }

    @IBAction private func resetSequence(_ sender: Any) {
        sequences = Array(repeating: Array(repeating: false, count: engine.numberOfSteps),
                          count: engine.numberOfTracks)
        for (track, row) in tracks.enumerated() {
            engine.clearSequence(forTrack: track)
            row.arrangedSubviews.forEach { $0.removeFromSuperview() }
            for step in sequences[track].indices {
                let button = UIButton(type: .custom)
                button.backgroundColor = .white
                button.layer.borderColor = UIColor.gray.cgColor
                button.layer.borderWidth = 1
                button.layer.cornerRadius = 4
                button.accessibilityLabel = "Track \(track + 1), step \(step + 1)"
                button.addAction(UIAction { [weak self, weak button] _ in
                    guard let self, let button else { return }
                    sequences[track][step].toggle()
                    button.isSelected = sequences[track][step]
                    button.backgroundColor = button.isSelected ? .systemRed : .white
                    engine.setStepSequence(sequences[track], forTrack: track)
                }, for: .touchDown)
                row.addArrangedSubview(button)
            }
        }
    }

    @IBAction private func start(_ sender: Any) {
        do {
            try engine.start()
        } catch {
            let alert = UIAlertController(title: "Playback failed", message: error.localizedDescription, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .default))
            present(alert, animated: true)
        }
    }

    @IBAction private func stop(_ sender: Any) {
        engine.stop()
    }

    @IBAction private func panSliderUpdated(_ sender: UISlider) {
        engine.setPanPosition(Double(sender.value) * 2 - 1, forTrack: sender.tag)
    }

    @IBAction private func ampSliderUpdated(_ sender: UISlider) {
        engine.setAmpGain(Double(sender.value) * 2, forTrack: sender.tag)
    }

    @IBAction private func bpmSliderUpdated(_ sender: UISlider) {
        engine.tempo = 30 + 270 * Double(sender.value)
        bpmLabel.text = String(Int(engine.tempo))
    }

    @IBAction private func stepSliderUpdated(_ sender: UISlider) {
        let count = Int(sender.value)
        guard sequences.isEmpty || count != engine.numberOfSteps else { return }
        engine.numberOfSteps = count
        stepLabel.text = String(count)
        resetSequence(sender)
    }

    private func blink(step: Int) {
        guard step < engine.numberOfSteps else { return }
        let animation = CABasicAnimation(keyPath: "borderWidth")
        animation.duration = 0.3
        animation.fromValue = 3
        animation.toValue = 1
        for row in tracks {
            row.arrangedSubviews[step].layer.add(animation, forKey: "borderWidth")
        }
    }
}
