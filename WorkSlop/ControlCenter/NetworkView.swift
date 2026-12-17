import SwiftUI
import UIKit

struct NetworkView: View {
    @EnvironmentObject var api: KixouAPI

    @State private var ssid = ""
    @State private var passphrase = ""
    @State private var band = "5ghz"
    @State private var autoStart = true
    @State private var newMac = ""
    @State private var pingTarget = "1.1.1.1"
    @State private var pendingMode: String?
    @State private var showForceMode = false
    @State private var hotspotShare: HotspotShare?
    @State private var didLoad = false

    private var mode: String { api.networkEndpoints.mode ?? "LAN_HOTSPOT" }
    private var category: String { api.networkEndpoints.category ?? "Private" }
    private var hotspotOnline: Bool {
        let status = (api.hotspotInfo.status ?? api.hotspotInfo.state ?? "").uppercased()
        return status.contains("ACTIVE") || status.contains("ON") || status.contains("START")
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: KixouSpace.section) {
                    ConsoleHeader(eyebrow: "WorkSlop · Network",
                                  title: "Network",
                                  subtitle: "Hotspot, LAN, Wake-on-LAN and QoS",
                                  trailing: AnyView(ConnectionStatusButton()))
                    modeCard
                    wakeCard
                    hotspotCard
                    hotspotConfigCard
                    securityCard
                    whitelistCard
                    qosCard
                    speedCard
                    toolsCard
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
            .confirmationDialog("Turn off the hotspot?",
                                isPresented: $showForceMode,
                                titleVisibility: .visible) {
                Button("Force LAN-only mode", role: .destructive) {
                    if let target = pendingMode {
                        Task { _ = await api.setNetworkMode(target, force: true) }
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("You are connected through the PC Wi-Fi hotspot. Forcing this mode will cut the current connection to this iPhone.")
            }
            .sheet(item: $hotspotShare) { info in
                HotspotShareSheet(info: info)
            }
        }
    }

    private func loadAll() async {
        await api.fetchNetworkEndpoints()
        await api.fetchHotspotInfo()
        await api.fetchHotspotEvents()
        await api.fetchWhitelist()
        await api.fetchQos()
        await api.fetchWifiSecurity()
        ssid = api.hotspotInfo.ssid ?? ssid
        band = bandValue(api.hotspotInfo.band)
    }

    private func bandValue(_ label: String?) -> String {
        let value = (label ?? "").lowercased()
        if value.contains("2.4") || value.contains("2,4") { return "2.4ghz" }
        if value.contains("5") { return "5ghz" }
        return band
    }

    private func attemptMode(_ target: String) {
        Task {
            if let result = await api.setNetworkMode(target) {
                if result.code == "CONNECTED_VIA_HOTSPOT" {
                    pendingMode = target
                    showForceMode = true
                }
            }
        }
    }

    // MARK: - Mode

    private var modeCard: some View {
        KixouCard(title: "Dual network",
                  badge: mode == "LAN_ONLY" ? "LAN only" : "LAN + hotspot",
                  badgeTone: mode == "LAN_ONLY" ? .neutral : .green) {
            HStack(spacing: 12) {
                modeButton(title: "LAN + hotspot", subtitle: "Bbox and Wi-Fi 6",
                           target: "LAN_HOTSPOT", active: mode != "LAN_ONLY")
                modeButton(title: "LAN only", subtitle: "Hotspot radio off",
                           target: "LAN_ONLY", active: mode == "LAN_ONLY")
            }

            Divider().overlay(KixouTheme.stroke)

            VStack(spacing: 12) {
                MetricRow(label: "Network category",
                          value: category,
                          tone: category == "Private" ? .green : .orange)
                HStack(spacing: 12) {
                    ActionButton(title: "Private", icon: "lock.shield",
                                 filled: category == "Private", compact: true) {
                        Task { await api.setNetworkCategory(private: true) }
                    }
                    ActionButton(title: "Public", icon: "globe",
                                 filled: category != "Private", compact: true) {
                        Task { await api.setNetworkCategory(private: false) }
                    }
                }
            }
        }
    }

    // MARK: - Remote wake

    private var wakeCard: some View {
        KixouCard(title: "Remote wake",
                  icon: "power",
                  badge: api.wakeInProgress ? "IN PROGRESS" : nil,
                  badgeTone: api.wakeInProgress ? .orange : .neutral) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 12) {
                    Text("Boot profile")
                        .font(.system(size: 13))
                        .foregroundStyle(KixouTheme.secondary)
                    Spacer(minLength: 8)
                    Picker("Boot profile", selection: $api.bootProfile) {
                        ForEach(BootProfile.allCases) { choice in
                            Text(choice.title).tag(choice.rawValue)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .tint(KixouTheme.accent)
                }
                Text(api.bootProfileChoice.detail)
                    .font(.system(size: 11))
                    .foregroundStyle(KixouTheme.muted)

                Divider().overlay(KixouTheme.stroke)

                HStack(spacing: 12) {
                    Text("Wake profile")
                        .font(.system(size: 13))
                        .foregroundStyle(KixouTheme.secondary)
                    Spacer(minLength: 8)
                    Picker("Wake profile", selection: $api.wakeProfile) {
                        ForEach(WakeProfile.allCases) { choice in
                            Text(choice.title).tag(choice.rawValue)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .tint(KixouTheme.accent)
                }
                Text(api.wakeProfileChoice.detail)
                    .font(.system(size: 11))
                    .foregroundStyle(KixouTheme.muted)
            }

            if let progress = api.wakeProgress {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.mini).tint(KixouTheme.orange)
                    Text(progress)
                        .font(.system(size: 12))
                        .foregroundStyle(KixouTheme.orange)
                }
            }

            Divider().overlay(KixouTheme.stroke)

            VStack(spacing: 12) {
                endpointRow("LAN", api.networkEndpoints.lanUrl ?? api.networkEndpoints.lanIp ?? "--")
                endpointRow("Hotspot", api.networkEndpoints.hotspotUrl ?? api.networkEndpoints.hotspotIp ?? "--")
                endpointRow("mDNS", api.networkEndpoints.mdnsUrl ?? "http://kixou.local:8080")
                endpointRow("Ethernet MAC", api.wolMac.isEmpty ? (api.networkEndpoints.mac ?? "--") : api.wolMac)
                endpointRow("WOL broadcast", api.wolBroadcast)
            }

            ActionButton(title: "Wake PC (powered off)", icon: "power", filled: true) {
                Task { await api.wakePC() }
            }
            .disabled(!api.canWakePC || api.wakeInProgress)

            ActionButton(title: "Re-arm Wake-on-LAN", icon: "powerplug", filled: false) {
                Task { await api.enableWOL() }
            }
        }
    }

    private func modeButton(title: String, subtitle: String, target: String, active: Bool) -> some View {
        Button {
            attemptMode(target)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(active ? KixouTheme.text : KixouTheme.secondary)
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(KixouTheme.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .frame(minHeight: 52)
            .background(active ? KixouTheme.cardRaised : Color.clear,
                        in: RoundedRectangle(cornerRadius: KixouTheme.controlRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: KixouTheme.controlRadius, style: .continuous)
                    .strokeBorder(active ? KixouTheme.accent.opacity(0.35) : KixouTheme.stroke, lineWidth: 1)
            }
        }
        .buttonStyle(KixouPressStyle())
    }

    private func endpointRow(_ label: String, _ value: String) -> some View {
        HStack(spacing: 12) {
            Text(label)
                .font(.system(size: 12))
                .foregroundStyle(KixouTheme.secondary)
                .frame(width: 92, alignment: .leading)
            Text(value)
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(KixouTheme.text)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 0)
            Button {
                UIPasteboard.general.string = value
                api.showToast("Copied: \(value)", tone: .info)
            } label: {
                Image(systemName: "doc.on.doc")
                    .font(.system(size: 13))
                    .foregroundStyle(KixouTheme.muted)
                    .frame(width: 32, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Copy \(label)")
        }
        .frame(minHeight: 32)
    }

    // MARK: - Hotspot

    private var hotspotCard: some View {
        KixouCard(title: "Wi-Fi 6 hotspot",
                  badge: hotspotOnline ? "Online" : "Offline",
                  badgeTone: hotspotOnline ? .green : .red) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(api.hotspotInfo.ssid ?? "Bbox-XXXXXXXX")
                        .font(.system(size: 15, weight: .medium, design: .monospaced))
                        .foregroundStyle(KixouTheme.text)
                    Text("Band \(api.hotspotInfo.band ?? "5 GHz") · \(api.hotspotInfo.clientCount ?? api.hotspotInfo.clients.count) client(s)")
                        .font(.system(size: 12))
                        .foregroundStyle(KixouTheme.muted)
                }
                Spacer(minLength: 8)
            }

            HStack(spacing: 12) {
                ActionButton(title: "Start", icon: "play", filled: !hotspotOnline, compact: true) {
                    Task { await api.hotspotAction("start") }
                }
                ActionButton(title: "Restart", icon: "arrow.clockwise", filled: false, compact: true) {
                    Task { await api.hotspotAction("restart") }
                }
                ActionButton(title: "Stop", icon: "stop", filled: false, compact: true) {
                    Task { await api.hotspotAction("stop") }
                }
            }

            ActionButton(title: "Share Wi-Fi", icon: "qrcode", filled: false) {
                Task { hotspotShare = await api.fetchHotspotShare() }
            }

            ToggleRow(title: "Auto-start",
                      subtitle: "Starts the hotspot when Windows boots",
                      isOn: $autoStart)
                .onChange(of: autoStart) { value in
                    Task { await api.setHotspotAutostart(value) }
                }

            Divider().overlay(KixouTheme.stroke)

            if api.hotspotInfo.clients.isEmpty {
                EmptyStateRow(text: "No clients connected to the hotspot")
            } else {
                VStack(spacing: 12) {
                    ForEach(api.hotspotInfo.clients) { client in
                        HStack(spacing: 12) {
                            Image(systemName: "iphone")
                                .font(.system(size: 15))
                                .foregroundStyle(KixouTheme.muted)
                                .frame(width: 20)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(client.hostname ?? client.ip ?? "Client")
                                    .font(.system(size: 14))
                                    .foregroundStyle(KixouTheme.text)
                                Text("\(client.ip ?? "--") · \(client.mac ?? "--")")
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(KixouTheme.muted)
                            }
                            Spacer(minLength: 4)
                            TechBadge(text: client.type ?? "DHCP", tone: .neutral)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Hotspot config

    private var hotspotConfigCard: some View {
        KixouCard(title: "Hotspot configuration") {
            VStack(alignment: .leading, spacing: 6) {
                Text("SSID")
                    .font(.system(size: 12))
                    .foregroundStyle(KixouTheme.secondary)
                TextField("Bbox-XXXXXXXX", text: $ssid)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.system(size: 15, design: .monospaced))
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .background(KixouTheme.cardRaised,
                                in: RoundedRectangle(cornerRadius: KixouTheme.controlRadius, style: .continuous))
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Password")
                    .font(.system(size: 12))
                    .foregroundStyle(KixouTheme.secondary)
                SecureField("Leave empty to keep current", text: $passphrase)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.system(size: 15, design: .monospaced))
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .background(KixouTheme.cardRaised,
                                in: RoundedRectangle(cornerRadius: KixouTheme.controlRadius, style: .continuous))
            }

            Picker("Band", selection: $band) {
                Text("5 GHz").tag("5ghz")
                Text("2.4 GHz").tag("2.4ghz")
                Text("Auto").tag("auto")
            }
            .pickerStyle(.segmented)

            HStack(spacing: 12) {
                ActionButton(title: "Apply", icon: "checkmark") {
                    Task {
                        await api.configureHotspot(ssid: ssid, passphrase: passphrase, band: band)
                        passphrase = ""
                    }
                }
                ActionButton(title: "Bbox SSID", filled: false) {
                    Task { await api.generateBbox(band: band) }
                }
            }

            if let bbox = api.generatedBbox {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Generated Bbox SSID")
                            .font(.system(size: 12))
                            .foregroundStyle(KixouTheme.secondary)
                        Spacer()
                        if let ssid = bbox.ssid {
                            Button {
                                UIPasteboard.general.string = ssid
                                api.showToast("SSID copied", tone: .info)
                            } label: {
                                Image(systemName: "doc.on.doc")
                                    .font(.system(size: 13))
                                    .foregroundStyle(KixouTheme.muted)
                                    .frame(width: 32, height: 32)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Text(bbox.ssid ?? "—")
                        .font(.system(size: 14, weight: .medium, design: .monospaced))
                        .foregroundStyle(KixouTheme.text)
                    if let passphrase = bbox.passphrase, !passphrase.isEmpty {
                        HStack(spacing: 8) {
                            Text(passphrase)
                                .font(.system(size: 14, design: .monospaced))
                                .foregroundStyle(KixouTheme.accent)
                                .textSelection(.enabled)
                            Spacer()
                            Button {
                                UIPasteboard.general.string = passphrase
                                api.showToast("Password copied", tone: .info)
                            } label: {
                                Image(systemName: "doc.on.doc")
                                    .font(.system(size: 13))
                                    .foregroundStyle(KixouTheme.muted)
                                    .frame(width: 32, height: 32)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(KixouTheme.backgroundLift,
                            in: RoundedRectangle(cornerRadius: KixouTheme.controlRadius, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: KixouTheme.controlRadius, style: .continuous)
                        .strokeBorder(KixouTheme.stroke, lineWidth: 1)
                }
            }

            Text("The spoofed Bbox SSID lets already-paired devices reconnect automatically.")
                .font(.system(size: 12))
                .foregroundStyle(KixouTheme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Security

    private var securityCard: some View {
        let overview = api.wifiSecurity
        return KixouCard(title: "Wi-Fi security",
                         badge: (overview.hasIntruderAlert ?? false) ? "Intrusion" : "Secure",
                         badgeTone: (overview.hasIntruderAlert ?? false) ? .red : .green) {
            if let message = overview.alertMessage {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.shield")
                        .font(.system(size: 15))
                        .foregroundStyle(KixouTheme.red)
                    Text(message)
                        .font(.system(size: 13))
                        .foregroundStyle(KixouTheme.red)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(KixouTheme.red.opacity(0.10),
                            in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }

            HStack(spacing: 12) {
                statTile("Active", "\(overview.clientCount ?? 0)")
                statTile("Unknown", "\(overview.unknownCount ?? 0)")
                statTile("Blocked", "\(overview.blockedCount ?? 0)")
            }

            ToggleRow(title: "Strict MAC allow list",
                      subtitle: "Blocks every unapproved device",
                      badge: (overview.strictWhitelistMode ?? false) ? "On" : "Off",
                      badgeTone: (overview.strictWhitelistMode ?? false) ? .green : .neutral,
                      isOn: Binding(
                        get: { api.wifiSecurity.strictWhitelistMode ?? false },
                        set: { value in Task { await api.setStrictWhitelist(value) } }
                      ))

            ActionButton(title: "Scan network (ARP)", icon: "antenna.radiowaves.left.and.right", filled: false) {
                Task { await api.scanWifi() }
            }

            if overview.activeClients.isEmpty {
                EmptyStateRow(text: "No devices found on 192.168.137.0/24")
            } else {
                Divider().overlay(KixouTheme.stroke)
                VStack(spacing: 14) {
                    ForEach(overview.activeClients) { client in
                        wifiRow(client)
                    }
                }
            }

            if !overview.allKnownDevices.isEmpty {
                Divider().overlay(KixouTheme.stroke)
                SectionTitle(text: "Known devices")
                VStack(spacing: 10) {
                    ForEach(overview.allKnownDevices) { device in
                        HStack(spacing: 8) {
                            Circle()
                                .fill((device.status ?? "").uppercased() == "BLOCKED" ? KixouTheme.red : KixouTheme.green)
                                .frame(width: 5, height: 5)
                            Text(device.name ?? device.mac ?? "Device")
                                .font(.system(size: 13))
                                .foregroundStyle(KixouTheme.text)
                                .lineLimit(1)
                            Spacer()
                            TechBadge(text: (device.status ?? "TRUSTED").capitalized,
                                      tone: (device.status ?? "").uppercased() == "BLOCKED" ? .red : .green)
                        }
                    }
                }
            }
        }
    }

    private func wifiRow(_ client: WifiClient) -> some View {
        let status = (client.status ?? "").uppercased()
        return HStack(spacing: 12) {
            Image(systemName: status == "BLOCKED" ? "xmark.circle" : "wifi")
                .font(.system(size: 15))
                .foregroundStyle(status == "BLOCKED" ? KixouTheme.red : KixouTheme.muted)
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 2) {
                Text(client.name ?? client.ip ?? "Device")
                    .font(.system(size: 14))
                    .foregroundStyle(KixouTheme.text)
                Text("\(client.ip ?? "--") · \(client.vendor ?? "Unknown vendor")")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(KixouTheme.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            if status == "BLOCKED" {
                MiniButton(title: "Unblock", icon: "lock.open") {
                    Task { await api.unblockWifi(client) }
                }
            } else if status == "UNKNOWN" {
                MiniButton(title: "Approve", icon: "checkmark") {
                    Task { await api.trustWifi(client) }
                }
                MiniButton(title: "Block", icon: "hand.raised") {
                    Task { await api.blockWifi(client) }
                }
            } else {
                TechBadge(text: "Approved", tone: .green)
            }
        }
    }

    private func statTile(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.system(size: 20, weight: .medium, design: .monospaced))
                .foregroundStyle(KixouTheme.text)
                .monospacedDigit()
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(KixouTheme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(KixouTheme.backgroundLift,
                    in: RoundedRectangle(cornerRadius: KixouTheme.controlRadius, style: .continuous))
    }

    // MARK: - Whitelist

    private var whitelistCard: some View {
        KixouCard(title: "Hotspot allow list",
                  badge: "\(api.whitelist.count) address(es)",
                  badgeTone: .neutral) {
            if api.whitelist.isEmpty {
                EmptyStateRow(text: "No authorized MAC addresses")
            } else {
                VStack(spacing: 8) {
                    ForEach(api.whitelist, id: \.self) { mac in
                        HStack(spacing: 8) {
                            Text(mac)
                                .font(.system(size: 13, design: .monospaced))
                                .foregroundStyle(KixouTheme.text)
                            Spacer()
                            Button {
                                var list = api.whitelist
                                list.removeAll { $0 == mac }
                                Task { await api.saveWhitelist(list) }
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 13))
                                    .foregroundStyle(KixouTheme.red)
                                    .frame(width: 32, height: 32)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Remove \(mac)")
                        }
                        .frame(minHeight: 32)
                    }
                }
            }

            HStack(spacing: 12) {
                TextField("AA:BB:CC:DD:EE:FF", text: $newMac)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .font(.system(size: 14, design: .monospaced))
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .background(KixouTheme.cardRaised,
                                in: RoundedRectangle(cornerRadius: KixouTheme.controlRadius, style: .continuous))
                Button {
                    let value = newMac.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                    guard !value.isEmpty else { return }
                    var list = api.whitelist
                    if !list.contains(value) { list.append(value) }
                    newMac = ""
                    Task { await api.saveWhitelist(list) }
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(KixouTheme.onAccent)
                        .frame(width: 44, height: 44)
                        .background(KixouTheme.accent,
                                    in: RoundedRectangle(cornerRadius: KixouTheme.controlRadius, style: .continuous))
                }
                .buttonStyle(KixouPressStyle())
                .accessibilityLabel("Add address")
            }
        }
    }

    // MARK: - QoS

    private var qosCard: some View {
        let status = api.qos
        return KixouCard(title: "QoS & priority",
                         badge: (status.qosEnabled ?? false) ? "iPhone priority" : "Standard",
                         badgeTone: (status.qosEnabled ?? false) ? .green : .neutral) {
            HStack(spacing: 12) {
                statTile("Hotspot", Fmt.number(status.hotspotMbps, digits: 1))
                statTile("PC", Fmt.number(status.pcTotalMbps, digits: 1))
                statTile("WAN", Fmt.number(status.totalWanMbps, digits: 1))
            }
            Text("Throughput in Mbps — the PC and the hotspot share the same uplink.")
                .font(.system(size: 12))
                .foregroundStyle(KixouTheme.muted)

            ToggleRow(title: "Hotspot priority",
                      subtitle: "The iPhone goes ahead of PC downloads",
                      isOn: Binding(
                        get: { api.qos.qosEnabled ?? false },
                        set: { value in Task { await api.setQosVip(value) } }
                      ))

            ToggleRow(title: "Pause Windows Update",
                      subtitle: "Suspends heavy downloads",
                      badge: (status.wuPaused ?? status.updatesPaused ?? false) ? "Paused" : "Active",
                      badgeTone: (status.wuPaused ?? status.updatesPaused ?? false) ? .orange : .green,
                      isOn: Binding(
                        get: { api.qos.wuPaused ?? api.qos.updatesPaused ?? false },
                        set: { value in Task { await api.setPauseUpdates(value) } }
                      ))

            VStack(alignment: .leading, spacing: 8) {
                Text("Background cap")
                    .font(.system(size: 12))
                    .foregroundStyle(KixouTheme.secondary)
                HStack(spacing: 8) {
                    ForEach(["uncapped", "10mbps", "5mbps", "1mbps", "100kbps"], id: \.self) { preset in
                        presetButton(preset)
                    }
                }
            }
        }
    }

    private func presetButton(_ preset: String) -> some View {
        let active = (api.qos.capPreset ?? api.qos.activeProfile ?? "uncapped") == preset
        return Button {
            Task { await api.setQosCap(preset) }
        } label: {
            Text(presetLabel(preset))
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, minHeight: 36)
                .background(active ? KixouTheme.accent : KixouTheme.cardRaised,
                            in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .foregroundStyle(active ? KixouTheme.onAccent : KixouTheme.secondary)
        }
        .buttonStyle(KixouPressStyle())
    }

    private func presetLabel(_ preset: String) -> String {
        switch preset {
        case "uncapped": return "∞"
        case "10mbps": return "10M"
        case "5mbps": return "5M"
        case "1mbps": return "1M"
        case "100kbps": return "100K"
        default: return preset
        }
    }

    // MARK: - Tools

    private var speedCard: some View {
        KixouCard(title: "iPhone ↔ PC speed test", icon: "speedometer",
                  badge: api.speedTest == nil ? "LAN" : "OK",
                  badgeTone: api.speedTest == nil ? .neutral : .green) {
            Text("Measures the real throughput of the local link (2 MB). The PC sends random bytes, then receives the upload.")
                .font(.system(size: 12))
                .foregroundStyle(KixouTheme.muted)
                .fixedSize(horizontal: false, vertical: true)

            ActionButton(title: api.isRefreshing ? "Measuring…" : "Run test",
                         icon: "bolt.horizontal.circle.fill", tone: .cyan) {
                Task { await api.runSpeedTest() }
            }

            if let result = api.speedTest {
                HStack(alignment: .top, spacing: 12) {
                    speedFigure(label: "Download", value: result.downloadMbps, icon: "arrow.down")
                    Divider().overlay(KixouTheme.stroke)
                    speedFigure(label: "Upload", value: result.uploadMbps, icon: "arrow.up")
                    Divider().overlay(KixouTheme.stroke)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Latency")
                            .font(.system(size: 11))
                            .foregroundStyle(KixouTheme.muted)
                        Text("\(Int(result.latencyMs)) ms")
                            .font(.system(size: 16, weight: .medium, design: .monospaced))
                            .foregroundStyle(KixouTheme.text)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                Text("Last test: \(result.date.formatted(date: .omitted, time: .standard)) · \(result.payloadBytes / 1_000_000) MB")
                    .font(.system(size: 10))
                    .foregroundStyle(KixouTheme.muted)
            }
        }
    }

    private func speedFigure(label: String, value: Double, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 9, weight: .bold))
                Text(label)
                    .font(.system(size: 11))
            }
            .foregroundStyle(KixouTheme.muted)
            Text(String(format: "%.1f", value))
                .font(.system(size: 18, weight: .medium, design: .monospaced))
                .foregroundStyle(KixouTheme.cyan)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text("Mbps")
                .font(.system(size: 9, design: .monospaced))
                .foregroundStyle(KixouTheme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var toolsCard: some View {
        KixouCard(title: "Network diagnostics") {
            HStack(spacing: 12) {
                TextField("1.1.1.1", text: $pingTarget)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.system(size: 14, design: .monospaced))
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .background(KixouTheme.cardRaised,
                                in: RoundedRectangle(cornerRadius: KixouTheme.controlRadius, style: .continuous))
                ActionButton(title: "Ping", compact: true) {
                    Task { await api.runPing(target: pingTarget) }
                }
                .frame(width: 92)
            }

            if let ping = api.pingResult {
                MetricRow(label: "Latency \(ping.target ?? pingTarget)",
                          value: ping.ok == true ? "\(ping.latencyMs ?? 0) ms" : (ping.error ?? "Failed"),
                          tone: ping.ok == true ? .green : .red)
            }

            Divider().overlay(KixouTheme.stroke)

            SectionTitle(text: "Hotspot log")
            if api.hotspotEvents.isEmpty {
                EmptyStateRow(text: "No recent hotspot events")
            } else {
                VStack(spacing: 8) {
                    ForEach(api.hotspotEvents.prefix(12)) { event in
                        HStack(alignment: .top, spacing: 10) {
                            Text(event.timestamp ?? "--:--")
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(KixouTheme.muted)
                                .frame(width: 96, alignment: .leading)
                            Text(event.message ?? event.type ?? "")
                                .font(.system(size: 13))
                                .foregroundStyle(KixouTheme.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
            }
        }
    }
}
