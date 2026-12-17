import SwiftUI

/// One-tap macros. The chip row lives on the home screen; this file holds the
/// shared chip and the editor used to create or tweak a scene.
struct SceneChip: View {
    @EnvironmentObject var api: KixouAPI
    let scene: KixouScene
    var onEdit: (KixouScene) -> Void
    var onDelete: (KixouScene) -> Void

    var body: some View {
        Button {
            KixouHaptics.tap()
            Task { await api.applyScene(scene) }
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: scene.symbol)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(scene.tone.color)
                    Spacer(minLength: 0)
                    if scene.builtin == true {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 8, weight: .medium))
                            .foregroundStyle(KixouTheme.muted.opacity(0.7))
                    }
                }
                Text(scene.name)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(KixouTheme.text)
                    .lineLimit(1)
                Text(scene.actions.summary)
                    .font(.system(size: 10))
                    .foregroundStyle(KixouTheme.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(width: 128, alignment: .leading)
            .padding(12)
            .background(KixouTheme.cardRaised, in: RoundedRectangle(cornerRadius: KixouTheme.tileRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: KixouTheme.tileRadius, style: .continuous)
                    .strokeBorder(scene.tone.color.opacity(0.22), lineWidth: 1)
            }
        }
        .buttonStyle(KixouPressStyle())
        .contextMenu {
            Button {
                onEdit(scene)
            } label: {
                Label("Edit", systemImage: "slider.horizontal.3")
            }
            Button {
                Task { await api.duplicateScene(scene) }
            } label: {
                Label("Duplicate", systemImage: "plus.square.on.square")
            }
            if let index = api.scenes.firstIndex(of: scene) {
                Button {
                    move(from: index, by: -1)
                } label: {
                    Label("Move left", systemImage: "arrow.left")
                }
                .disabled(index == 0)
                Button {
                    move(from: index, by: 1)
                } label: {
                    Label("Move right", systemImage: "arrow.right")
                }
                .disabled(index >= api.scenes.count - 1)
            }
            if scene.builtin != true {
                Button(role: .destructive) {
                    onDelete(scene)
                } label: {
                    Label("Delete", systemImage: "trash")
                }
            }
        }
    }

    private func move(from index: Int, by offset: Int) {
        let target = index + offset
        guard api.scenes.indices.contains(index), api.scenes.indices.contains(target) else { return }
        var ordered = api.scenes
        ordered.swapAt(index, target)
        Task { await api.reorderScenes(ordered) }
    }
}

struct SceneEditorView: View {
    @EnvironmentObject var api: KixouAPI
    @Environment(\.dismiss) private var dismiss

    let existing: KixouScene?
    var prefill = false

    @State private var name = ""
    @State private var icon = "sparkles"
    @State private var color = "cyan"
    @State private var actions = SceneActions()
    @State private var didLoad = false
    @State private var saving = false

    private let icons = [
        "sparkles", "gamecontroller.fill", "brain.head.profile", "moon.stars.fill",
        "leaf.fill", "display", "speaker.wave.2.fill", "wifi", "bolt.fill",
        "person.fill", "film.fill", "music.note", "terminal.fill", "shield.fill"
    ]
    private let colors = ["cyan", "green", "orange", "purple", "red", "yellow", "blue"]

    private var tone: KixouTone {
        switch color {
        case "green": return .green
        case "orange": return .orange
        case "purple": return .purple
        case "red": return .red
        case "yellow": return .yellow
        default: return .cyan
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Identity") {
                    TextField("Scene name", text: $name)
                        .textInputAutocapitalization(.words)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Icon").font(.caption).foregroundStyle(.secondary)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 7), spacing: 8) {
                            ForEach(icons, id: \.self) { symbol in
                                Button {
                                    icon = symbol
                                } label: {
                                    Image(systemName: symbol)
                                        .font(.system(size: 15))
                                        .frame(width: 34, height: 34)
                                        .background(
                                            RoundedRectangle(cornerRadius: 8)
                                                .fill(icon == symbol ? tone.color.opacity(0.22) : KixouTheme.cardRaised)
                                        )
                                        .foregroundStyle(icon == symbol ? tone.color : KixouTheme.secondary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Color").font(.caption).foregroundStyle(.secondary)
                        HStack(spacing: 10) {
                            ForEach(colors, id: \.self) { key in
                                Button {
                                    color = key
                                } label: {
                                    Circle()
                                        .fill(sceneTone(key).color)
                                        .frame(width: 24, height: 24)
                                        .overlay {
                                            Circle().strokeBorder(KixouTheme.text, lineWidth: color == key ? 2 : 0)
                                        }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                Section("Profile") {
                    Picker("Power profile", selection: $actions.profile) {
                        Text("Don't change").tag(String?.none)
                        Text("SUPREME").tag(String?.some("SUPREME_ECO"))
                        Text("ULTRA-ECO").tag(String?.some("ULTRA_ECO"))
                        Text("LIGHT-ECO").tag(String?.some("LIGHT_ECO"))
                        Text("STOCK").tag(String?.some("STOCK_GAMING"))
                    }
                }

                Section("Night mode") {
                    triState("Night mode", value: $actions.nightMode)
                }

                Section("Screen and sound") {
                    triState("Screen on", value: $actions.screenOn)
                    if actions.brightness != nil {
                        SliderRow(title: "Brightness",
                                  valueLabel: "\(actions.brightness ?? 0) %",
                                  value: Binding(
                                    get: { Double(actions.brightness ?? 50) },
                                    set: { actions.brightness = Int($0) }
                                  ),
                                  range: 0...100, step: 5)
                    } else {
                        addButton("Set brightness") { actions.brightness = 60 }
                    }
                    if actions.volume != nil {
                        SliderRow(title: "Volume",
                                  valueLabel: "\(actions.volume ?? 0) %",
                                  value: Binding(
                                    get: { Double(actions.volume ?? 50) },
                                    set: { actions.volume = Int($0) }
                                  ),
                                  range: 0...100, step: 5)
                    } else {
                        addButton("Set volume") { actions.volume = 50 }
                    }
                    triState("Mute audio", value: $actions.audioMute)
                }

                Section("Peripherals") {
                    triState("RGB off", value: $actions.rgbBlackout)
                    triState("Chassis LED off", value: $actions.chassisLedOff)
                    triState("Power button locked", value: $actions.powerButtonLock)
                    triState("Bluetooth off", value: $actions.bluetoothOff)
                    triState("Webcam off", value: $actions.webcamOff)
                }

                Section("Network (QoS)") {
                    Picker("Bandwidth cap", selection: $actions.qosCap) {
                        Text("Don't change").tag(String?.none)
                        Text("Uncapped").tag(String?.some("uncapped"))
                        Text("10 Mbps").tag(String?.some("10mbps"))
                        Text("5 Mbps").tag(String?.some("5mbps"))
                        Text("1 Mbps").tag(String?.some("1mbps"))
                        Text("100 kbps").tag(String?.some("100kbps"))
                    }
                    triState("QoS priority", value: $actions.qosVip)
                    triState("Pause Windows updates", value: $actions.pauseUpdates)
                }
            }
            .tint(KixouTheme.accent)
            .navigationTitle(existing == nil ? "New scene" : "Edit scene")
            .navigationBarTitleDisplayMode(.inline)
            .scrollContentBackground(.hidden)
            .background(KixouBackground())
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(saving ? "…" : "Save") { save() }
                        .disabled(saving || name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .task {
                guard !didLoad else { return }
                didLoad = true
                if let existing {
                    name = existing.name
                    icon = existing.symbol
                    color = existing.color ?? "cyan"
                    actions = existing.actions
                } else if prefill, let current = await api.fetchCurrentSceneActions() {
                    actions = current
                }
            }
        }
    }

    private func save() {
        saving = true
        Task {
            let ok = await api.saveScene(
                id: existing?.id,
                name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                icon: icon,
                color: color,
                actions: actions
            )
            saving = false
            if ok { dismiss() }
        }
    }

    private func addButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: "plus.circle")
                .font(.system(size: 13))
                .foregroundStyle(KixouTheme.accent)
        }
    }

    private func triState(_ title: String, value: Binding<Bool?>) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 14))
            Spacer()
            Picker(title, selection: value) {
                Text("Ignore").tag(Bool?.none)
                Text("Yes").tag(Bool?.some(true))
                Text("No").tag(Bool?.some(false))
            }
            .pickerStyle(.segmented)
            .frame(width: 180)
            .labelsHidden()
        }
    }

    private func sceneTone(_ key: String) -> KixouTone {
        switch key {
        case "green": return .green
        case "orange": return .orange
        case "purple": return .purple
        case "red": return .red
        case "yellow": return .yellow
        default: return .cyan
        }
    }
}
