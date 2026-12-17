import SwiftUI

/// One-page monthly report: energy, cost, CO2, daily bars and the average wall
/// power per profile. The same page is rendered as a PNG on the PC, so the
/// phone can share it without rebuilding the layout.
struct ReportView: View {
    @EnvironmentObject var api: KixouAPI

    @State private var days = 30
    @State private var tariffText = ""
    @State private var co2Text = ""
    @State private var didLoad = false

    private var report: MonthlyReport? { api.monthlyReport }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: KixouSpace.section) {
                rangeCard
                kpiSection
                dailyCard
                profilesCard
                settingsCard
                ActionButton(title: "Share report image",
                             icon: "square.and.arrow.up",
                             tone: .cyan) {
                    Task { await api.downloadMonthlyReport(days: days) }
                }
            }
            .padding(.horizontal, KixouTheme.gutter)
            .padding(.top, KixouSpace.xs)
            .padding(.bottom, KixouSpace.xxl)
        }
        .scrollIndicators(.hidden)
        .background(KixouBackground())
        .navigationTitle("Monthly report")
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
        await api.fetchMonthlyReport(days: days)
        let loaded = api.monthlyReport
        tariffText = String(format: "%.4f", loaded?.tariffEurKwh ?? api.energyConfig.tariffEurKwh ?? 0.2516)
        co2Text = String(format: "%.0f", loaded?.co2GPerKwh ?? 56)
    }

    // MARK: - Range

    private var rangeCard: some View {
        KixouCard(title: "Period", icon: "calendar",
                  badge: "\(report?.samples ?? 0) samples",
                  badgeTone: .neutral) {
            Picker("Period", selection: $days) {
                Text("30 days").tag(30)
                Text("90 days").tag(90)
            }
            .pickerStyle(.segmented)
            .onChange(of: days) { value in
                Task { await api.fetchMonthlyReport(days: value) }
            }
        }
    }

    // MARK: - KPIs

    private var kpiSection: some View {
        VStack(alignment: .leading, spacing: KixouSpace.s) {
            ConsoleSectionHeader(title: "Summary", trailing: "baseline 115 W")
            LazyVGrid(columns: [GridItem(.flexible(), spacing: KixouSpace.s),
                                GridItem(.flexible(), spacing: KixouSpace.s)],
                      spacing: KixouSpace.s) {
                MetricTile(label: "Energy",
                           value: Fmt.number(report?.kwh, digits: 2),
                           unit: "kWh",
                           detail: "over the period")
                MetricTile(label: "Cost",
                           value: Fmt.number(report?.costEur, digits: 2),
                           unit: "€",
                           detail: "at the current rate")
                MetricTile(label: "CO₂",
                           value: Fmt.number(report?.co2Kg, digits: 2),
                           unit: "kg",
                           detail: "\(Fmt.number(report?.co2GPerKwh, digits: 0)) g/kWh",
                           tone: .green)
                MetricTile(label: "Average",
                           value: Fmt.number(report?.avgW, digits: 0),
                           unit: "W",
                           detail: "peak \(Fmt.number(report?.peakW, digits: 0)) W",
                           tone: .orange)
            }
        }
    }

    // MARK: - Daily bars

    private var dailyCard: some View {
        KixouCard(title: "kWh per day", icon: "chart.bar.fill") {
            let points = Array((report?.series ?? []).suffix(21))
            let peak = max(points.compactMap { $0.kwh }.max() ?? 0, 0.01)
            if points.isEmpty {
                EmptyStateRow(text: "No energy history for this period yet.")
            } else {
                HStack(alignment: .bottom, spacing: 3) {
                    ForEach(points) { point in
                        let value = point.kwh ?? 0
                        VStack(spacing: 0) {
                            Spacer(minLength: 0)
                            RoundedRectangle(cornerRadius: 2, style: .continuous)
                                .fill(value > 0 ? KixouTheme.accent : KixouTheme.cardRaised)
                                .frame(height: max(2, CGFloat(value / peak) * 110))
                        }
                        .frame(maxWidth: .infinity, alignment: .bottom)
                    }
                }
                .frame(height: 118, alignment: .bottom)

                HStack {
                    Text(points.first?.date ?? "")
                    Spacer()
                    Text(points.last?.date ?? "")
                }
                .font(.system(size: 9, design: .monospaced))
                .foregroundStyle(KixouTheme.muted)

                Text("Daily peak: \(Fmt.number(peak, digits: 2)) kWh")
                    .font(KixouType.note)
                    .foregroundStyle(KixouTheme.muted)
            }
        }
    }

    // MARK: - Profiles

    private var profilesCard: some View {
        KixouCard(title: "Average power per profile", icon: "bolt.horizontal") {
            let profiles = report?.profiles ?? []
            if profiles.isEmpty {
                EmptyStateRow(text: "No profile recorded for this period.")
            } else {
                VStack(spacing: KixouSpace.s) {
                    ForEach(profiles) { profile in
                        MetricRow(label: profile.title,
                                  value: "\(Fmt.number(profile.avgW, digits: 1)) W · \(profile.samples ?? 0) samples",
                                  tone: (profile.avgW ?? 0) < 115 ? .green : .orange)
                    }
                }
            }
            Text("Each 10 s sample is tagged with the active profile: the average is measured, not estimated.")
                .font(KixouType.note)
                .foregroundStyle(KixouTheme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Settings

    private var settingsCard: some View {
        KixouCard(title: "Tariff and CO₂", icon: "slider.horizontal.3") {
            VStack(alignment: .leading, spacing: KixouSpace.xs) {
                Text("kWh price (€)")
                    .font(KixouType.note)
                    .foregroundStyle(KixouTheme.muted)
                TextField("0.2516", text: $tariffText)
                    .keyboardType(.decimalPad)
                    .font(KixouType.mono(15))
                    .padding(.horizontal, KixouSpace.m)
                    .frame(minHeight: 46)
                    .background(KixouTheme.cardRaised,
                                in: RoundedRectangle(cornerRadius: KixouTheme.controlRadius, style: .continuous))
            }

            VStack(alignment: .leading, spacing: KixouSpace.xs) {
                Text("Carbon intensity (gCO₂/kWh)")
                    .font(KixouType.note)
                    .foregroundStyle(KixouTheme.muted)
                TextField("56", text: $co2Text)
                    .keyboardType(.numberPad)
                    .font(KixouType.mono(15))
                    .padding(.horizontal, KixouSpace.m)
                    .frame(minHeight: 46)
                    .background(KixouTheme.cardRaised,
                                in: RoundedRectangle(cornerRadius: KixouTheme.controlRadius, style: .continuous))
            }

            ActionButton(title: "Save", icon: "checkmark", tone: .cyan) {
                let tariff = Double(tariffText.replacingOccurrences(of: ",", with: ".")) ?? 0.2516
                let co2 = Double(co2Text.replacingOccurrences(of: ",", with: ".")) ?? 56
                Task {
                    await api.saveEnergySettings(tariff: tariff, co2GPerKwh: co2)
                    await loadAll()
                }
            }

            Text("56 gCO₂/kWh is the typical order of magnitude for the French grid. Adjust the value if your provider publishes an annual figure.")
                .font(KixouType.note)
                .foregroundStyle(KixouTheme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
