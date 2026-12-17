import SwiftUI
import UIKit
import Combine

// Connection chrome ported from the Control Center app and re-skinned
// for the WorkSlop art direction: status button, offline/auth banners and
// the server settings sheet (connection, token, discovery, profiles).

// MARK: - Connection status (toolbar)

struct ConnectionStatusButton: View {
    @EnvironmentObject var api: KixouAPI
    @State private var showSettings = false

    var body: some View {
        Button {
            KixouHaptics.tap()
            showSettings = true
        } label: {
            HStack(spacing: 6) {
                Circle()
                    .fill(api.isConnected ? KixouTheme.green : KixouTheme.red)
                    .frame(width: 7, height: 7)
                Image(systemName: "gearshape")
                    .font(.system(size: 14, weight: .regular))
            }
            .foregroundStyle(KixouTheme.text)
            .padding(.horizontal, 10)
            .frame(minHeight: 32)
            .background(KixouTheme.cardRaised, in: Capsule())
            .overlay(Capsule().strokeBorder(KixouTheme.stroke, lineWidth: 1))
        }
        .accessibilityLabel("Connection and settings")
        .sheet(isPresented: $showSettings) {
            ConnectionSettingsView()
                .environmentObject(api)
        }
    }
}

// MARK: - Offline banner

struct OfflineBanner: View {
    @EnvironmentObject var api: KixouAPI
    let message: String
    @State private var retrying = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                Image(systemName: "wifi.exclamationmark")
                    .font(.system(size: 16, weight: .regular))
                    .foregroundStyle(KixouTheme.orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text("PC unreachable")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(KixouTheme.text)
                    Text(message)
                        .font(.system(size: 12))
                        .foregroundStyle(KixouTheme.muted)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                if api.canWakePC {
                    Button {
                        KixouHaptics.tap()
                        Task { await api.wakePC() }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "power")
                                .font(.system(size: 12, weight: .medium))
                            Text("Wake")
                                .font(.system(size: 12, weight: .medium))
                        }
                        .foregroundStyle(KixouTheme.green)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 32)
                        .background(KixouTheme.cardRaised, in: Capsule())
                    }
                    .buttonStyle(KixouPressStyle())
                    .disabled(api.wakeInProgress)
                }
                Button {
                    retrying = true
                    KixouHaptics.tap()
                    Task {
                        _ = await api.testConnection()
                        api.applyServerSettings()
                        retrying = false
                    }
                } label: {
                    HStack(spacing: 5) {
                        if retrying {
                            ProgressView().controlSize(.mini).tint(KixouTheme.orange)
                        } else {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 12, weight: .medium))
                        }
                        Text("Retry")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .foregroundStyle(KixouTheme.orange)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 32)
                    .background(KixouTheme.cardRaised, in: Capsule())
                }
                .buttonStyle(KixouPressStyle())
                .disabled(retrying)
            }

            if api.pendingActionCount > 0 {
                HStack(spacing: 8) {
                    Image(systemName: "tray.and.arrow.up.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(KixouTheme.yellow)
                    Text("\(api.pendingActionCount) action(s) queued — they will be replayed once the PC responds.")
                        .font(.system(size: 11))
                        .foregroundStyle(KixouTheme.muted)
                        .lineLimit(2)
                    Spacer(minLength: 4)
                    Button("Replay") {
                        Task { await api.replayQueuedActions() }
                    }
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(KixouTheme.yellow)
                }
            }

            if api.canWakePC {
                HStack(spacing: 8) {
                    Text("On wake")
                        .font(.system(size: 11))
                        .foregroundStyle(KixouTheme.muted)
                    Picker("Wake profile", selection: $api.wakeProfile) {
                        ForEach(WakeProfile.allCases) { choice in
                            Text(choice.title).tag(choice.rawValue)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .tint(KixouTheme.accent)
                    if let progress = api.wakeProgress {
                        Text(progress)
                            .font(.system(size: 11))
                            .foregroundStyle(KixouTheme.orange)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(KixouTheme.card)
        .overlay(alignment: .bottom) {
            Rectangle().fill(KixouTheme.stroke).frame(height: 1)
        }
    }
}

// MARK: - Auth banner

struct AuthBanner: View {
    let action: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "lock")
                .font(.system(size: 16, weight: .regular))
                .foregroundStyle(KixouTheme.accent)
            VStack(alignment: .leading, spacing: 2) {
                Text("Access token required")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(KixouTheme.text)
                Text("Paste the token shown on the PC to unlock the app.")
                    .font(.system(size: 12))
                    .foregroundStyle(KixouTheme.muted)
                    .lineLimit(2)
            }
            Spacer(minLength: 4)
            Button(action: action) {
                Text("Set up")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(KixouTheme.accent)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 32)
                    .background(KixouTheme.cardRaised, in: Capsule())
            }
            .buttonStyle(KixouPressStyle())
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(KixouTheme.card)
        .overlay(alignment: .bottom) {
            Rectangle().fill(KixouTheme.stroke).frame(height: 1)
        }
    }
}

// MARK: - Connection settings

struct ConnectionSettingsView: View {
    @EnvironmentObject var api: KixouAPI
    @Environment(\.dismiss) private var dismiss
    @State private var testing = false
    @State private var scanning = false
    @State private var profileName = ""
    @State private var showRotateConfirm = false
    @State private var rotating = false
    @StateObject private var discovery = KixouDiscovery()

    private let presets: [(String, String, String)] = [
        ("Hotspot PC", "192.168.137.1", "8080"),
        ("mDNS", "kixou.local", "8080"),
        ("HTTPS", "192.168.137.1", "8443")
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section("PC server") {
                    TextField("IP address or host name", text: $api.serverHost)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                    TextField("Port", text: $api.serverPort)
                        .keyboardType(.numberPad)
                    Toggle("HTTPS connection", isOn: $api.useHTTPS)
                }

                Section("Security") {
                    SecureField("Access token", text: $api.apiToken)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    HStack {
                        Button {
                            if let value = UIPasteboard.general.string {
                                api.apiToken = value.trimmingCharacters(in: .whitespacesAndNewlines)
                            }
                        } label: {
                            Label("Paste token", systemImage: "doc.on.clipboard")
                        }
                        Spacer()
                        if api.authRequired {
                            Text("Required")
                                .font(.caption2.bold())
                                .foregroundStyle(KixouTheme.orange)
                        }
                    }
                    Toggle("Face ID for critical actions", isOn: $api.requireBiometrics)
                        .disabled(!KixouBiometrics.isAvailable)
                    if !api.useHTTPS {
                        Label("Unencrypted traffic: enable HTTPS to protect the token over Wi-Fi.",
                              systemImage: "exclamationmark.triangle")
                            .font(.caption2)
                            .foregroundStyle(KixouTheme.orange)
                    }
                    Button {
                        scanning = true
                    } label: {
                        Label("Scan pairing QR code", systemImage: "qrcode.viewfinder")
                    }
                    Text("The token is printed when the PC starts and stored in auth_token.txt. It is kept in the iOS Keychain.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Button(role: .destructive) {
                        showRotateConfirm = true
                    } label: {
                        HStack {
                            if rotating { ProgressView().controlSize(.small) }
                            Label(rotating ? "Rotating…" : "Revoke and regenerate token",
                                  systemImage: "key.radiowaves.forward")
                        }
                    }
                    .disabled(rotating)
                    Text("Every other paired client must enter the new token. Signed share links are invalidated.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Section("Saved servers") {
                    if api.serverProfiles.isEmpty {
                        Text("No saved server. Save the current address to switch between the hotspot, the home router and a remote PC.")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(api.serverProfiles) { profile in
                            HStack(spacing: 10) {
                                Button {
                                    api.activateServerProfile(profile)
                                } label: {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(profile.name)
                                            .font(.subheadline)
                                            .foregroundStyle(KixouTheme.text)
                                        Text("\(profile.host):\(profile.port)\(profile.useHTTPS ? " · HTTPS" : "")")
                                            .font(.caption2.monospaced())
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .buttonStyle(.plain)
                                Spacer()
                                if api.activeProfileID == profile.id {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(KixouTheme.green)
                                }
                                Button(role: .destructive) {
                                    api.deleteServerProfile(profile)
                                } label: {
                                    Image(systemName: "trash")
                                        .foregroundStyle(KixouTheme.red)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    HStack(spacing: 8) {
                        TextField("Server name (e.g. Hotspot)", text: $profileName)
                            .textInputAutocapitalization(.words)
                        Button("Save") {
                            api.saveCurrentServerProfile(named: profileName)
                            profileName = ""
                        }
                        .disabled(profileName.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }

                Section {
                    Button {
                        discovery.start()
                    } label: {
                        HStack {
                            if discovery.isSearching { ProgressView().controlSize(.small) }
                            Text(discovery.isSearching ? "Searching the router and hotspot…" : "Find the PC (router + hotspot)")
                        }
                    }
                    .disabled(discovery.isSearching)
                    if !discovery.progress.isEmpty {
                        Text(discovery.progress)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    ForEach(discovery.services) { service in
                        Button {
                            api.serverHost = service.host
                            api.serverPort = String(service.port)
                            api.useHTTPS = false
                            discovery.stop()
                            api.showToast("Server found: \(service.host)", tone: .success)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(service.name).font(.subheadline)
                                    Text("\(service.host):\(service.port)")
                                        .font(.caption2.monospaced())
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                TechBadge(text: service.source.rawValue,
                                          tone: service.source == .hotspot ? .cyan : .neutral)
                                Image(systemName: "arrow.up.right.circle")
                            }
                        }
                    }
                    if discovery.services.isEmpty && !discovery.isSearching {
                        Text("The PC must be on and connected to the Wi-Fi router (Ethernet or Wi-Fi) or to the PC hotspot.")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Automatic discovery")
                } footer: {
                    Text("The search covers the router network and the PC hotspot (Bonjour, IP sweep and UDP beacon), even if the router blocks multicast. It also starts automatically at launch when the saved PC does not answer.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Section("Quick addresses") {
                    ForEach(presets.indices, id: \.self) { index in
                        Button {
                            api.serverHost = presets[index].1
                            api.serverPort = presets[index].2
                            api.useHTTPS = presets[index].0 == "HTTPS"
                        } label: {
                            HStack {
                                Text(presets[index].0)
                                Spacer()
                                Text("\(presets[index].1):\(presets[index].2)")
                                    .font(.caption.monospaced())
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                Section("Quick access") {
                    HStack {
                        Spacer()
                        QRCodeView(payload: api.baseURL)
                        Spacer()
                    }
                    Button {
                        UIPasteboard.general.string = api.baseURL
                        api.showToast("URL copied", tone: .info)
                    } label: {
                        HStack {
                            Image(systemName: "doc.on.doc")
                            Text("Copy URL")
                            Spacer()
                            Text(api.baseURL)
                                .font(.caption2.monospaced())
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                }

                Section("Status") {
                    HStack {
                        StatusDot(active: api.isConnected)
                        Text(api.isConnected ? "Connected" : "Offline")
                        Spacer()
                        Text(api.baseURL)
                            .font(.caption2.monospaced())
                            .foregroundStyle(.secondary)
                    }
                    HStack {
                        Text("Live transport")
                        Spacer()
                        Text(api.isSocketConnected ? "WebSocket" : "HTTP polling")
                            .font(.caption2.monospaced())
                            .foregroundStyle(api.isSocketConnected ? KixouTheme.green : .secondary)
                    }
                    if let error = api.lastError {
                        Text(error)
                            .font(.caption)
                            .foregroundStyle(KixouTheme.red)
                    }
                    Button {
                        testing = true
                        Task {
                            let ok = await api.testConnection()
                            if ok { api.applyServerSettings() }
                            testing = false
                        }
                    } label: {
                        HStack {
                            if testing { ProgressView().controlSize(.small) }
                            Text(testing ? "Testing…" : "Test connection")
                        }
                    }
                    .disabled(testing)
                    Button {
                        Task { await api.reconnect() }
                    } label: {
                        HStack {
                            if api.isRefreshing { ProgressView().controlSize(.small) }
                            Text(api.isRefreshing ? "Reconnecting…" : "Reconnect stream")
                        }
                    }
                    .disabled(api.isRefreshing)
                }

                Section("Application") {
                    HStack {
                        Text("Version")
                        Spacer()
                        Text(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.2")
                            .font(.caption2.monospaced())
                            .foregroundStyle(.secondary)
                    }
                    Text("Live telemetry over WebSocket, with automatic HTTP fallback if the stream drops.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section {
                    Text("Connect the iPhone to the PC Wi-Fi hotspot and use 192.168.137.1:8080. On the home network, use the PC LAN IP or kixou.local:8080.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .tint(KixouTheme.accent)
            .navigationTitle("Connection")
            .navigationBarTitleDisplayMode(.inline)
            .scrollContentBackground(.hidden)
            .background(KixouBackground())
            .onDisappear { discovery.stop() }
            .onChange(of: api.apiToken) { _ in api.applyServerSettings() }
            .sheet(isPresented: $scanning) {
                QRScannerSheet().environmentObject(api)
            }
            .confirmationDialog("Regenerate the access token?",
                                isPresented: $showRotateConfirm,
                                titleVisibility: .visible) {
                Button("Revoke all clients", role: .destructive) {
                    rotating = true
                    Task {
                        _ = await api.rotateAccessToken()
                        rotating = false
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("The current token becomes invalid immediately. The app replaces it with the new one.")
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("OK") { dismiss() }
                }
            }
        }
    }
}
