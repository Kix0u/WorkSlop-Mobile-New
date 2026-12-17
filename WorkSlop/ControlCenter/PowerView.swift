import SwiftUI
import Charts

struct PowerView: View {
    @EnvironmentObject var api: KixouAPI

    @State private var gpuWatts: Double = 115
    @State private var gpuMin: Double = 60
    @State private var gpuMax: Double = 200
    @State private var cpuPercent: Double = 100
    @State private var cpuBoost = true

    @State private var warnTemp: Double = 70
    @State private var critTemp: Double = 80
    @State private var shutdownTemp: Double = 90
    @State private var autoKill = false
    @State private var didLoad = false

    private var snapshot: TelemetrySnapshot { api.telemetry }
    private var power: PowerMetrics? { snapshot.power }
    private var cpu: CPUMetrics? { snapshot.cpu }
    private var gpu: GPUMetrics? { snapshot.gpu }
    private var network: NetworkMetrics? { snapshot.network }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: KixouSpace.section) {
                    ConsoleHeader(eyebrow: "WorkSlop · Silicon",
                                  title: "Power",
                                  subtitle: "Profiles, limits and thermals",
                                  trailing: AnyView(ConnectionStatusButton()))
                    ProfileRail(current: api.profile) { profile in
                        Task { await api.setProfile(profile) }
                    }
                    metricsCard
                    limitsCard
                    consumptionChart
                    temperaturesChart
                    hotspotChart
                    siliconCard
                    watchdogCard
                }
                .padding(.horizontal, KixouTheme.gutter)
                .padding(.top, KixouSpace.xs)
                .padding(.bottom, KixouSpace.xxl)
            }
            .scrollIndicators(.hidden)
            .background(KixouBackground())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .navigationBar)
            .refreshable { await loadAll() }
            .task {
                if !didLoad {
                    didLoad = true
                    await loadAll()
                }
            }
        }
    }

    private func loadAll() async {
        async let telemetry: Void = api.fetchTelemetry()
        async let limits: Void = api.fetchLimits()
        async let watchdog: Void = api.fetchWatchdog()
        _ = await (telemetry, limits, watchdog)
        applyLimits()
        applyWatchdog()
    }

    private func applyLimits() {
        let gpuLimits = api.limits.gpu
        gpuMin = gpuLimits?.minWatts ?? 60
        gpuMax = max(gpuMin + 5, gpuLimits?.maxWatts ?? 200)
        gpuWatts = min(gpuMax, max(gpuMin, gpuLimits?.currentWatts ?? gpuLimits?.configuredWatts ?? 115))
        cpuPercent = min(100, max(5, api.limits.cpu?.maxPercent ?? 100))
        cpuBoost = api.limits.cpu?.boostEnabled ?? true
    }

    private func applyWatchdog() {
        guard let config = api.watchdog.config else { return }
        warnTemp = config.warnCpuC ?? 70
        critTemp = config.critCpuC ?? 80
        shutdownTemp = config.shutdownCpuC ?? 90
        autoKill = config.autoKillRunaway ?? false
    }

    // MARK: - Metrics

    private var metricsCard: some View {
        KixouCard(title: "Reading", badge: api.profile.replacingOccurrences(of: "_", with: "-"), badgeTone: .cyan) {
            VStack(spacing: 16) {
                PowerDial(watts: power?.totalWallWatts, size: 190)
                    .frame(maxWidth: .infinity)

                BaselineRail(watts: power?.totalWallWatts)
                Hairline()

                VStack(spacing: 10) {
                    MetricRow(label: "Wall power",
                              value: Fmt.watts(power?.totalWallWatts, digits: 1))
                    MetricRow(label: "CPU package",
                              value: Fmt.watts(power?.cpuPackageWatts, digits: 1))
                    MetricRow(label: "Vcore · temperature",
                              value: "\(Fmt.number(cpu?.vcoreVolts, digits: 2)) V · \(Fmt.celsius(cpu?.packageTempC))")
                    MetricRow(label: "GPU board",
                              value: Fmt.watts(power?.gpuBoardWatts, digits: 1))
                    MetricRow(label: "P-state · clocks",
                              value: "\(gpu?.pstate ?? "P8") · \(Fmt.int(gpu?.coreClockMhz))/\(Fmt.int(gpu?.memoryClockMhz)) MHz")
                    MetricRow(label: "Threads parked",
                              value: "\(cpu?.parkedThreadsCount ?? 22) / 24")
                    MetricRow(label: "Hotspot",
                              value: "\(Fmt.number(network?.hotspotTotalMbps, digits: 1)) Mbps · \(network?.activeClientsCount ?? 1) client(s)")
                    MetricRow(label: "Energy saved",
                              value: "\(Fmt.number(power?.lifetimeWhSaved ?? power?.cumulativeWhSaved, digits: 1)) Wh",
                              tone: .green)
                }
            }
        }
    }

    // MARK: - Limits

    private var limitsCard: some View {
        KixouCard(title: "Hardware limits") {
            SliderRow(title: "Power limit GPU",
                      valueLabel: "\(Int(gpuWatts)) W",
                      value: $gpuWatts,
                      range: gpuMin...gpuMax,
                      step: 5,
                      tint: KixouTheme.accent)
            Hairline()
            SliderRow(title: "CPU max",
                      valueLabel: "\(Int(cpuPercent)) %",
                      value: $cpuPercent,
                      range: 5...100,
                      step: 5,
                      tint: KixouTheme.accent)
            Hairline()
            ToggleRow(title: "CPU Boost",
                      subtitle: "Disabling it reduces power spikes",
                      badge: cpuBoost ? "Enabled" : "Disabled",
                      badgeTone: cpuBoost ? .green : .neutral,
                      isOn: $cpuBoost)
            HStack(spacing: 10) {
                ActionButton(title: "Apply", icon: "checkmark") {
                    Task {
                        await api.setGpuLimit(gpuWatts)
                        await api.setCpuLimit(percent: cpuPercent, boost: cpuBoost)
                        applyLimits()
                    }
                }
                ActionButton(title: "Reset", icon: "arrow.uturn.backward", filled: false) {
                    Task {
                        await api.resetLimits()
                        applyLimits()
                    }
                }
            }
        }
    }

    // MARK: - Charts

    private var consumptionChart: some View {
        chartCard(
            title: "Consumption",
            series: [
                ("Wall", api.wallHistory, KixouTheme.accent),
                ("CPU", api.cpuPowerHistory, KixouTheme.accentSecondary),
                ("GPU", api.gpuPowerHistory, KixouTheme.muted)
            ],
            unit: "W",
            height: 200
        )
    }

    private var temperaturesChart: some View {
        chartCard(
            title: "Temperatures",
            series: [
                ("CPU", api.cpuTempHistory, KixouTheme.accent),
                ("GPU", api.gpuTempHistory, KixouTheme.accentSecondary),
                ("NVMe", api.nvmeTempHistory, KixouTheme.muted)
            ],
            unit: "°C",
            height: 132
        )
    }

    private var hotspotChart: some View {
        chartCard(
            title: "Hotspot throughput",
            series: [
                ("Down", api.netRxHistory, KixouTheme.accent),
                ("Up", api.netTxHistory, KixouTheme.accentSecondary)
            ],
            unit: "Mbps",
            height: 132
        )
    }

    private func chartCard(title: String, series: [(String, [ChartPoint], Color)],
                           unit: String, height: CGFloat) -> some View {
        KixouCard(title: title) {
            HStack(spacing: 14) {
                ForEach(series.indices, id: \.self) { index in
                    HStack(spacing: 5) {
                        Circle()
                            .fill(series[index].2)
                            .frame(width: 5, height: 5)
                        Text(series[index].0)
                            .font(.system(size: 11))
                            .foregroundStyle(KixouTheme.muted)
                    }
                }
                Spacer()
                Text(unit)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(KixouTheme.muted)
            }

            Chart {
                ForEach(series.indices, id: \.self) { index in
                    ForEach(series[index].1) { point in
                        LineMark(
                            x: .value("Time", point.date),
                            y: .value("Value", point.value)
                        )
                        .foregroundStyle(series[index].2)
                        .lineStyle(StrokeStyle(lineWidth: index == 0 ? 1.8 : 1.2,
                                               lineCap: .round, lineJoin: .round))
                        .interpolationMethod(.catmullRom)
                    }
                }
            }
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 3)) { _ in
                    AxisValueLabel(format: .dateTime.hour().minute())
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(KixouTheme.muted)
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { _ in
                    AxisGridLine().foregroundStyle(KixouTheme.stroke)
                    AxisValueLabel()
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(KixouTheme.muted)
                }
            }
            .frame(height: height)
        }
    }

    // MARK: - Silicon matrix

    private var siliconCard: some View {
        let threads = displayThreads
        let parked = threads.filter { $0.isParked ?? true }.count
        return KixouCard(title: "Silicon matrix",
                         badge: "\(threads.count - parked) active · \(parked) in C6",
                         badgeTone: .neutral) {
            VStack(alignment: .leading, spacing: 10) {
                Text("CCD 0 — cores 0 to 5")
                    .font(.system(size: 11))
                    .foregroundStyle(KixouTheme.muted)
                threadGrid(Array(threads.prefix(12)))
                Text("CCD 1 — cores 6 to 11")
                    .font(.system(size: 11))
                    .foregroundStyle(KixouTheme.muted)
                    .padding(.top, 6)
                threadGrid(Array(threads.dropFirst(12)))
            }
        }
    }

    private var displayThreads: [ThreadMetric] {
        if let threads = cpu?.threads, !threads.isEmpty { return threads }
        return (0..<24).map { index in
            ThreadMetric(threadId: index, ccd: index < 12 ? 0 : 1,
                         usagePct: index < 2 ? 2 : 0,
                         frequencyMhz: index < 2 ? 1800 : 0,
                         frequencyHz: nil,
                         isParked: index >= 2)
        }
    }

    private func threadGrid(_ threads: [ThreadMetric]) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 6), spacing: 6) {
            ForEach(threads) { thread in
                threadCell(thread)
            }
        }
    }

    private func threadCell(_ thread: ThreadMetric) -> some View {
        let parked = thread.isParked ?? true
        return VStack(spacing: 2) {
            Text("T\(thread.threadId)")
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundStyle(parked ? KixouTheme.muted : KixouTheme.accent)
            Text(parked ? "C6" : "\(Int(thread.usagePct ?? 0)) %")
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(parked ? KixouTheme.muted.opacity(0.65) : KixouTheme.text)
        }
        .frame(maxWidth: .infinity, minHeight: 44)
        .background(parked ? KixouTheme.backgroundLift : KixouTheme.accent.opacity(0.12),
                    in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(parked ? KixouTheme.stroke : KixouTheme.accent.opacity(0.28), lineWidth: 1)
        }
    }

    // MARK: - Watchdog

    private var watchdogCard: some View {
        let alert = api.telemetry.watchdogAlert ?? api.watchdog.activeAlert
        let level = (alert?.level ?? "normal").lowercased()
        return KixouCard(title: "Thermal protection",
                         badge: level == "critical" ? "Critical" : level == "warning" ? "Warning" : "Active",
                         badgeTone: level == "critical" ? .red : level == "warning" ? .orange : .green) {
            if let message = alert?.message {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 15, weight: .regular))
                        .foregroundStyle(level == "critical" ? KixouTheme.red : KixouTheme.orange)
                    Text(message)
                        .font(.system(size: 13))
                        .foregroundStyle(level == "critical" ? KixouTheme.red : KixouTheme.orange)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background((level == "critical" ? KixouTheme.red : KixouTheme.orange).opacity(0.10),
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            SliderRow(title: "Warning threshold",
                      valueLabel: "\(Int(warnTemp)) / \(Int(warnTemp + 2)) °C",
                      value: $warnTemp, range: 55...85, step: 1, tint: KixouTheme.orange)
            Hairline()
            SliderRow(title: "Critical clamp",
                      valueLabel: "\(Int(critTemp)) / \(Int(critTemp + 2)) °C",
                      value: $critTemp, range: 65...90, step: 1, tint: KixouTheme.orange)
            Hairline()
            SliderRow(title: "Emergency shutdown",
                      valueLabel: "\(Int(shutdownTemp)) / \(Int(shutdownTemp - 2)) °C",
                      value: $shutdownTemp, range: 75...95, step: 1, tint: KixouTheme.red)
            Hairline()
            ToggleRow(title: "Auto-kill runaway tasks",
                      subtitle: "Over 80% CPU for 30 s",
                      badge: autoKill ? "Enabled" : "Disabled",
                      badgeTone: autoKill ? .red : .neutral,
                      isOn: $autoKill, danger: true)
            HStack(spacing: 10) {
                ActionButton(title: "Save", icon: "checkmark") {
                    Task {
                        await api.saveWatchdog(warn: warnTemp, crit: critTemp, shutdown: shutdownTemp, autoKill: autoKill)
                        applyWatchdog()
                    }
                }
                ActionButton(title: "Clear log", icon: "trash", filled: false) {
                    Task { await api.clearWatchdogLog() }
                }
            }

            if api.watchdog.recentEvents.isEmpty {
                EmptyStateRow(text: "No thermal incident detected")
            } else {
                VStack(spacing: 8) {
                    ForEach(api.watchdog.recentEvents.prefix(8)) { event in
                        HStack(alignment: .top, spacing: 10) {
                            Text(event.formattedTime ?? Fmt.clock(event.timestamp))
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(KixouTheme.muted)
                            Text(event.message ?? event.type ?? "")
                                .font(.system(size: 12))
                                .foregroundStyle(KixouTheme.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .lineLimit(2)
                        }
                    }
                }
            }
        }
    }
}
