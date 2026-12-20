// Copyright 2016 Hirohito Kato. All rights reserved.
import SwiftUI

struct SequencerView: View {
    @StateObject private var model = SequencerModel()
    @State private var mixing = false
    @State private var errorMessage: String?
    @State private var confirmReplacement = false
    @State private var restoring = false
    @State private var showingPresets = false
    @State private var presetIndex = 0
    @State private var copied = false
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var textSize

    private let colors: [Color] = [
        Color(red: 0.29, green: 0.36, blue: 0.98),
        Color(red: 1, green: 0.40, blue: 0.21),
        Color(red: 0.61, green: 0.32, blue: 0.95),
        Color(red: 0, green: 0.68, blue: 0.58)
    ]
    private let symbols = ["record.circle", "square.stack.3d.up.fill", "bolt.fill", "waveform"]

    var body: some View {
        ScrollView {
            VStack(spacing: sizeClass == .regular ? 26 : 12) {
                header
                tempo
                Picker("Editor", selection: $mixing) {
                    Text("Pattern").tag(false)
                    Text("Mixer").tag(true)
                }
                .pickerStyle(.segmented)
                ForEach(model.tracks.indices, id: \.self) { i in
                    trackRow(i)
                }
                codePanel
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .frame(maxWidth: 780)
            .frame(maxWidth: .infinity)
        }
        .clipped()
        .safeAreaInset(edge: .bottom) { transport }
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        .sheet(isPresented: $showingPresets) { presetPicker }
        .alert("Playback failed", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            HStack(spacing: 3) {
                ForEach(colors.indices, id: \.self) { i in
                    Capsule().fill(colors[i]).frame(width: 5, height: [16, 30, 22, 12][i])
                }
            }
            .accessibilityHidden(true)
            Text("Polyrhythm").font(.system(.largeTitle, design: .rounded).bold())
                .lineLimit(1).minimumScaleFactor(0.55)
            Spacer()
            Menu {
                Button {
                    showingPresets = true
                } label: {
                    Label("Rhythm Presets", systemImage: "music.note.list")
                }
                Button {
                    do { try model.setSounds() } catch { errorMessage = error.localizedDescription }
                } label: {
                    Label(model.soundsLoaded ? "Sounds Loaded" : "Load Sounds", systemImage: "waveform")
                }
                .disabled(model.soundsLoaded)
                Button {
                    restoring = true
                    confirmReplacement = true
                } label: {
                    Label("Restore Demo", systemImage: "arrow.counterclockwise")
                }
                Button(role: .destructive) {
                    restoring = false
                    confirmReplacement = true
                } label: {
                    Label("Clear All", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis").font(.headline)
                    .frame(width: 40, height: 40)
                    .background(Color(.secondarySystemGroupedBackground), in: Circle())
            }
            .foregroundStyle(.primary)
            .accessibilityLabel("Pattern options")
            .confirmationDialog(restoring ? "Replace the current pattern with the demo?" :
                                "Clear all steps, including hidden ones?",
                                isPresented: $confirmReplacement, titleVisibility: .visible) {
                Button(restoring ? "Restore Demo" : "Clear All", role: .destructive) {
                    model.replacePatterns(with: restoring ? SequencerModel.demo : [])
                }
            }
        }
    }

    private var presetPicker: some View {
        let presets = SequencerModel.presets
        return NavigationView {
            Form {
                Section {
                    Picker("Rhythm", selection: $presetIndex) {
                        ForEach(presets.indices, id: \.self) { i in
                            Text(presets[i].name).tag(i)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                } footer: {
                    Text("Presets replace all steps, including hidden ones, and clear Zap and Noiz. Your tempo and mix stay the same.")
                }
                Section("Swift · Kick and Snare") {
                    Text(presets[presetIndex].code)
                        .font(.system(.footnote, design: .monospaced))
                        .textSelection(.enabled)
                }
            }
            .navigationTitle("Rhythm Presets")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { showingPresets = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Apply") {
                        model.replacePatterns(with: presets[presetIndex].tracks)
                        showingPresets = false
                    }
                }
            }
        }
        .navigationViewStyle(.stack)
    }

    private var tempo: some View {
        adaptiveRow {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text("\(Int(model.tempo))")
                    .font(.system(.largeTitle, design: .rounded).weight(.semibold)).monospacedDigit()
                Text("BPM").font(.caption.bold()).foregroundStyle(.secondary)
            }
            .lineLimit(1).minimumScaleFactor(0.65)
            .accessibilityHidden(true)
            HStack(spacing: 6) {
                tempoButton("minus", amount: -1)
                Slider(value: Binding(get: { model.tempo }, set: { model.tempo = $0.rounded() }), in: 30...300) {
                    Text("Tempo")
                }
                .accessibilityValue("\(Int(model.tempo)) BPM")
                .tint(Color(.label))
                tempoButton("plus", amount: 1)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 22))
    }

    private func tempoButton(_ symbol: String, amount: Double) -> some View {
        Button {
            model.tempo += amount
        } label: {
            Image(systemName: symbol).font(.callout.bold())
                .frame(width: 32, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!(30...300).contains(model.tempo + amount))
        .accessibilityLabel(amount > 0 ? "Increase tempo" : "Decrease tempo")
    }

    @ViewBuilder
    private func adaptiveRow<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        if textSize >= .xxLarge {
            VStack(alignment: .leading, spacing: 8, content: content)
        } else {
            HStack(spacing: 12, content: content)
        }
    }

    private func trackRow(_ i: Int) -> some View {
        let track = model.tracks[i]
        return VStack(spacing: sizeClass == .regular ? 10 : 4) {
            adaptiveRow {
                HStack(spacing: 6) {
                    Image(systemName: symbols[i]).font(.headline).frame(minWidth: 24)
                        .foregroundStyle(colors[i]).accessibilityHidden(true)
                    Text(track.sound).font(.system(.headline, design: .rounded).bold())
                        .fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: 0)
                }
                if !mixing {
                    HStack(spacing: 8) {
                        lengthMenu(i, steps: true)
                        lengthMenu(i, steps: false)
                    }
                    .layoutPriority(1)
                    .tint(Color(.label))
                }
            }
            if mixing {
                mixer(i)
            } else {
                Pads(track: track, color: colors[i], playhead: model.playheads[i]) {
                    model.toggle(track: i, step: $0)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, sizeClass == .regular ? 20 : 14)
        .padding(.top, mixing ? 14 : 7)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 24))
    }

    private func lengthMenu(_ i: Int, steps: Bool) -> some View {
        let track = model.tracks[i]
        let count = steps ? track.steps : track.beats
        let unit = steps ? "step" : "beat"
        let title = "\(count) \(unit)\(count == 1 ? "" : "s")"
        return Menu {
            ForEach(SequencerModel.range, id: \.self) { value in
                Button {
                    model.resize(track: i, steps: steps ? value : track.steps, beats: steps ? track.beats : value)
                } label: {
                    if count == value { Label("\(value)", systemImage: "checkmark") }
                    else { Text("\(value)") }
                }
            }
        } label: {
            HStack(spacing: 5) {
                Text(title).font(.subheadline.weight(.medium)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.7)
                Image(systemName: "chevron.down").font(.caption2.bold())
            }
            .foregroundStyle(.primary)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(Color.primary.opacity(0.055), in: Capsule())
            .frame(minHeight: 44)
        }
        .accessibilityLabel("\(track.sound) \(unit)s")
        .accessibilityValue("\(count)")
    }

    private func mixer(_ i: Int) -> some View {
        let track = model.tracks[i]
        return adaptiveRow {
            VStack {
                HStack {
                    Text("Pan")
                    Spacer()
                    Text(track.pan, format: .number.precision(.fractionLength(2))).foregroundStyle(.secondary)
                }
                Slider(value: Binding(get: { track.pan }, set: { model.setPan($0, track: i) }), in: -1...1)
                    .accessibilityLabel("\(track.sound) pan")
                    .accessibilityValue(track.pan.formatted(.number.precision(.fractionLength(2))))
            }
            VStack {
                HStack {
                    Text("Gain")
                    Spacer()
                    Text(track.gain, format: .number.precision(.fractionLength(2))).foregroundStyle(.secondary)
                }
                Slider(value: Binding(get: { track.gain }, set: { model.setGain($0, track: i) }), in: 0...2)
                    .accessibilityLabel("\(track.sound) gain")
                    .accessibilityValue(track.gain.formatted(.number.precision(.fractionLength(2))))
            }
        }
        .font(.subheadline.monospacedDigit())
        .tint(colors[i])
    }

    private var codePanel: some View {
        let code = model.code
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Swift", systemImage: "swift")
                    .font(.system(.headline, design: .rounded).bold())
                Spacer()
                Button {
                    UIPasteboard.general.string = code
                    copied = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) { copied = false }
                } label: {
                    Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
                        .font(.subheadline.weight(.medium))
                        .frame(minHeight: 44)
                }
            }
            Divider()
            Text(code)
                .font(.system(.footnote, design: .monospaced))
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
        .onChange(of: code) { _ in copied = false }
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 18)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 24))
    }

    private var transport: some View {
        Button {
            if model.isPlaying { model.stop() }
            else {
                Task {
                    do { try await model.start() } catch { errorMessage = error.localizedDescription }
                }
            }
        } label: {
            Label(model.isPlaying ? "Stop" : "Play", systemImage: model.isPlaying ? "stop.fill" : "play.fill")
                .font(.system(.title3, design: .rounded).bold())
                .foregroundStyle(Color(.systemBackground))
                .frame(maxWidth: .infinity, minHeight: 58)
                .background(Color(.label), in: Capsule())
        }
        .buttonStyle(.plain)
        .disabled(model.isStarting)
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .frame(maxWidth: 780)
        .frame(maxWidth: .infinity)
        .background(Color(.systemGroupedBackground))
    }
}

private struct Pads: View {
    let track: SequencerModel.Track
    let color: Color
    @ObservedObject var playhead: SequencerModel.Playhead
    let toggle: (Int) -> Void
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        HStack(spacing: 0) {
            ForEach(0..<track.steps, id: \.self) { step in
                pad(step: step)
            }
        }
        .padding(.horizontal, -3)
    }

    private func pad(step: Int) -> some View {
        let on = track.pads[step]
        let playing = playhead.step == step
        let shape = RoundedRectangle(cornerRadius: track.steps > 10 ? 6 : 12, style: .continuous)
        return Button {
            toggle(step)
        } label: {
            shape.fill(color.opacity(on ? 1 : 0.12))
                .overlay {
                    if playing {
                        shape.inset(by: 4).strokeBorder(on ? Color.white : color, lineWidth: 2)
                    } else if on {
                        Capsule().fill(.white.opacity(0.85)).frame(width: 4, height: 14)
                    } else {
                        Circle().fill(color.opacity(0.4)).frame(width: 5, height: 5)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: sizeClass == .regular ? 84 : 44)
                .padding(.horizontal, track.steps > 10 ? 1.5 : 3)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(track.sound), step \(step + 1)")
        .accessibilityValue(on ? "On" : "Off")
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
