import AVFAudio
import Foundation

// Serialize session changes away from the engine's notification and render threads.
final class AudioIO: NSObject, @unchecked Sendable {
    private let queue = DispatchQueue(label: "HKLStepSequencer.audio")
    private let sequencer: Sequencer
    private let engine = AVAudioEngine()
    private var connected = false
    private var interrupted = false

    init(sequencer: Sequencer) {
        self.sequencer = sequencer
        super.init()
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(interruption),
                           name: AVAudioSession.interruptionNotification, object: AVAudioSession.sharedInstance())
        center.addObserver(self, selector: #selector(configurationChanged),
                           name: .AVAudioEngineConfigurationChange, object: engine)
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
        engine.stop()
    }

    static func connect(_ sequencer: Sequencer, to engine: AVAudioEngine) {
        // Keep the original interleaved integer mix. The engine converts it for the output route.
        let pcm = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: Sequencer.sampleRate,
                                channels: 2, interleaved: true)!
        let source = AVAudioSourceNode(format: pcm) { _, timestamp, frames, list in
            let buffer = list.pointee.mBuffers
            guard let data = buffer.mData, Int(buffer.mDataByteSize) >= Int(frames) * 4 else {
                return kAudio_ParamError
            }
            let stamp = timestamp.pointee
            let time = stamp.mFlags.contains(.hostTimeValid) ? stamp.mHostTime : mach_absolute_time()
            sequencer.render(into: data.assumingMemoryBound(to: Int16.self),
                             frames: Int(frames), hostTime: time)
            return noErr
        }
        engine.attach(source)
        let format = AVAudioFormat(standardFormatWithSampleRate: Sequencer.sampleRate, channels: 2)
        engine.connect(source, to: engine.mainMixerNode, format: format)
    }

    private func startEngine() throws {
        guard !engine.isRunning else { return }
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, options: .mixWithOthers)
        try session.setPreferredIOBufferDuration(1024 / Sequencer.sampleRate)
        try session.setActive(true)
        if !connected {
            Self.connect(sequencer, to: engine)
            connected = true
        }
        try engine.start()
    }

    func start() async throws {
        try await withCheckedThrowingContinuation { continuation in
            queue.async { [self] in
                continuation.resume(with: Result {
                    try startEngine()
                    interrupted = false
                    sequencer.start()
                })
            }
        }
    }

    func stop() {
        queue.sync { sequencer.stop() }
    }

    @objc private func interruption(_ notification: Notification) {
        guard let raw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
        let options = notification.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
        queue.async { [weak self] in
            guard let self, connected else { return }
            if type == .began {
                interrupted = true
                engine.pause()
            } else if type == .ended && interrupted {
                interrupted = false
                if AVAudioSession.InterruptionOptions(rawValue: options).contains(.shouldResume) {
                    resumeIfPlaying()
                } else {
                    sequencer.stop()
                }
            }
        }
    }

    @objc private func configurationChanged(_ notification: Notification) {
        queue.async { [weak self] in self?.resumeIfPlaying() }
    }

    private func resumeIfPlaying() {
        guard !interrupted, sequencer.settings.playing else { return }
        do {
            try startEngine()
        } catch {
            sequencer.stop()
        }
    }
}
