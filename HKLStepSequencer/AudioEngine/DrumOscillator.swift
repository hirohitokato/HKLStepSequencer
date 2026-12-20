// Adapted from WISTSample, Copyright 2011 KORG INC. See COPYING.
import AVFAudio

// Only the audio render thread advances the playhead.
final class DrumOscillator: @unchecked Sendable {
    let samples: [Int16]
    private let increment: Int
    private var position: Int

    init(samples: [Int16], sampleRate: Double = 44_100) {
        self.samples = samples
        increment = max(1, Int(sampleRate * 4096 / Sequencer.sampleRate))
        position = samples.count << 12
    }

    convenience init?(url: URL) {
        guard let file = try? AVAudioFile(forReading: url, commonFormat: .pcmFormatInt16, interleaved: false),
              file.fileFormat.commonFormat == .pcmFormatInt16, file.fileFormat.channelCount == 1,
              file.length > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 8192),
              let data = buffer.int16ChannelData else { return nil }
        var samples = [Int16]()
        while samples.count < file.length {
            guard (try? file.read(into: buffer)) != nil, buffer.frameLength > 0 else { return nil }
            samples.append(contentsOf: UnsafeBufferPointer(start: data[0], count: Int(buffer.frameLength)))
        }
        self.init(samples: samples, sampleRate: buffer.format.sampleRate)
    }

    func trigger() {
        position = 0
    }

    func mix(into output: UnsafeMutablePointer<Int16>, frames: Int, gain: Int, pan: Int) {
        for frame in 0..<frames {
            let index = position >> 12
            guard index < samples.count else { break }
            let sample = Int(samples[index])
            let next = index + 1 < samples.count ? Int(samples[index + 1]) : 0
            let value = sample + (((next - sample) * (position & 0xfff)) >> 12)
            let amplitude = clip((clip(value) * gain) >> 15)
            let left = frame * 2
            output[left] = Int16(clip(Int(output[left]) + ((amplitude * (32767 - pan)) >> 15)))
            output[left + 1] = Int16(clip(Int(output[left + 1]) + ((amplitude * pan) >> 15)))
            position += increment
        }
    }

    private func clip(_ sample: Int) -> Int {
        min(32767, max(-32767, sample))
    }
}
