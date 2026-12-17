import SwiftUI
import Foundation
import Charts

struct EnergyView: View {
    @EnvironmentObject var api: KixouAPI

    @State private var days = 1
    @State private var tariffText = ""
    @State private var didLoad = false

    private var summary: EnergySummary? { api.energySummary }
    private var series: [EnergyPoint] { summary?.series ?? [] }
    private var axisFormat: Date.FormatStyle {
        days == 1 ? .dateTime.hour().minute() : .dateTime.day().month()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: KixouSpace.section) {
                ConsoleHeader(eyebrow: "WorkSlop · Energy",
                              title: "Energy",
                              subtitle: "Consumption, cost and savings",
                              trailing: AnyView(ConnectionStatusButton()))
                scoreCard
                rangeCard
                chartCard
                totalsCard
                windowCard
                tariffCard
                savingsCard
                reportCard
            }
            .padding(.horizontal, KixouTheme.gutter)
            .padding(.top, KixouSpace.xs)
            .padding(.bottom, KixouSpace.xxl)
        }
        .scrollIndicators(.hidden)
        .background(KixouBackground())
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
        async let energy: Void = api.fetchEnergy(days: days)
        async let meter: Void = api.fetchPowerMeter()
        _ = await (energy, meter)
        tariffText = String(format: "%.4f", api.energyConfig.tariffEurKwh ?? 0.2516)
    }

    // MARK: - Mesure et rapport

    /// Says whether the figures come from a plug or from the CPU + GPU model,
    /// and gives a way to configure one without leaving the tab.
    private var sourceRow: some View {
        HStack(spacing: KixouSpace.s) {
            MeasurementBadge(source: api.telemetry.power?.source,
                             age: api.powerMeter.ageSeconds)
            Text(api.telemetry.power?.isMeasured == true ? "Smart plug" : "CPU + GPU + platform estimate")
                .font(KixouType.note)
                .foregroundStyle(KixouTheme.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            NavigationLink {
                PowerMeterView()
            } label: {
                Text("Configure")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(KixouTheme.accent)
            }
        }
    }

    private var reportCard: some View {
        KixouCard(title: "Monthly report", icon: "doc.text", badge: "30 days", badgeTone: .neutral) {
            Text("One page: kWh, cost, CO₂, daily bars and average power per profile.")
                .font(KixouType.note)
                .foregroundStyle(KixouTheme.muted)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: KixouSpace.s) {
                NavigationLink {
                    ReportView()
                } label: {
                    Text("Open")
                        .font(.system(size: 14, weight: .medium))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(KixouTheme.cardRaised,
                                    in: RoundedRectangle(cornerRadius: KixouTheme.controlRadius, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: KixouTheme.controlRadius, style: .continuous)
                                .strokeBorder(KixouTheme.stroke, lineWidth: 1)
                        }
                        .foregroundStyle(KixouTheme.text)
                }
                .buttonStyle(KixouPressStyle())

                ActionButton(title: "PNG", icon: "square.and.arrow.up", tone: .cyan, compact: true) {
                    Task { await api.downloadMonthlyReport() }
                }
                .frame(width: 108)
            }
        }
    }

    // MARK: - Score

    private var ecoScore: Int {
        guard let savings = api.savings,
              let saved = savings.savedW,
              let baseline = savings.baselineW,
              baseline > 0 else { return 0 }
        return max(0, min(100, Int((saved / baseline) * 100)))
    }

    private var scoreCard: some View {
        let score = ecoScore
        let tone: KixouTone = score >= 60 ? .green : score >= 30 ? .yellow : .orange
        let day = api.savings?.savedEurDay ?? 0
        return KixouCard(title: "Eco score") {
            HStack(spacing: 18) {
                ScoreRing(score: score, size: 116, tint: tone.color)

                VStack(alignment: .leading, spacing: 5) {
                    Text(score >= 60 ? "Very efficient" : score >= 30 ? "Moderate savings" : "Close to stock")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(tone.color)
                    Text("\(Fmt.number(api.savings?.savedW, digits: 0)) W saved against a \(Fmt.number(api.savings?.baselineW, digits: 0)) W baseline.")
                        .font(.system(size: 12))
                        .foregroundStyle(KixouTheme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("The score compares live consumption with the stock PC.")
                        .font(.system(size: 10))
                        .foregroundStyle(KixouTheme.muted.opacity(0.8))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            Hairline()

            HStack(spacing: 12) {
                projection(label: "Day", value: day)
                projection(label: "Month", value: day * 30)
                projection(label: "Year", value: day * 365)
            }

            Hairline()
            sourceRow

            Text("Linear projection at the current tariff. Real savings depend on profiles and usage time.")
                .font(.system(size: 10))
                .foregroundStyle(KixouTheme.muted)
        }
    }

    private func projection(label: String, value: Double) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label.uppercased())
                .font(.system(size: 9, weight: .semibold))
                .tracking(1.0)
                .foregroundStyle(KixouTheme.muted)
            Text(Fmt.eur(value, digits: 2))
                .font(.system(size: 16, weight: .medium, design: .monospaced))
                .foregroundStyle(KixouTheme.green)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Range

    private var rangeCard: some View {
        KixouCard(title: "History") {
            Picker("Period", selection: $days) {
                Text("24 hours").tag(1)
                Text("7 days").tag(7)
            }
            .pickerStyle(.segmented)
            .onChange(of: days) { value in
                Task { await api.fetchEnergy(days: value) }
            }

            HStack(alignment: .top, spacing: 16) {
                figure(label: "Energy",
                       value: Fmt.number(summary?.window?.kwh, digits: 2),
                       unit: "kWh",
                       detail: "Over the period")
                Rectangle()
                    .fill(KixouTheme.stroke)
                    .frame(width: 1, height: 52)
                figure(label: "Cost",
                       value: Fmt.number(summary?.window?.costEur, digits: 2),
                       unit: "€",
                       detail: "At the current tariff")
            }

            ActionButton(title: "Export CSV (7 days)", icon: "square.and.arrow.up", filled: false) {
                Task { await api.downloadEnergyCSV(days: 7) }
            }
        }
    }

    private func figure(label: String, value: String, unit: String?, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label.uppercased())
                .font(.system(size: 9, weight: .semibold))
                .tracking(1.0)
                .foregroundStyle(KixouTheme.muted)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value)
                    .font(.system(size: 24, weight: .medium, design: .monospaced))
                    .foregroundStyle(KixouTheme.text)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if let unit {
                    Text(unit)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(KixouTheme.muted)
                }
            }
            Text(detail)
                .font(.system(size: 11))
                .foregroundStyle(KixouTheme.muted)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Chart

    private var chartCard: some View {
        KixouCard(title: "Average power") {
            if series.isEmpty {
                EmptyStateRow(text: "No data yet. The collector samples every 10 s.")
            } else {
                if let average = summary?.window?.avgW {
                    HStack(spacing: 6) {
                        Rectangle()
                            .fill(KixouTheme.strokeStrong)
                            .frame(width: 14, height: 1)
                        Text("average \(Fmt.number(average, digits: 0)) W")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(KixouTheme.muted)
                    }
                }

                Chart {
                    ForEach(series) { point in
                        AreaMark(
                            x: .value("Time", point.date),
                            y: .value("Watts", point.avgW ?? 0)
                        )
                        .foregroundStyle(
                            LinearGradient(colors: [KixouTheme.accent.opacity(0.18), KixouTheme.accent.opacity(0)],
                                           startPoint: .top, endPoint: .bottom)
                        )
                        .interpolationMethod(.catmullRom)

                        LineMark(
                            x: .value("Time", point.date),
                            y: .value("Watts", point.avgW ?? 0)
                        )
                        .foregroundStyle(KixouTheme.accent)
                        .lineStyle(StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                        .interpolationMethod(.catmullRom)
                    }

                    if let average = summary?.window?.avgW {
                        RuleMark(y: .value("Average", average))
                            .foregroundStyle(KixouTheme.strokeStrong)
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    }
                }
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                        AxisValueLabel(format: axisFormat)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(KixouTheme.muted)
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { _ in
                        AxisGridLine().foregroundStyle(KixouTheme.stroke)
                        AxisValueLabel()
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(KixouTheme.muted)
                    }
                }
                .frame(height: 200)
            }
        }
    }

    // MARK: - Totals

    private var totalsCard: some View {
        KixouCard(title: "Today and this week") {
            HStack(alignment: .top, spacing: 16) {
                totalsColumn(title: "Today", totals: summary?.today)
                Rectangle()
                    .fill(KixouTheme.stroke)
                    .frame(width: 1, height: 74)
                totalsColumn(title: "Last 7 days", totals: summary?.week)
            }
        }
    }

    private func totalsColumn(title: String, totals: EnergyTotals?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title.uppercased())
                .font(.system(size: 9, weight: .semibold))
                .tracking(1.0)
                .foregroundStyle(KixouTheme.muted)
            Text(Fmt.kwh(totals?.kwh, digits: 2))
                .font(.system(size: 22, weight: .medium, design: .monospaced))
                .foregroundStyle(KixouTheme.text)
                .monospacedDigit()
                .minimumScaleFactor(0.7)
                .lineLimit(1)
            Text(Fmt.eur(totals?.costEur, digits: 2))
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(KixouTheme.muted)
            Text("Avg \(Fmt.number(totals?.avgW, digits: 0)) W · Peak \(Fmt.number(totals?.peakW, digits: 0)) W")
                .font(.system(size: 11))
                .foregroundStyle(KixouTheme.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var windowCard: some View {
        KixouCard(title: "Analyzed window") {
            VStack(spacing: 10) {
                MetricRow(label: "Average", value: Fmt.watts(summary?.window?.avgW, digits: 0))
                MetricRow(label: "Peak", value: Fmt.watts(summary?.window?.peakW, digits: 0))
                MetricRow(label: "Samples (10 s)",
                          value: "\(summary?.window?.samples ?? 0)")
            }
        }
    }

    // MARK: - Tariff

    private var tariffCard: some View {
        KixouCard(title: "Electricity tariff") {
            HStack(spacing: 12) {
                TextField("0.2516", text: $tariffText)
                    .keyboardType(.decimalPad)
                    .font(.system(size: 15, design: .monospaced))
                    .padding(.horizontal, 12)
                    .frame(minHeight: 46)
                    .background(KixouTheme.cardRaised,
                                in: RoundedRectangle(cornerRadius: KixouTheme.controlRadius, style: .continuous))
                ActionButton(title: "Save", compact: true) {
                    let value = Double(tariffText.replacingOccurrences(of: ",", with: ".")) ?? 0.2516
                    Task { await api.saveEnergyTariff(value) }
                }
                .frame(width: 128)
            }
            Text("The tariff converts kWh into euros on the cost cards and in the CSV.")
                .font(.system(size: 11))
                .foregroundStyle(KixouTheme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Savings

    private var savingsCard: some View {
        let savings = api.savings
        return KixouCard(title: "Savings vs 115 W stock") {
            VStack(spacing: 10) {
                MetricRow(label: "Instant saving",
                          value: Fmt.watts(savings?.savedW, digits: 0), tone: .green)
                MetricRow(label: "Current", value: Fmt.watts(savings?.currentW, digits: 0))
                MetricRow(label: "Per day",
                          value: "\(Fmt.kwh(savings?.savedKwhDay, digits: 2)) · \(Fmt.eur(savings?.savedEurDay, digits: 2))")
                MetricRow(label: "Per month",
                          value: Fmt.eur(savings?.savedEurMonth, digits: 2), tone: .green)
                MetricRow(label: "Cumulative",
                          value: "\(Fmt.number(savings?.lifetimeWhSaved, digits: 1)) Wh", tone: .green)
                MetricRow(label: "Baseline", value: Fmt.watts(savings?.baselineW, digits: 0))
            }
        }
    }
}
