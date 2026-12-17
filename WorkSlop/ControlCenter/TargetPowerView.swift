import SwiftUI

/// Target wall power: the user picks a watt ceiling and the regulator walks the
/// profile ladder until the measurement passes under it.
struct TargetPowerView: View {
    @EnvironmentObject var api: KixouAPI

    @State private var enabled = false
    @State private var targetWatts: Double = 45
    @State private var hysteresisWatts: Double = 5
    @State private var saving = false
    @State private var didLoad = false

    private var status: PowerTargetStatus { api.powerTarget }
    private var measured: Bool { api.telemetry.power?.isMeasured == true || api.powerMeter.isLive }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: KixouSpace.section) {
                statusCard
                settingsCard
                if !measured { meterHint }
                explanationCard
            }
            .padding(.horizontal, KixouTheme.gutter)
            .padding(.top, KixouSpace.xs)
            .padding(.bottom, KixouSpace.xxl)
        }
        .scrollIndicators(.hidden)
        .background(KixouBackground())
        .navigationTitle("Power target")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await loadAll() }
        .task {
            if !didLoad {
                didLoad = true
                await loadAll()
            }
        }
    }

    private func loadAll() async {
        await api.fetchPowerTarget()
        await api.fetchPowerMeter()
        apply(status: api.powerTarget)
    }

    private func apply(status: PowerTargetStatus) {
        enabled = status.enabled ?? false
        targetWatts = min(200, max(15, status.targetWatts ?? 45))
        hysteresisWatts = min(20, max(1, status.hysteresisWatts ?? 5))
    }

    // MARK: - Status

    private var statusCard: some View {
        KixouCard(title: "Regulator",
                  icon: "target",
                  badge: enabled ? "ACTIVE" : "OFF",
                  badgeTone: enabled ? .green : .neutral) {
            HStack(alignment: .firstTextBaseline, spacing: KixouSpace.xs) {
                Text(Fmt.number(status.currentW ?? api.telemetry.power?.totalWallWatts, digits: 1))
                    .font(KixouType.mono(38, weight: .semibold))
                    .foregroundStyle(KixouTheme.text)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .contentTransition(.numericText())
                Text("W")
                    .font(KixouType.mono(14))
                    .foregroundStyle(KixouTheme.muted)
                Spacer(minLength: KixouSpace.s)
                MeasurementBadge(source: api.telemetry.power?.source)
            }

            Text("Target \(Fmt.number(targetWatts, digits: 0)) W · margin ± \(Fmt.number(hysteresisWatts, digits: 0)) W")
                .font(KixouType.note)
                .foregroundStyle(KixouTheme.secondary)

            if !status.ladder.isEmpty {
                Hairline()
                LadderRail(ladder: status.ladder, rung: status.rung ?? 0)
                HStack {
                    Text("Current profile")
                        .font(KixouType.note)
                        .foregroundStyle(KixouTheme.muted)
                    Spacer()
                    Text(status.profile ?? "—")
                        .font(KixouType.mono(12))
                        .foregroundStyle(KixouTheme.text)
                }
            }

            if let blocked = status.blockedLabel {
                Hairline()
                hint(blocked, tone: KixouTheme.orange)
            } else if let reason = status.reasonLabel {
                Hairline()
                hint(reason, tone: KixouTheme.yellow)
            } else if let step = status.lastStep, step != "none" {
                Hairline()
                hint(step == "down" ? "Last move: one step more efficient."
                                    : "Last move: one step higher.",
                     tone: KixouTheme.muted)
            }
        }
    }

    private func hint(_ text: String, tone: Color) -> some View {
        HStack(alignment: .top, spacing: KixouSpace.s) {
            Image(systemName: "info.circle")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(tone)
            Text(text)
                .font(KixouType.note)
                .foregroundStyle(tone)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Settings

    private var settingsCard: some View {
        KixouCard(title: "Ceiling", icon: "slider.horizontal.3") {
            ToggleRow(title: "Regulate automatically",
                      subtitle: "Steps down when above the target, steps back up after 60 s below it.",
                      isOn: $enabled)

            SliderRow(title: "Target power",
                      valueLabel: "\(Fmt.number(targetWatts, digits: 0)) W",
                      value: $targetWatts,
                      range: 15...200,
                      step: 1,
                      onEditingChanged: { editing in
                          if !editing { Task { await save() } }
                      })

            SliderRow(title: "Margin (anti-oscillation)",
                      valueLabel: "± \(Fmt.number(hysteresisWatts, digits: 0)) W",
                      value: $hysteresisWatts,
                      range: 1...20,
                      step: 1,
                      tint: KixouTheme.accentSecondary,
                      onEditingChanged: { editing in
                          if !editing { Task { await save() } }
                      })

            ActionButton(title: saving ? "Saving…" : "Apply",
                         icon: "checkmark",
                         tone: .cyan) {
                Task { await save() }
            }
            .disabled(saving)
        }
    }

    private func save() async {
        saving = true
        await api.savePowerTarget(enabled: enabled,
                                  targetWatts: targetWatts,
                                  hysteresisWatts: hysteresisWatts)
        apply(status: api.powerTarget)
        saving = false
    }

    private var meterHint: some View {
        KixouCard(title: "Measurement", badge: "ESTIMATED", badgeTone: .neutral) {
            Text("The regulator follows wall power. Without a smart plug it follows the estimate, which ignores the screen and peripherals.")
                .font(KixouType.note)
                .foregroundStyle(KixouTheme.muted)
                .fixedSize(horizontal: false, vertical: true)
            NavigationLink {
                PowerMeterView()
            } label: {
                KixouLinkRow(title: "Set up a smart plug",
                             subtitle: "Tasmota or Shelly, on the local network",
                             icon: "power",
                             badge: "Recommended",
                             tone: .green)
            }
            .buttonStyle(KixouPressStyle())
        }
    }

    private var explanationCard: some View {
        KixouCard(title: "How it works", icon: "info.circle") {
            Text("1. Wall power is compared with the target plus the margin.\n2. Two cycles above (20 s) step down one level: STOCK → LIGHT → ULTRA → SUPREME.\n3. Six cycles below the target (60 s) step back up one level, so the PC does not stay capped for no reason.\n4. The regulator pauses during night mode or a thermal alert.")
                .font(KixouType.note)
                .foregroundStyle(KixouTheme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
