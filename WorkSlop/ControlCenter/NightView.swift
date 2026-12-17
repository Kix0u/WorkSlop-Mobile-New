import SwiftUI
import Foundation

struct NightView: View {
    @EnvironmentObject var api: KixouAPI

    @State private var scheduleEnabled = false
    @State private var startTime = NightView.date(hour: 23, minute: 30)
    @State private var endTime = NightView.date(hour: 7, minute: 0)
    @State private var restoreMode = "STOCK_RESTORE"

    @State private var brightness: Double = 50
    @State private var volume: Double = 50
    @State private var rgbHex = "00FF66"
    @State private var powerAction = "shutdown"

    @State private var automationEnabled = false
    @State private var idleEnabled = false
    @State private var idleMinutes: Double = 15
    @State private var emptyEnabled = false
    @State private var emptyMinutes: Double = 30
    @State private var returnWake = true
    @State private var didLoad = false

    private var nightActive: Bool { api.isNightActive }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                nightHero
                schedulerCard
                displayCard
                inputCard
                subsystemsCard
                mediaCard
                automationCard
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, 28)
        }
        .scrollIndicators(.hidden)
        .background(KixouBackground())
        .navigationTitle("Night Mode")
        .navigationBarTitleDisplayMode(.large)
        .refreshable { await loadAll() }
        .task {
            if !didLoad {
                didLoad = true
                await loadAll()
            }
        }
    }

    private func loadAll() async {
        await api.fetchNight()
        await api.fetchBootstrap()
        await api.fetchAutomation()
        syncNight()
        syncAutomation()
    }

    private func syncNight() {
        let status = api.night
        scheduleEnabled = status.scheduleEnabled ?? status.config?.scheduleEnabled ?? false
        startTime = NightView.date(from: status.startTime ?? status.config?.startTime ?? "23:30")
        endTime = NightView.date(from: status.endTime ?? status.config?.endTime ?? "07:00")
        restoreMode = status.restoreMode ?? status.config?.restoreMode ?? "STOCK_RESTORE"
    }

    private func syncAutomation() {
        let rules = api.automation
        automationEnabled = rules.enabled ?? false
        idleEnabled = rules.idle?.enabled ?? false
        idleMinutes = rules.idle?.minutes ?? 15
        emptyEnabled = rules.emptyHotspot?.enabled ?? false
        emptyMinutes = rules.emptyHotspot?.minutes ?? 30
        returnWake = rules.returnWake ?? true
    }

    // MARK: - Hero

    private var nightHero: some View {
        KixouCard(title: "Silent night mode", icon: "moon",
                  badge: nightActive ? "Active" : "Ready",
                  badgeTone: nightActive ? .green : .neutral) {
            Button {
                Task { await api.toggleNightMode(!nightActive) }
            } label: {
                Label(nightActive ? "Exit night mode" : "Enable night mode",
                      systemImage: nightActive ? "sun.max" : "moon")
                    .font(.system(size: 15, weight: .medium))
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(nightActive ? KixouTheme.cardRaised : KixouTheme.accent,
                                in: RoundedRectangle(cornerRadius: KixouTheme.controlRadius, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: KixouTheme.controlRadius, style: .continuous)
                            .strokeBorder(nightActive ? KixouTheme.stroke : Color.clear, lineWidth: 1)
                    }
                    .foregroundStyle(nightActive ? KixouTheme.text : KixouTheme.onAccent)
            }
            .buttonStyle(KixouPressStyle())

            VStack(alignment: .leading, spacing: 8) {
                checklistItem("Screens off (hard-lock)")
                checklistItem("Ryzen locked at 1.8 GHz · 22 C6 threads")
                checklistItem("RTX 4060 Ti P8 · 210/405 MHz · 0 RPM")
                checklistItem("RGB & LEDs off (#000000)")
                checklistItem("Realtek audio codec muted (D3 sleep)")
                checklistItem("Keyboard & mouse frozen")
                checklistItem("Wi-Fi 6 hotspot & server active")
            }
        }
    }

    private func checklistItem(_ text: String) -> some View {
        HStack(spacing: 10) {
            Circle()
                .fill(KixouTheme.muted)
                .frame(width: 4, height: 4)
            Text(text)
                .font(.system(size: 13))
                .foregroundStyle(KixouTheme.secondary)
        }
        .frame(minHeight: 20)
    }

    // MARK: - Scheduler

    private var schedulerCard: some View {
        KixouCard(title: "Midnight schedule", icon: "calendar.badge.clock", badge: "24/7", badgeTone: .cyan) {
            ToggleRow(title: "Daily automation",
                      subtitle: "Enables and releases silent mode on schedule",
                      isOn: $scheduleEnabled)

            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Start")
                        .font(.system(size: 12))
                        .foregroundStyle(KixouTheme.secondary)
                    DatePicker("", selection: $startTime, displayedComponents: .hourAndMinute)
                        .labelsHidden()
                        .datePickerStyle(.compact)
                        .tint(KixouTheme.cyan)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("End")
                        .font(.system(size: 12))
                        .foregroundStyle(KixouTheme.secondary)
                    DatePicker("", selection: $endTime, displayedComponents: .hourAndMinute)
                        .labelsHidden()
                        .datePickerStyle(.compact)
                        .tint(KixouTheme.cyan)
                }
                Spacer()
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Wake action")
                    .font(.system(size: 12))
                    .foregroundStyle(KixouTheme.secondary)
                Picker("Wake action", selection: $restoreMode) {
                    Text("Restore 100% stock").tag("STOCK_RESTORE")
                    Text("Stay in LIGHT-ECO").tag("LIGHT_ECO")
                    Text("Full shutdown").tag("SHUTDOWN")
                    Text("Sleep").tag("SLEEP")
                }
                .pickerStyle(.menu)
                .tint(KixouTheme.cyan)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            ActionButton(title: "Save schedule", icon: "checkmark.circle.fill", tone: .cyan) {
                Task {
                    await api.saveNightSchedule(enabled: scheduleEnabled,
                                                start: NightView.timeString(startTime),
                                                end: NightView.timeString(endTime),
                                                restore: restoreMode)
                    syncNight()
                }
            }
        }
    }

    // MARK: - Display

    private var displayCard: some View {
        KixouCard(title: "Screen & display", icon: "display", badge: "DDC/CI", badgeTone: .neutral) {
            HStack(spacing: 8) {
                ActionButton(title: "Turn off", icon: "moon.fill", tone: .red) {
                    Task { await api.setScreen(on: false) }
                }
                ActionButton(title: "Wake", icon: "sun.max.fill", tone: .green) {
                    Task { await api.setScreen(on: true) }
                }
            }

            ToggleRow(title: "Hard-lock screens off",
                      subtitle: "Persistent blackout, ignores mouse wake",
                      badge: (api.peripherals.hardLockScreen ?? false) ? "LOCKED" : "OFF",
                      badgeTone: (api.peripherals.hardLockScreen ?? false) ? .red : .neutral,
                      isOn: Binding(
                        get: { api.peripherals.hardLockScreen ?? false },
                        set: { value in Task { await api.setHardLock(value) } }
                      ), danger: true)

            ToggleRow(title: "Eco 60 Hz switch",
                      subtitle: "Reduces GPU display engine load",
                      badge: (api.peripherals.refreshRate60hz ?? false) ? "60 HZ" : "NATIVE",
                      badgeTone: (api.peripherals.refreshRate60hz ?? false) ? .green : .neutral,
                      isOn: Binding(
                        get: { api.peripherals.refreshRate60hz ?? false },
                        set: { value in Task { await api.setRefreshRate60(value) } }
                      ))

            SliderRow(title: "DDC/CI brightness",
                      valueLabel: "\(Int(brightness)) %",
                      value: $brightness, range: 0...100, step: 1,
                      tint: KixouTheme.cyan) { editing in
                if !editing { Task { await api.setBrightness(Int(brightness)) } }
            }
        }
    }

    // MARK: - Input

    private var inputCard: some View {
        KixouCard(title: "Keyboard & mouse", icon: "keyboard", badge: "0 W USB", badgeTone: .red) {
            ToggleRow(title: "Mouse — safe freeze (Mode A)",
                      subtitle: "Win32 BlockInput + wake blocking",
                      isOn: Binding(get: { api.peripherals.mouseMode1Blocked ?? false },
                                    set: { value in Task { await api.setMouseBlock(value) } }),
                      danger: true)
            ToggleRow(title: "Mouse — USB cutoff (Mode B)",
                      subtitle: "PnP disable, optical sensor powered off",
                      badge: "0 W", badgeTone: .red,
                      isOn: Binding(get: { api.peripherals.mouseMode2Cut ?? false },
                                    set: { value in Task { await api.setMouseCutoff(value) } }),
                      danger: true)
            ToggleRow(title: "Keyboard — safe freeze (Mode A)",
                      subtitle: "Input freeze and wake disarming",
                      isOn: Binding(get: { api.peripherals.keyboardMode1Blocked ?? false },
                                    set: { value in Task { await api.setKeyboardBlock(value) } }),
                      danger: true)
            ToggleRow(title: "Keyboard — USB cutoff (Mode B)",
                      subtitle: "Composite disable, RGB and switches off",
                      badge: "0 W", badgeTone: .red,
                      isOn: Binding(get: { api.peripherals.keyboardMode2Cut ?? false },
                                    set: { value in Task { await api.setKeyboardCutoff(value) } }),
                      danger: true)
        }
    }

    // MARK: - Subsystems

    private var subsystemsCard: some View {
        KixouCard(title: "Subsystems", icon: "powerplug", badge: "CUTOFFS", badgeTone: .orange) {
            ToggleRow(title: "Webcam", subtitle: "PnP disable camera for privacy & power",
                      badge: "0 W", badgeTone: .red,
                      isOn: Binding(get: { api.peripherals.webcamDisabled ?? false },
                                    set: { value in Task { await api.setWebcam(value) } }),
                      danger: true)
            ToggleRow(title: "Bluetooth radio", subtitle: "PnP disable of the Bluetooth adapter",
                      badge: "0 W", badgeTone: .red,
                      isOn: Binding(get: { api.peripherals.bluetoothDisabled ?? false },
                                    set: { value in Task { await api.setBluetooth(value) } }),
                      danger: true)
            ToggleRow(title: "Mute audio DAC / speakers",
                      subtitle: "Realtek codec enters D3 cold sleep",
                      isOn: Binding(get: { api.peripherals.audioMuted ?? false },
                                    set: { value in Task { await api.setAudioMute(value) } }),
                      danger: true)
            ToggleRow(title: "Secondary network cards",
                      subtitle: "Disables VMnet1, VMnet8 and USB Ethernet",
                      badge: (api.telemetry.secondaryNicsDisabled ?? api.bootstrap.secondaryNicsDisabled ?? false) ? "OFF" : "ON",
                      badgeTone: .red,
                      isOn: Binding(get: { api.telemetry.secondaryNicsDisabled ?? api.bootstrap.secondaryNicsDisabled ?? false },
                                    set: { value in Task { await api.setSecondaryNics(value) } }),
                      danger: true)
            ToggleRow(title: "Blackout RGB & LEDs",
                      subtitle: "LEDs #000000, USB suspend, NVMe APST 100 ms",
                      isOn: Binding(get: { api.peripherals.rgbBlackout ?? false },
                                    set: { value in Task { await api.setRgbBlackout(value) } }),
                      danger: true)
            HStack(spacing: 8) {
                Text("RGB color")
                    .font(.kixou(size: 10.5, weight: .medium, design: .rounded))
                    .foregroundStyle(KixouTheme.muted)
                Spacer(minLength: 4)
                ForEach(["00FF66", "00B4FF", "B000FF", "FF6B00", "FFFFFF"], id: \.self) { hex in
                    Button {
                        rgbHex = hex
                        Task { await api.setRgbColor(hex) }
                    } label: {
                        Circle()
                            .fill(Color(hex: UInt32(hex, radix: 16) ?? 0xFFFFFF))
                            .frame(width: 18, height: 18)
                            .overlay(
                                Circle().strokeBorder(rgbHex.uppercased() == hex
                                                      ? KixouTheme.text
                                                      : KixouTheme.stroke,
                                                      lineWidth: rgbHex.uppercased() == hex ? 2 : 1)
                            )
                    }
                    .buttonStyle(.plain)
                }
                TextField("#RRGGBB", text: $rgbHex)
                    .font(.kixou(size: 10, weight: .medium, design: .monospaced))
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .multilineTextAlignment(.center)
                    .frame(width: 78)
                    .padding(.vertical, 5)
                    .background(RoundedRectangle(cornerRadius: 7).fill(KixouTheme.cardRaised))
                    .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(KixouTheme.stroke, lineWidth: 1))
                    .onSubmit { Task { await api.setRgbColor(rgbHex) } }
            }
            ToggleRow(title: "Power button",
                      subtitle: "Locks the case power button",
                      badge: (api.peripherals.powerButtonLocked ?? false) ? "LOCKED" : "ACTIVE",
                      badgeTone: (api.peripherals.powerButtonLocked ?? false) ? .orange : .green,
                      isOn: Binding(get: { api.peripherals.powerButtonLocked ?? false },
                                    set: { value in Task { await api.setPowerButtonLock(value) } }),
                      danger: true)
            HStack(spacing: 8) {
                Text("Power button action")
                    .font(.kixou(size: 10.5, weight: .medium, design: .rounded))
                    .foregroundStyle(KixouTheme.muted)
                Spacer(minLength: 4)
                Picker("Action", selection: $powerAction) {
                    Text("Nothing").tag("nothing")
                    Text("Sleep").tag("sleep")
                    Text("Hibernate").tag("hibernate")
                    Text("Shut down").tag("shutdown")
                }
                .pickerStyle(.menu)
                .tint(KixouTheme.orange)
                .onChange(of: powerAction) { value in
                    Task { await api.setPowerButtonAction(value) }
                }
            }
            ToggleRow(title: "Button & chassis LEDs",
                      subtitle: "Turns off button and motherboard lighting",
                      badge: (api.peripherals.chassisLedOff ?? false) ? "0 W OFF" : "ON",
                      badgeTone: (api.peripherals.chassisLedOff ?? false) ? .orange : .green,
                      isOn: Binding(get: { api.peripherals.chassisLedOff ?? false },
                                    set: { value in Task { await api.setChassisLed(value) } }),
                      danger: true)
        }
    }

    // MARK: - Media

    private var mediaCard: some View {
        KixouCard(title: "Media & volume", icon: "speaker.wave.2.fill", badge: "REALTEK", badgeTone: .neutral) {
            SliderRow(title: "Master volume",
                      valueLabel: "\(Int(volume)) %",
                      value: $volume, range: 0...100, step: 2,
                      tint: KixouTheme.cyan) { editing in
                if !editing { Task { await api.setVolume(Int(volume)) } }
            }
            HStack(spacing: 8) {
                mediaButton("backward.fill", action: "prev", tone: .neutral)
                mediaButton("playpause.fill", action: "playpause", tone: .cyan)
                mediaButton("forward.fill", action: "next", tone: .neutral)
                mediaButton("speaker.slash.fill", action: "mute", tone: .red)
            }
        }
    }

    private func mediaButton(_ icon: String, action: String, tone: KixouTone) -> some View {
        Button {
            Task { await api.sendMediaKey(action) }
        } label: {
            Image(systemName: icon)
                .font(.kixou(size: 15, weight: .medium))
                .foregroundStyle(tone == .neutral ? KixouTheme.text : tone.color)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(tone == .neutral ? KixouTheme.cardRaised : tone.background)
                )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Automation

    private var automationCard: some View {
        KixouCard(title: "Automation rules", icon: "gearshape.2.fill",
                  badge: automationEnabled ? "ON" : "OFF",
                  badgeTone: automationEnabled ? .green : .neutral) {
            ToggleRow(title: "Automation engine",
                      subtitle: "Manual actions keep priority for 90 s",
                      isOn: $automationEnabled)

            ToggleRow(title: "Idle → LIGHT-ECO",
                      subtitle: "Switches after \(Int(idleMinutes)) min without keyboard/mouse",
                      isOn: $idleEnabled)
            SliderRow(title: "Idle threshold", valueLabel: "\(Int(idleMinutes)) min",
                      value: $idleMinutes, range: 5...60, step: 5, tint: KixouTheme.orange)

            ToggleRow(title: "Empty hotspot → screens off",
                      subtitle: "ULTRA-ECO after \(Int(emptyMinutes)) min without clients",
                      isOn: $emptyEnabled)
            SliderRow(title: "No-client threshold", valueLabel: "\(Int(emptyMinutes)) min",
                      value: $emptyMinutes, range: 5...120, step: 5, tint: KixouTheme.orange)

            ToggleRow(title: "Wake when a client returns",
                      subtitle: "Turns screens back on and restores the profile",
                      isOn: $returnWake)

            ActionButton(title: "Save rules", icon: "checkmark.circle.fill", tone: .cyan) {
                Task {
                    await api.saveAutomation(enabled: automationEnabled,
                                             idleEnabled: idleEnabled,
                                             idleMinutes: idleMinutes,
                                             emptyEnabled: emptyEnabled,
                                             emptyMinutes: emptyMinutes,
                                             returnWake: returnWake)
                    syncAutomation()
                }
            }
        }
    }

    // MARK: - Date helpers

    static func date(hour: Int, minute: Int) -> Date {
        Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: Date()) ?? Date()
    }

    static func date(from string: String) -> Date {
        let parts = string.split(separator: ":")
        let hour = Int(parts.first ?? "23") ?? 23
        let minute = Int(parts.last ?? "30") ?? 30
        return date(hour: hour, minute: minute)
    }

    static func timeString(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }
}
