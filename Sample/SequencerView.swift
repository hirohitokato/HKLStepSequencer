// Copyright 2016 Hirohito Kato. All rights reserved.
import SwiftUI

struct SequencerView: View {
    @StateObject private var model = SequencerModel()
    @State private var errorMessage: String?
    private let colors: [Color] = [.indigo, .orange, .teal, .pink]

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                HStack {
                    Text("Step Sequencer").font(.title.bold())
                    Spacer()
                    Button {
                        do { try model.setSounds() } catch { errorMessage = error.localizedDescription }
                    } label: {
                        Label("Set Sounds", systemImage: model.soundsLoaded ? "checkmark.circle.fill" : "waveform")
                            .font(.subheadline.weight(.semibold))
                    }
                    .accessibilityValue(model.soundsLoaded ? "Loaded" : "Not loaded")
                }
                timing
                pattern
                mixer
            }
            .padding()
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
        }
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        .safeAreaInset(edge: .bottom) { transport }
        .tint(.indigo)
        .alert("Playback failed", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private var timing: some View {
        HStack(spacing: 20) {
            VStack(alignment: .leading) {
                HStack(alignment: .firstTextBaseline) {
                    Text("\(Int(model.tempo))").font(.title.bold()).monospacedDigit()
                    Text("BPM").font(.subheadline.bold()).foregroundStyle(.secondary)
                }
                Slider(value: $model.tempo, in: 30...300) { Text("Tempo") }
                    .accessibilityValue("\(Int(model.tempo)) BPM")
            }
            Divider()
            VStack(alignment: .leading) {
                HStack(alignment: .firstTextBaseline) {
                    Text("\(model.steps)").font(.title.bold()).monospacedDigit()
                    Text("Steps").font(.subheadline.bold()).foregroundStyle(.secondary)
                }
                Stepper("Steps", value: $model.steps, in: SequencerModel.stepRange)
                    .labelsHidden()
                    .accessibilityValue("\(model.steps)")
            }
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18))
    }

    private var pattern: some View {
        VStack(spacing: 6) {
            HStack {
                Text("Pattern").font(.title2.bold())
                Spacer()
                Button("Reset Sequence", action: model.reset).font(.subheadline.weight(.medium))
            }
            HStack(spacing: 0) {
                Color.clear.frame(width: 32)
                ForEach(0..<model.steps, id: \.self) { step in
                    Text("\(step + 1)")
                        .font(.caption2.bold()).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .foregroundStyle(model.currentStep == step ? Color.indigo : .secondary)
                        .frame(maxWidth: .infinity)
                }
            }
            .accessibilityHidden(true)
            ForEach(model.pattern.indices, id: \.self) { track in
                HStack(spacing: 0) {
                    trackNumber(track)
                    ForEach(0..<model.steps, id: \.self) { step in
                        pad(track: track, step: step)
                    }
                }
            }
        }
    }

    private func pad(track: Int, step: Int) -> some View {
        let selected = model.pattern[track][step]
        let playing = model.currentStep == step
        let color = colors[track]
        let shape = RoundedRectangle(cornerRadius: 6)
        return Button {
            model.toggle(track: track, step: step)
        } label: {
            shape.fill(selected ? color : color.opacity(0.12))
                .overlay(shape.strokeBorder(color.opacity(playing ? 1 : 0.2), lineWidth: playing ? 3 : 1))
                .overlay(Circle().fill(Color.primary).frame(width: 6, height: 6).opacity(playing ? 1 : 0))
                .padding(.horizontal, 2)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Track \(track + 1), step \(step + 1)")
        .accessibilityValue(selected ? "On" : "Off")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func trackNumber(_ track: Int) -> some View {
        Text("\(track + 1)")
            .font(.caption.bold())
            .foregroundStyle(.white)
            .frame(width: 24, height: 24)
            .background(colors[track], in: Circle())
            .frame(width: 32, alignment: .leading)
            .accessibilityHidden(true)
    }

    private var mixer: some View {
        VStack(spacing: 8) {
            HStack {
                Text("Mixer").font(.title2.bold()).frame(width: 96, alignment: .leading)
                Text("Pan").frame(maxWidth: .infinity)
                Text("Gain").frame(maxWidth: .infinity)
            }
            .font(.subheadline.weight(.medium))
            ForEach(model.pattern.indices, id: \.self) { track in
                HStack(spacing: 0) {
                    trackNumber(track)
                    let name = SequencerModel.sounds[track].capitalized
                    Text(name).font(.subheadline.weight(.medium)).frame(width: 64, alignment: .leading)
                    MixerControls(model: model, track: track, name: name)
                        .tint(colors[track])
                }
            }
        }
    }

    private var transport: some View {
        HStack(spacing: 12) {
            Button {
                Task {
                    do { try await model.start() } catch { errorMessage = error.localizedDescription }
                }
            } label: {
                Label("Start", systemImage: "play.fill").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            Button(action: model.stop) {
                Label("Stop", systemImage: "stop.fill").frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .disabled(!model.isPlaying)
        }
        .controlSize(.large)
        .disabled(model.isStarting)
        .font(.headline)
        .padding()
        .frame(maxWidth: 760)
        .frame(maxWidth: .infinity)
        .background(.bar)
    }
}

private struct MixerControls: View {
    let model: SequencerModel
    let track: Int
    let name: String
    @State private var pan = 0.0
    @State private var gain = 0.25

    var body: some View {
        HStack(spacing: 18) {
            Slider(value: $pan, in: -1...1) { Text("\(name) pan") }
                .accessibilityValue(pan.formatted(.number.precision(.fractionLength(2))))
                .onChange(of: pan) { model.engine.setPanPosition($0, forTrack: track) }
            Slider(value: $gain, in: 0...2) { Text("\(name) gain") }
                .accessibilityValue(gain.formatted(.number.precision(.fractionLength(2))))
                .onChange(of: gain) { model.engine.setAmpGain($0, forTrack: track) }
        }
    }
}
