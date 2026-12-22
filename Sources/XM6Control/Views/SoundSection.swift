import SwiftUI
import SonyHeadphonesKit

extension View {
    func soundPanel() -> some View {
        self.padding(.horizontal, 15)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 13))
    }
}

struct SoundSection: View {
    @EnvironmentObject private var profileStore: EqualizerProfileStore
    @EnvironmentObject private var controller: HeadphonesController

    private var effectiveMode: ListeningMode? {
        controller.listeningMode ?? (controller.initialStateTimedOut ? .standard : nil)
    }

    private var effectivePresetCode: UInt8? {
        controller.equalizer?.presetCode ?? (controller.initialStateTimedOut ? EqualizerPreset.off.rawValue : nil)
    }

    /// The curve the faders edit. The headphones report ten bands; until a reply
    /// arrives, start from flat so the faders are still usable.
    private var bands: [Int] {
        let reported = controller.equalizer?.bands ?? []
        guard reported.count == SonyCommands.defaultBandCount else {
            return Array(repeating: 0, count: SonyCommands.defaultBandCount)
        }
        return reported
    }

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    NoiseControlSection()
                    listeningMode.soundPanel()
                    if let presetCode = effectivePresetCode {
                        equalizer(presetCode: presetCode)
                        profilesSection
                    } else {
                        LoadingRow()
                    }
                }
                .padding(.horizontal, 22)
                .padding(.top, 14)
                .padding(.bottom, 20)
                .frame(maxWidth: 820, minHeight: geometry.size.height, alignment: .top)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    private var listeningMode: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let mode = effectiveMode {
                if controller.listeningMode == nil {
                    StateNotReportedNote()
                }
                HStack {
                    Text("Listening Mode").font(.title3.bold())
                    Spacer()
                    Picker("Listening Mode", selection: Binding(
                        get: { mode },
                        set: { controller.setListeningMode($0) }
                    )) {
                        ForEach(ListeningMode.allCases) { option in
                            Text(option.label).tag(option)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(maxWidth: 410, alignment: .trailing)
                }
                if mode == .backgroundMusic {
                    HStack {
                        Text("Speaker distance")
                        Spacer()
                        Picker("Speaker distance", selection: Binding(
                            get: { controller.bgmRoomSize ?? .middle },
                            set: { controller.setBGMRoomSize($0) }
                        )) {
                            ForEach(BGMRoomSize.allCases) { size in
                                Text(size.label).tag(size)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .frame(maxWidth: 410, alignment: .trailing)
                    }
                }
            } else {
                LoadingRow()
            }
        }
    }

    @ViewBuilder
    private func equalizer(presetCode: UInt8) -> some View {
        // A Menu-backed picker can't show a value outside the enum, and the device can
        // report a personalized preset id set in Sony's app. Show that as its own
        // label instead of pretending the equalizer is off.
        let known = EqualizerPreset(rawValue: presetCode)

        VStack(spacing: 9) {
            HStack {
                Text("Equalizer").font(.title3.bold()).padding(.leading, 5)
                Spacer()
                Picker("Equalizer", selection: Binding(
                    get: { known },
                    set: { if let preset = $0 { controller.setEqualizerPreset(preset) } }
                )) {
                    if known == nil {
                        Text("Personalized").tag(EqualizerPreset?.none)
                    }
                    ForEach(EqualizerPreset.allCases) { preset in
                        Text(preset.label).tag(Optional(preset))
                    }
                }
                .labelsHidden()
                .fixedSize()
            }

            if known == .custom {
                customBands.soundPanel()
            } else {
                VStack(spacing: 10) {
                    Image(systemName: "slider.vertical.3").font(.largeTitle).foregroundStyle(.secondary)
                    Button("Switch to Custom") { controller.setEqualizerPreset(.custom) }
                        .help("Enable the ten-band equalizer")
                }
                .frame(minHeight: 100, maxHeight: 230)
                .soundPanel()
            }
        }
    }

    private var reportedBands: [Int]? {
        guard let bands = controller.equalizer?.bands,
              bands.count == SonyCommands.defaultBandCount else { return nil }
        return bands
    }

    private var profilesSection: some View {
        let active = controller.equalizer?.preset == .custom ? reportedBands.flatMap { profileStore.profile(matching: $0) } : nil
        return HStack(spacing: 14) {
            Text("Profiles").font(.title3.bold()).padding(.leading, 5)
            Picker("Profiles", selection: Binding(
                get: { active?.id },
                set: { id in
                    if let profile = profileStore.profiles.first(where: { $0.id == id }) {
                        controller.setEqualizerBands(profile.bands)
                    }
                }
            )) {
                Text("Choose Profile…").tag(UUID?.none).disabled(true)
                ForEach(profileStore.profiles) { profile in
                    Text(profile.name).tag(Optional(profile.id))
                }
            }
            .labelsHidden()
            .lineLimit(1)
            .frame(maxWidth: 325, alignment: .leading)
            .disabled(profileStore.profiles.isEmpty)
            Spacer(minLength: 0)
            Menu {
                ForEach(profileStore.profiles) { profile in
                    Menu(profile.name) {
                        Button("Rename…") {
                            if let name = ProfilePrompt.askForName(
                                title: "Rename Profile", message: "Choose a new profile name.",
                                suggested: profile.name, confirm: "Rename"
                            ) { profileStore.rename(profile.id, to: name) }
                        }
                        Button("Update with Current Curve") {
                            if let bands = reportedBands { profileStore.overwrite(profile.id, with: bands) }
                        }
                        .disabled(reportedBands == nil || reportedBands == profile.bands)
                        Divider()
                        Button("Delete…", role: .destructive) {
                            if ProfilePrompt.confirmDelete(profile.name) { profileStore.delete(profile.id) }
                        }
                    }
                }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .disabled(profileStore.profiles.isEmpty)
            .accessibilityLabel("Manage profiles")
            .help("Rename, update or delete a profile")
            Button("Save Current…") {
                guard let bands = reportedBands,
                      let name = ProfilePrompt.askForName(
                        title: "Save Equalizer Profile",
                        message: "Save the current equalizer curve on this Mac.",
                        suggested: "My Profile", confirm: "Save"
                      ) else { return }
                profileStore.add(name: name, bands: bands)
            }
            .disabled(reportedBands == nil)
        }
    }

    private var customBands: some View {
        VStack(spacing: 8) {
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(Array(bands.enumerated()), id: \.offset) { index, gain in
                    VStack(spacing: 4) {
                        Text(gain > 0 ? "+\(gain)" : "\(gain)")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)

                        VerticalFader(value: gain, range: SonyCommands.bandGainRange) { newGain in
                            var updated = bands
                            updated[index] = newGain
                            controller.setEqualizerBands(updated)
                        }
                        .frame(width: 24)
                        .frame(minHeight: 68, idealHeight: 80, maxHeight: 200)
                        .accessibilityLabel("Band \(index + 1) of \(bands.count)")
                        .accessibilityValue("\(gain)")
                    }
                    .frame(maxWidth: .infinity)
                }
            }

            HStack {
                Text("Low")
                Spacer()
                Button("Reset") {
                    controller.setEqualizerBands(Array(repeating: 0, count: SonyCommands.defaultBandCount))
                }
                .help("Reset to Flat")
                .controlSize(.small)
                .disabled(bands.allSatisfy { $0 == 0 })
                Spacer()
                Text("High")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }
}
