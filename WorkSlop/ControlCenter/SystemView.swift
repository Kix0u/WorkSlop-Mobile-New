import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct SystemView: View {
    @EnvironmentObject var api: KixouAPI

    @State private var rebootMode: String?
    @State private var showRebootConfirm = false
    @State private var showEmergencyConfirm = false
    @State private var shutdownMinutes = 5

    @State private var alertsEnabled = false
    @State private var telegramToken = ""
    @State private var telegramChat = ""
    @State private var discordWebhook = ""
    @State private var ntfyTopic = ""
    @State private var ntfyServer = "https://ntfy.sh"
    @State private var eventThermal = true
    @State private var eventIntruder = true
    @State private var eventHotspot = true
    @State private var eventClientJoin = false
    @State private var eventBoot = true

    @State private var showImport = false
    @State private var importText = ""
    @State private var didLoad = false
    @State private var processQuery = ""
    @State private var processSort = "cpu"
    @State private var showConfigImporter = false

    private let shutdownChoices = [0, 1, 5, 10, 15, 30, 60]

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                rebootCard
                sessionCard
                shutdownCard
                processesCard
                diagnosticsCard
                restoreCard
                alertsCard
                pushCard
                httpsCard
                configCard
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, 28)
        }
        .scrollIndicators(.hidden)
        .background(KixouBackground())
        .navigationTitle("System")
        .navigationBarTitleDisplayMode(.large)
        .refreshable { await loadAll() }
        .task {
            if !didLoad {
                didLoad = true
                await loadAll()
            }
        }
        .confirmationDialog(rebootTitle,
                            isPresented: $showRebootConfirm,
                            titleVisibility: .visible) {
            Button("Restart", role: .destructive) {
                if let mode = rebootMode {
                    Task { await api.reboot(mode: mode) }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The PC will restart immediately. The hotspot and server will come back up in the selected mode.")
        }
        .confirmationDialog("Shut down the PC now?",
                            isPresented: $showEmergencyConfirm,
                            titleVisibility: .visible) {
            Button("Shut down now", role: .destructive) {
                Task { await api.emergencyShutdown() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("shutdown /s /f /t 0 — no backup, no confirmation on the PC.")
        }
        .sheet(isPresented: $showImport) {
            importSheet
                .presentationDetents([.medium, .large])
        }
        .fileImporter(isPresented: $showConfigImporter,
                      allowedContentTypes: [.json]) { result in
            guard case .success(let url) = result else { return }
            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }
            guard let text = try? String(contentsOf: url, encoding: .utf8) else {
                api.showToast("Could not read the file", tone: .error)
                return
            }
            Task { await api.importConfig(jsonString: text) }
        }
    }

    /// Search and sort are local: the backend already returns the top processes.
    private var filteredProcesses: [ProcessItem] {
        let query = processQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let filtered = query.isEmpty
            ? api.processes
            : api.processes.filter { $0.name.localizedCaseInsensitiveContains(query) }
        switch processSort {
        case "memory":
            return filtered.sorted { ($0.memoryMb ?? 0) > ($1.memoryMb ?? 0) }
        case "name":
            return filtered.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        default:
            return filtered.sorted { ($0.cpuPercent ?? 0) > ($1.cpuPercent ?? 0) }
        }
    }

    private func loadAll() async {
        await api.fetchProcesses()
        await api.fetchAlerts()
        await api.fetchHttpsStatus()
        await api.fetchWatchdog()
        await api.fetchPushStatus()
        syncAlerts()
    }

    private func syncAlerts() {
        guard let config = api.alertsConfig else { return }
        alertsEnabled = config.enabled ?? false
        telegramChat = config.telegramChat ?? ""
        ntfyTopic = config.ntfyTopic ?? ""
        ntfyServer = config.ntfyServer ?? "https://ntfy.sh"
        telegramToken = ""
        discordWebhook = ""
        eventThermal = config.events?.thermal ?? true
        eventIntruder = config.events?.intruder ?? true
        eventHotspot = config.events?.hotspot ?? true
        eventClientJoin = config.events?.clientJoin ?? false
        eventBoot = config.events?.boot ?? true
    }

    private var rebootTitle: String {
        "Restart the PC in the stock profile?"
    }

    // MARK: - Reboot

    private var rebootCard: some View {
        KixouCard(title: "Restart", icon: "restart.circle", badge: "STOCK", badgeTone: .cyan) {
            rebootRow(mode: "STOCK_RESTORE", title: "Restart now",
                      subtitle: "Every boot starts in STOCK, service stays active", icon: "desktopcomputer", tone: .cyan)
        }
    }

    private func rebootRow(mode: String, title: String, subtitle: String,
                           icon: String, tone: KixouTone) -> some View {
        Button {
            rebootMode = mode
            showRebootConfirm = true
        } label: {
            HStack(spacing: 9) {
                Image(systemName: icon)
                    .font(.kixou(size: 14, weight: .semibold))
                    .foregroundStyle(tone.color)
                    .frame(width: 22)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(KixouTheme.text)
                    Text(subtitle)
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(KixouTheme.muted)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.kixou(size: 10, weight: .medium))
                    .foregroundStyle(KixouTheme.muted)
            }
            .padding(9)
            .background(RoundedRectangle(cornerRadius: 10).fill(KixouTheme.cardRaised))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Session

    private var sessionCard: some View {
        KixouCard(title: "Windows session", icon: "lock.display", badge: "POWER", badgeTone: .purple) {
            HStack(spacing: 8) {
                sessionButton("Sleep", icon: "moon.zzz.fill", tone: .cyan) {
                    Task { await api.sleep() }
                }
                sessionButton("Hibernate", icon: "snowflake", tone: .purple) {
                    Task { await api.hibernate() }
                }
                sessionButton("Lock", icon: "lock.fill", tone: .green) {
                    Task { await api.lockSession() }
                }
            }

            Button {
                showEmergencyConfirm = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "power.circle")
                        .font(.system(size: 15))
                    Text("Emergency shutdown")
                        .font(.system(size: 14, weight: .medium))
                }
                .foregroundStyle(KixouTheme.red)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(RoundedRectangle(cornerRadius: KixouTheme.controlRadius, style: .continuous)
                    .fill(KixouTheme.red.opacity(0.10)))
                .overlay(RoundedRectangle(cornerRadius: KixouTheme.controlRadius, style: .continuous)
                    .strokeBorder(KixouTheme.red.opacity(0.28), lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
    }

    private func sessionButton(_ title: String, icon: String,
                               tone: KixouTone, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.kixou(size: 16, weight: .semibold))
                Text(title)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 10).fill(tone.background))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(tone.color.opacity(0.3), lineWidth: 1))
            .foregroundStyle(tone.color)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Shutdown

    private var shutdownCard: some View {
        KixouCard(title: "Scheduled shutdown", icon: "timer", badge: "TIMER", badgeTone: .orange) {
            HStack(spacing: 6) {
                ForEach(shutdownChoices, id: \.self) { minutes in
                    shutdownButton(minutes)
                }
            }
            Text(shutdownMinutes == 0
                 ? "Immediate shutdown, no delay."
                 : "Shutdown in \(shutdownMinutes) minute(s) — can be cancelled at the last moment.")
                .font(.kixou(size: 9, weight: .medium, design: .rounded))
                .foregroundStyle(KixouTheme.muted)

            HStack(spacing: 8) {
                ActionButton(title: "Schedule shutdown", icon: "power", tone: .red) {
                    Task { await api.shutdown(timer: shutdownMinutes * 60) }
                }
                ActionButton(title: "Cancel", icon: "xmark.circle", tone: .neutral, filled: false) {
                    Task { await api.cancelShutdown() }
                }
            }
        }
    }

    private func shutdownButton(_ minutes: Int) -> some View {
        let active = shutdownMinutes == minutes
        return Button {
            shutdownMinutes = minutes
        } label: {
            Text(minutes == 0 ? "0" : "\(minutes)")
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 7)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .fill(active ? KixouTheme.orange : KixouTheme.cardRaised)
                )
                .foregroundStyle(active ? KixouTheme.onAccent : KixouTheme.muted)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Processes

    private var processesCard: some View {
        let processes = filteredProcesses
        return KixouCard(title: "Process manager", icon: "list.bullet.rectangle.portrait",
                  badge: "TOP \(min(processes.count, 15))", badgeTone: .cyan) {
            HStack(spacing: 8) {
                ActionButton(title: "Reduce bloat", icon: "scissors", tone: .orange, filled: false, compact: true) {
                    Task { await api.shedBloat() }
                }
                ActionButton(title: "Restore", icon: "arrow.uturn.backward", tone: .green, filled: false, compact: true) {
                    Task { await api.restoreBloat() }
                }
                ActionButton(title: "Refresh", icon: "arrow.clockwise", tone: .neutral, filled: false, compact: true) {
                    Task { await api.fetchProcesses() }
                }
            }

            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.kixou(size: 10, weight: .medium))
                        .foregroundStyle(KixouTheme.muted)
                    TextField("Search a process…", text: $processQuery)
                        .font(.kixou(size: 10.5, weight: .medium, design: .rounded))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 7)
                .background(RoundedRectangle(cornerRadius: 9).fill(KixouTheme.cardRaised))
                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(KixouTheme.stroke, lineWidth: 1))

                Picker("Sort", selection: $processSort) {
                    Text("CPU").tag("cpu")
                    Text("RAM").tag("memory")
                    Text("Name").tag("name")
                }
                .pickerStyle(.menu)
                .tint(KixouTheme.cyan)
            }

            if processes.isEmpty {
                EmptyStateRow(text: processQuery.isEmpty ? "No processes loaded."
                              : "No process matches \"\(processQuery)\".")
            } else {
                VStack(spacing: 5) {
                    ForEach(processes.prefix(15)) { proc in
                        HStack(spacing: 7) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(proc.name)
                                    .font(.system(size: 12.5, weight: .medium, design: .rounded))
                                    .foregroundStyle(KixouTheme.text)
                                    .lineLimit(1)
                                Text("PID \(proc.pid) · \(Fmt.number(proc.cpuPercent, digits: 1)) % · \(Fmt.number(proc.memoryMb, digits: 0)) MB")
                                    .font(.system(size: 10.5, weight: .regular, design: .monospaced))
                                    .foregroundStyle(KixouTheme.muted)
                            }
                            Spacer(minLength: 4)
                            Button {
                                Task { await api.killProcess(pid: proc.pid) }
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.kixou(size: 14, weight: .semibold))
                                    .foregroundStyle(KixouTheme.red)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
        }
    }

    // MARK: - Diagnostics

    private var diagnosticsCard: some View {
        let report = api.diagnostics
        let verdict = report?.verdict ?? "—"
        return KixouCard(title: "System diagnostics", icon: "stethoscope",
                         badge: verdict,
                         badgeTone: verdict == "PASSED" ? .green : verdict == "WARNING" ? .orange : verdict == "FAILED" ? .red : .neutral) {
            HStack(spacing: 8) {
                ActionButton(title: "Run tests", icon: "play.circle.fill", tone: .cyan) {
                    Task { await api.runDiagnostics() }
                }
                if let time = report?.formattedTime {
                    Text(time)
                        .font(.kixou(size: 8.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(KixouTheme.muted)
                }
            }

            if let report {
                MetricRow(label: "Administrator",
                          value: (report.isAdmin ?? false) ? "Yes" : "No",
                          tone: (report.isAdmin ?? false) ? .green : .orange)

                ForEach(report.suites.keys.sorted(), id: \.self) { key in
                    if let suite = report.suites[key] {
                        DisclosureGroup {
                            VStack(spacing: 4) {
                                ForEach(suite.details) { detail in
                                    HStack(alignment: .top, spacing: 6) {
                                        Circle()
                                            .fill(detailTone(detail.status).color)
                                            .frame(width: 5, height: 5)
                                            .padding(.top, 4)
                                        Text(detail.name)
                                            .font(.system(size: 11, weight: .regular, design: .rounded))
                                            .foregroundStyle(KixouTheme.text)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                        Text(detail.value ?? "")
                                            .font(.system(size: 10, weight: .regular, design: .monospaced))
                                            .foregroundStyle(KixouTheme.muted)
                                            .lineLimit(2)
                                            .multilineTextAlignment(.trailing)
                                    }
                                }
                            }
                            .padding(.top, 4)
                        } label: {
                            HStack(spacing: 6) {
                                Text(suite.title ?? key)
                                    .font(.kixou(size: 10.5, weight: .semibold, design: .rounded))
                                    .foregroundStyle(KixouTheme.text)
                                    .lineLimit(2)
                                Spacer()
                                TechBadge(text: suite.status ?? "—",
                                          tone: detailTone(suite.status))
                            }
                        }
                        .tint(KixouTheme.muted)
                    }
                }
            } else {
                EmptyStateRow(text: "Run the tests to check CPU, GPU, peripherals, boot and network.")
            }
        }
    }

    private func detailTone(_ status: String?) -> KixouTone {
        switch (status ?? "").uppercased() {
        case "OK", "PASSED": return .green
        case "WARNING": return .orange
        case "FAILED", "ERROR": return .red
        default: return .neutral
        }
    }

    // MARK: - Restore dry-run

    private var restoreCard: some View {
        KixouCard(title: "Emergency restore", icon: "arrow.counterclockwise.circle",
                  badge: (api.dryRun?.ok ?? false) ? "READY" : "CHECK",
                  badgeTone: (api.dryRun?.ok ?? false) ? .green : .neutral) {
            ActionButton(title: "Check recovery scripts", icon: "checkmark.shield.fill",
                         tone: .green, filled: false) {
                Task { await api.runRestoreDryRun() }
            }

            if let dryRun = api.dryRun {
                VStack(spacing: 5) {
                    ForEach(dryRun.checks) { check in
                        HStack(alignment: .top, spacing: 6) {
                            Image(systemName: check.ok ? "checkmark.circle.fill" : "xmark.circle.fill")
                                .font(.kixou(size: 10, weight: .medium))
                                .foregroundStyle(check.ok ? KixouTheme.green : KixouTheme.red)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(check.name)
                                    .font(.kixou(size: 9.5, weight: .semibold, design: .rounded))
                                    .foregroundStyle(KixouTheme.text)
                                if let detail = check.detail {
                                    Text(detail)
                                        .font(.kixou(size: 8.5, weight: .regular, design: .rounded))
                                        .foregroundStyle(KixouTheme.muted)
                                }
                            }
                            Spacer()
                        }
                    }
                }
            }
        }
    }

    // MARK: - Alerts

    private var alertsCard: some View {
        KixouCard(title: "Alerts & notifications", icon: "bell.badge.fill",
                  badge: alertsEnabled ? "ON" : "OFF",
                  badgeTone: alertsEnabled ? .green : .neutral) {
            ToggleRow(title: "Alerts enabled",
                      subtitle: "Thermal, intruder, hotspot and boot",
                      isOn: $alertsEnabled)

            alertField("Telegram token", text: $telegramToken, secure: true,
                       placeholder: "Leave empty to keep")
            alertField("Telegram chat ID", text: $telegramChat, secure: false,
                       placeholder: "123456789")
            alertField("Discord webhook", text: $discordWebhook, secure: true,
                       placeholder: "Leave empty to keep")
            alertField("ntfy topic", text: $ntfyTopic, secure: false,
                       placeholder: "workslop-alerts")
            alertField("ntfy server", text: $ntfyServer, secure: false,
                       placeholder: "https://ntfy.sh")

            SectionTitle(text: "Events")
            eventToggle("Thermal alert", isOn: $eventThermal)
            eventToggle("Wi-Fi intrusion", isOn: $eventIntruder)
            eventToggle("Hotspot down", isOn: $eventHotspot)
            eventToggle("New client", isOn: $eventClientJoin)
            eventToggle("Boot notification", isOn: $eventBoot)

            HStack(spacing: 8) {
                ActionButton(title: "Save", icon: "checkmark.circle.fill", tone: .cyan) {
                    Task {
                        await api.saveAlerts(
                            enabled: alertsEnabled,
                            token: telegramToken,
                            chat: telegramChat,
                            discord: discordWebhook,
                            ntfyTopic: ntfyTopic,
                            ntfyServer: ntfyServer,
                            events: [
                                "thermal": eventThermal,
                                "intruder": eventIntruder,
                                "hotspot": eventHotspot,
                                "client_join": eventClientJoin,
                                "boot": eventBoot
                            ]
                        )
                        telegramToken = ""
                        discordWebhook = ""
                        syncAlerts()
                    }
                }
                ActionButton(title: "Test", icon: "paperplane.fill", tone: .purple, filled: false) {
                    Task { await api.testAlerts() }
                }
            }

            if let push = api.alertsConfig?.push {
                MetricRow(label: "Web Push subscriptions",
                          value: "\(push.subscriptions ?? 0)",
                          tone: .purple)
            }
        }
    }

    private func alertField(_ label: String, text: Binding<String>,
                            secure: Bool, placeholder: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 12))
                .foregroundStyle(KixouTheme.secondary)
            Group {
                if secure {
                    SecureField(placeholder, text: text)
                } else {
                    TextField(placeholder, text: text)
                }
            }
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .font(.kixou(size: 10.5, weight: .medium, design: .monospaced))
            .padding(8)
            .background(RoundedRectangle(cornerRadius: 8).fill(KixouTheme.cardRaised))
        }
    }

    private func eventToggle(_ title: String, isOn: Binding<Bool>) -> some View {
        Toggle(title, isOn: isOn)
            .font(.kixou(size: 10.5, weight: .medium, design: .rounded))
            .tint(KixouTheme.cyan)
    }

    // MARK: - Native push (APNs)

    private var pushCard: some View {
        let status = api.apnsStatus
        return KixouCard(title: "APNs notifications", icon: "iphone.radiowaves.left.and.right",
                         badge: status.configured ? "APNs" : "NOT CONFIGURED",
                         badgeTone: status.configured ? .green : .orange) {
            MetricRow(label: "APNs server",
                      value: status.configured ? (status.environment ?? "—") : "Keys missing",
                      tone: status.configured ? .green : .orange,
                      monospaced: true)
            if let topic = status.topic, !topic.isEmpty {
                MetricRow(label: "Bundle", value: topic, tone: .neutral, monospaced: true)
            }
            MetricRow(label: "Registered devices",
                      value: "\(status.deviceCount)",
                      tone: status.deviceCount > 0 ? .green : .neutral)

            if !status.devices.isEmpty {
                VStack(spacing: 6) {
                    ForEach(status.devices.indices, id: \.self) { index in
                        let device = status.devices[index]
                        HStack(spacing: 8) {
                            Image(systemName: "iphone")
                                .font(.kixou(size: 11, weight: .medium))
                                .foregroundStyle(KixouTheme.muted)
                            Text("•••• \(device.tokenSuffix ?? "—")")
                                .font(.kixou(size: 10.5, weight: .medium, design: .monospaced))
                                .foregroundStyle(KixouTheme.secondary)
                            Spacer()
                            Text(device.environment ?? "—")
                                .font(.kixou(size: 9, weight: .medium, design: .rounded))
                                .foregroundStyle(KixouTheme.muted)
                        }
                    }
                }
            }

            Text(status.configured
                 ? "PC alerts arrive even when the app is in the background."
                 : "Add the KIXOU_APNS_* variables on the PC to enable remote notifications.")
                .font(.kixou(size: 9, weight: .regular, design: .rounded))
                .foregroundStyle(KixouTheme.muted)

            HStack(spacing: 8) {
                ActionButton(title: "Enable", icon: "bell.badge.fill", tone: .cyan) {
                    Task {
                        await api.enablePushNotifications()
                        await api.fetchPushStatus()
                    }
                }
                ActionButton(title: "Test", icon: "paperplane.fill", tone: .purple, filled: false) {
                    Task {
                        await api.sendPushTest()
                        await api.fetchPushStatus()
                    }
                }
            }
        }
    }

    // MARK: - HTTPS

    private var httpsCard: some View {
        let status = api.httpsStatus
        return KixouCard(title: "HTTPS & PWA", icon: "lock.shield.fill",
                         badge: (status?.enabled ?? false) ? "TLS" : "HTTP",
                         badgeTone: (status?.enabled ?? false) ? .green : .orange) {
            MetricRow(label: "HTTPS port", value: "\(status?.port ?? 8443)", tone: .neutral, monospaced: true)
            if let lan = status?.lanUrl, !lan.isEmpty {
                MetricRow(label: "LAN", value: lan, tone: .cyan, monospaced: true)
            }
            if let hotspot = status?.hotspotUrl, !hotspot.isEmpty {
                MetricRow(label: "Hotspot", value: hotspot, tone: .green, monospaced: true)
            }
            MetricRow(label: "mDNS", value: status?.mdnsUrl ?? "https://kixou.local:8443",
                      tone: .purple, monospaced: true)
            if let expires = status?.expires {
                MetricRow(label: "Expiry", value: expires, tone: .neutral, monospaced: true)
            }
            if let missing = status?.missingIps, !missing.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(KixouTheme.orange)
                    Text("Missing SANs: \(missing.joined(separator: ", "))")
                        .font(.kixou(size: 9, weight: .medium, design: .rounded))
                        .foregroundStyle(KixouTheme.orange)
                }
            }

            HStack(spacing: 8) {
                ActionButton(title: "Generate certificate", icon: "key.fill", tone: .cyan, filled: false) {
                    Task { await api.generateHTTPS() }
                }
                ActionButton(title: "Download CA", icon: "arrow.down.circle", tone: .purple, filled: false) {
                    Task { await api.downloadCA() }
                }
            }
        }
    }

    // MARK: - Config

    private var configCard: some View {
        KixouCard(title: "Configuration backup", icon: "externaldrive.badge.timemachine",
                  badge: "JSON", badgeTone: .purple) {
            HStack(spacing: 8) {
                ActionButton(title: "Export", icon: "square.and.arrow.up", tone: .cyan) {
                    Task { await api.exportConfig() }
                }
                ActionButton(title: "Import", icon: "square.and.arrow.down", tone: .purple, filled: false) {
                    importText = ""
                    showImport = true
                }
                ActionButton(title: "JSON file", icon: "doc.badge.plus", tone: .neutral, filled: false) {
                    showConfigImporter = true
                }
            }
            Text("The export contains every persistent setting: scenes, boot/wake profiles, limits, automations, alerts and known devices. Alert tokens are included: keep the file private.")
                .font(.kixou(size: 9, weight: .regular, design: .rounded))
                .foregroundStyle(KixouTheme.muted)
        }
    }

    private var importSheet: some View {
        NavigationStack {
            VStack(spacing: 10) {
                Text("Paste a JSON export")
                    .font(.kixou(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(KixouTheme.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                TextEditor(text: $importText)
                    .font(.kixou(size: 10, weight: .regular, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: 10).fill(KixouTheme.cardRaised))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(KixouTheme.stroke, lineWidth: 1))
                HStack(spacing: 8) {
                    ActionButton(title: "Paste", icon: "doc.on.clipboard", tone: .neutral, filled: false) {
                        if let text = UIPasteboard.general.string { importText = text }
                    }
                    ActionButton(title: "Import", icon: "checkmark.circle.fill", tone: .cyan) {
                        let text = importText
                        showImport = false
                        Task { await api.importConfig(jsonString: text) }
                    }
                }
            }
            .padding(16)
            .background(KixouBackground())
            .navigationTitle("Import config")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { showImport = false }
                }
            }
        }
    }
}
