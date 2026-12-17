import SwiftUI

struct MoreView: View {
    @EnvironmentObject var api: KixouAPI
    @State private var showSettings = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: KixouSpace.section) {
                    ConsoleHeader(eyebrow: "WorkSlop · System",
                                  title: "More",
                                  subtitle: "Tools, settings and connection",
                                  trailing: AnyView(ConnectionStatusButton()))
                    appsEnergyCard
                    controlCard
                    insightsCard
                    systemCard
                    connectionCard
                    aboutCard
                }
                .padding(.horizontal, KixouTheme.gutter)
                .padding(.top, KixouSpace.xs)
                .padding(.bottom, KixouSpace.xxl)
            }
            .scrollIndicators(.hidden)
            .background(KixouBackground())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showSettings) {
                ConnectionSettingsView()
                    .environmentObject(api)
            }
            .task {
                await api.fetchPowerMeter()
                await api.fetchPowerTarget()
                await api.fetchLeanStatus()
                await api.fetchTweaks()
            }
        }
    }

    // MARK: - Apps & énergie

    private var appsEnergyCard: some View {
        KixouCard(title: "PC control") {
            VStack(spacing: 0) {
                NavigationLink {
                    AppsView()
                } label: {
                    KixouLinkRow(title: "Apps",
                                 subtitle: "CPU, RAM, GPU, VRAM and process manager",
                                 icon: "square.grid.2x2",
                                 badge: api.processes.isEmpty ? nil : "\(api.processes.count)",
                                 tone: .cyan)
                }
                .buttonStyle(KixouPressStyle())

                rowDivider

                NavigationLink {
                    EnergyView()
                } label: {
                    KixouLinkRow(title: "Energy",
                                 subtitle: "Eco score, history, tariff and savings",
                                 icon: "chart.bar.fill")
                }
                .buttonStyle(KixouPressStyle())
            }
        }
    }

    // MARK: - Mesures & énergie

    private var insightsCard: some View {
        KixouCard(title: "Measurement & energy") {
            VStack(spacing: 0) {
                NavigationLink {
                    PowerMeterView()
                } label: {
                    KixouLinkRow(title: "Smart plug",
                                 subtitle: api.powerMeter.isLive
                                    ? "\(Fmt.watts(api.powerMeter.watts, digits: 1)) measured at the wall"
                                    : "Measure the PC's real wall power",
                                 icon: "power",
                                 badge: api.powerMeter.isLive ? "MEASURED" : nil,
                                 tone: .green)
                }
                .buttonStyle(KixouPressStyle())

                rowDivider

                NavigationLink {
                    TargetPowerView()
                } label: {
                    KixouLinkRow(title: "Power target",
                                 subtitle: "Watt ceiling applied in steps",
                                 icon: "target",
                                 badge: api.powerTarget.enabled == true
                                    ? "\(Fmt.number(api.powerTarget.targetWatts, digits: 0)) W"
                                    : nil,
                                 tone: .cyan)
                }
                .buttonStyle(KixouPressStyle())

                rowDivider

                NavigationLink {
                    AppEnergyView()
                } label: {
                    KixouLinkRow(title: "Energy per app",
                                 subtitle: "Which apps cost the most Wh",
                                 icon: "chart.bar.fill")
                }
                .buttonStyle(KixouPressStyle())

                rowDivider

                NavigationLink {
                    ReportView()
                } label: {
                    KixouLinkRow(title: "Monthly report",
                                 subtitle: "kWh, cost, CO₂ and a shareable image",
                                 icon: "doc.text")
                }
                .buttonStyle(KixouPressStyle())

                rowDivider

                NavigationLink {
                    AuditView()
                } label: {
                    KixouLinkRow(title: "Audit log",
                                 subtitle: "Who changed which setting, before and after",
                                 icon: "list.bullet")
                }
                .buttonStyle(KixouPressStyle())
            }
        }
    }

    private var controlCard: some View {
        KixouCard(title: "Control") {
            VStack(spacing: 0) {
                NavigationLink {
                    NightView()
                } label: {
                    row(title: "Night mode",
                        subtitle: "Silence, screens and peripherals",
                        icon: "moon.stars",
                        badge: api.isNightActive ? "Active" : nil,
                        tone: api.isNightActive ? .cyan : .neutral)
                }
                .buttonStyle(KixouPressStyle())

                rowDivider

                NavigationLink {
                    ScreenView()
                } label: {
                    row(title: "Remote screen",
                        subtitle: "Capture, trackpad, keyboard and apps",
                        icon: "display",
                        badge: api.isConnected ? "Live" : nil,
                        tone: .green)
                }
                .buttonStyle(KixouPressStyle())

                rowDivider

                NavigationLink {
                    FilesView()
                } label: {
                    row(title: "Files",
                        subtitle: "Dropzone, sharing and clipboard",
                        icon: "folder")
                }
                .buttonStyle(KixouPressStyle())

                rowDivider

                NavigationLink {
                    LeanView()
                } label: {
                    row(title: "Lean 4",
                        subtitle: "Write and run Lean code on the PC",
                        icon: "chevron.left.forwardslash.chevron.right",
                        badge: api.leanStatusError == nil && api.leanStatus.isAvailable
                            ? api.leanStatus.version.map { "Lean \($0)" }
                            : nil,
                        tone: .cyan)
                }
                .buttonStyle(KixouPressStyle())

                rowDivider

                NavigationLink {
                    TweaksView()
                } label: {
                    row(title: "PC Tweaks",
                        subtitle: "Reversible Windows settings",
                        icon: "wrench.and.screwdriver",
                        badge: tweaksBadge,
                        tone: .cyan)
                }
                .buttonStyle(KixouPressStyle())
            }
        }
    }

    private var tweaksBadge: String? {
        let changed = api.tweaks?.changed ?? 0
        return changed > 0 ? "\(changed) changed" : nil
    }

    private var systemCard: some View {
        KixouCard(title: "System") {
            NavigationLink {
                SystemView()
            } label: {
                row(title: "System and settings",
                    subtitle: "Boot, processes, alerts and diagnostics",
                    icon: "gearshape")
            }
            .buttonStyle(KixouPressStyle())
        }
    }

    private var connectionCard: some View {
        KixouCard(title: "Connection", badge: api.isConnected ? "Online" : "Offline",
                  badgeTone: api.isConnected ? .green : .red) {
            Button {
                KixouHaptics.tap()
                showSettings = true
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "network")
                        .font(.system(size: 16, weight: .regular))
                        .foregroundStyle(KixouTheme.secondary)
                        .frame(width: 22)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Server and security")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(KixouTheme.text)
                        Text(api.baseURL)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(KixouTheme.muted)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(KixouTheme.muted)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(KixouPressStyle())

            Hairline()

            HStack(spacing: 8) {
                Image(systemName: api.useHTTPS ? "lock.fill" : "exclamationmark.triangle")
                    .font(.system(size: 11))
                    .foregroundStyle(api.useHTTPS ? KixouTheme.green : KixouTheme.orange)
                Text(api.useHTTPS ? "Encrypted transport (HTTPS)" : "HTTP transport: the token travels in clear text on the LAN.")
                    .font(.system(size: 11))
                    .foregroundStyle(api.useHTTPS ? KixouTheme.muted : KixouTheme.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var aboutCard: some View {
        KixouCard(title: "Application") {
            HStack {
                Text("Version")
                    .font(.system(size: 13))
                    .foregroundStyle(KixouTheme.secondary)
                Spacer()
                Text(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "2.3")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(KixouTheme.muted)
            }
            Text("WorkSlop Control Center · pilot the PC locally from iPhone and iPad.")
                .font(.system(size: 11))
                .foregroundStyle(KixouTheme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func row(title: String, subtitle: String, icon: String,
                     badge: String? = nil, tone: KixouTone = .neutral) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .regular))
                .foregroundStyle(KixouTheme.secondary)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(KixouTheme.text)
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(KixouTheme.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            if let badge {
                TechBadge(text: badge, tone: tone)
            }
            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(KixouTheme.muted.opacity(0.7))
        }
        .frame(minHeight: 46)
        .contentShape(Rectangle())
    }

    private var rowDivider: some View {
        Rectangle()
            .fill(KixouTheme.stroke)
            .frame(height: 1)
    }
}
