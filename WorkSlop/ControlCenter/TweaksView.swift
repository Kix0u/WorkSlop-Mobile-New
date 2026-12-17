import SwiftUI

/// Hub Tweaks : catalogue réversible du PC, sauvegarde automatique, accès à la
/// résolution d'écran, aux services (daemons) et à l'entretien, dans le design
/// system Console.
struct TweaksView: View {
    @EnvironmentObject var api: KixouAPI

    @State private var didLoad = false
    @State private var query = ""
    @State private var section = "all"
    @State private var drafts: [String: String] = [:]
    @State private var showRestoreConfirm = false
    @State private var showExplorerConfirm = false

    private var snapshot: TweaksSnapshot? { api.tweaks }
    private var items: [TweakItem] { snapshot?.items ?? [] }
    private var sections: [CCTweakSection] { snapshot?.sectionList ?? [] }
    private var modifiedCount: Int { snapshot?.changed ?? 0 }
    private var backupCount: Int { snapshot?.saved ?? 0 }
    private var needsExplorer: Bool { snapshot?.needsExplorerRestart == true }
    private var isAvailable: Bool { snapshot?.isAvailable ?? true }

    private var orderedSections: [CCTweakSection] {
        if sections.isEmpty {
            return [CCTweakSection(id: "display", title: "Display"),
                    CCTweakSection(id: "taskbar", title: "Taskbar"),
                    CCTweakSection(id: "system", title: "System")]
        }
        return sections
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: KixouSpace.section) {
                statusCard
                catalogCard
                toolsCard
            }
            .padding(.horizontal, KixouTheme.gutter)
            .padding(.top, KixouSpace.xs)
            .padding(.bottom, KixouSpace.xxl)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .background(KixouBackground())
        .navigationTitle("PC Tweaks")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await loadAll() }
        .task {
            if !didLoad {
                didLoad = true
                await loadAll()
            }
        }
        .confirmationDialog("Restore all tweaks?",
                            isPresented: $showRestoreConfirm,
                            titleVisibility: .visible) {
            Button("Restore", role: .destructive) {
                Task { await api.restoreTweaks() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Every saved original value will be put back, including the screen resolution.")
        }
        .confirmationDialog("Restart Windows Explorer?",
                            isPresented: $showExplorerConfirm,
                            titleVisibility: .visible) {
            Button("Restart", role: .destructive) {
                Task { await api.restartExplorer() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The taskbar and desktop reload for a moment. Open windows stay open.")
        }
    }

    private func loadAll() async {
        async let tweaks: Void = api.fetchTweaks()
        async let display: Void = api.fetchTweaksDisplay()
        async let services: Void = api.fetchTweakServices()
        async let cache: Void = api.fetchTweaksCache()
        async let crashes: Void = api.fetchTweaksCrashes()
        _ = await (tweaks, display, services, cache, crashes)
    }

    // MARK: - État et sauvegarde

    private var statusCard: some View {
        KixouCard(title: "Status",
                  icon: "wrench.and.screwdriver",
                  badge: statusBadge,
                  badgeTone: statusTone) {
            HStack(alignment: .top, spacing: KixouSpace.l) {
                statBlock(label: "Modified",
                          value: "\(modifiedCount)",
                          detail: "of \(items.count)",
                          tint: modifiedCount > 0 ? KixouTheme.accent : KixouTheme.text)
                Spacer(minLength: KixouSpace.s)
                statBlock(label: "Saved",
                          value: "\(backupCount)",
                          detail: "original values",
                          tint: KixouTheme.text,
                          alignTrailing: true)
            }

            Text(statusHint)
                .font(KixouType.note)
                .foregroundStyle(needsExplorer ? KixouTheme.accent : KixouTheme.muted)
                .fixedSize(horizontal: false, vertical: true)

            if let error = api.tweaksError {
                Text(error)
                    .font(KixouType.note)
                    .foregroundStyle(KixouTheme.red)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: KixouSpace.s) {
                ActionButton(title: "Restore all",
                             icon: "arrow.uturn.backward",
                             tone: .red,
                             filled: false,
                             compact: true) {
                    showRestoreConfirm = true
                }
                .disabled(api.tweaksBusy || backupCount == 0 || !isAvailable)

                ActionButton(title: "Explorer",
                             icon: "arrow.clockwise",
                             tone: .cyan,
                             filled: false,
                             compact: true) {
                    showExplorerConfirm = true
                }
                .disabled(api.tweaksBusy || snapshot?.explorerRestartAvailable == false || !isAvailable)
            }
        }
    }

    private var statusBadge: String {
        if snapshot == nil { return "…" }
        return isAvailable ? "READY" : "UNAVAILABLE"
    }

    private var statusTone: KixouTone {
        if snapshot == nil { return .neutral }
        return isAvailable ? .green : .red
    }

    private var statusHint: String {
        if !isAvailable {
            return "The Windows registry is not accessible from the PC server."
        }
        if needsExplorer {
            return "Some taskbar settings are waiting for a Windows Explorer restart."
        }
        if modifiedCount == 0 {
            return "Automatic backup before the first change. Nothing to restore yet."
        }
        return "Every original value is kept. \"Restore all\" puts the PC back the way it was."
    }

    private func statBlock(label: String, value: String, detail: String,
                           tint: Color, alignTrailing: Bool = false) -> some View {
        VStack(alignment: alignTrailing ? .trailing : .leading, spacing: 3) {
            Text(label.uppercased())
                .font(KixouType.micro)
                .tracking(1.1)
                .foregroundStyle(KixouTheme.muted)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value)
                    .font(.system(size: 32, weight: .semibold, design: .monospaced))
                    .foregroundStyle(tint)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                Text(detail)
                    .font(KixouType.note)
                    .foregroundStyle(KixouTheme.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
        }
    }

    // MARK: - Catalogue

    private var catalogCard: some View {
        KixouCard(title: "Catalog",
                  icon: "slider.horizontal.3",
                  badge: "\(filteredItems.count)",
                  badgeTone: .cyan) {
            searchField

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    sectionChip("All", id: "all")
                    ForEach(orderedSections) { item in
                        sectionChip(item.title, id: item.id)
                    }
                }
                .padding(.vertical, 1)
            }

            if !isAvailable {
                EmptyStateRow(text: "Tweaks unavailable on this PC.")
            } else if filteredItems.isEmpty {
                EmptyStateRow(text: "No setting matches this search.")
            } else {
                VStack(alignment: .leading, spacing: KixouSpace.m) {
                    ForEach(orderedSections) { item in
                        if !groupItems(for: item.id).isEmpty {
                            VStack(alignment: .leading, spacing: KixouSpace.s) {
                                SectionTitle(text: item.title)
                                ForEach(groupItems(for: item.id)) { tweak in
                                    VStack(alignment: .leading, spacing: 8) {
                                        tweakRow(tweak)
                                        if tweak.id != groupItems(for: item.id).last?.id {
                                            Hairline()
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(KixouTheme.muted)
            TextField("Search a setting…", text: $query)
                .font(.kixou(size: 13))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .foregroundStyle(KixouTheme.text)
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(KixouTheme.muted)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(KixouTheme.cardRaised))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(KixouTheme.stroke, lineWidth: 1))
    }

    private func sectionChip(_ title: String, id: String) -> some View {
        let active = section == id
        return Button {
            KixouHaptics.tap()
            section = id
        } label: {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .lineLimit(1)
                .padding(.horizontal, 12)
                .frame(minHeight: 32)
                .background(active ? KixouTheme.accent : KixouTheme.cardRaised,
                            in: Capsule())
                .overlay(Capsule().strokeBorder(active ? Color.clear : KixouTheme.stroke, lineWidth: 1))
                .foregroundStyle(active ? KixouTheme.onAccent : KixouTheme.secondary)
        }
        .buttonStyle(KixouPressStyle())
        .accessibilityAddTraits(active ? .isSelected : AccessibilityTraits())
    }

    private var filteredItems: [TweakItem] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return items.filter { item in
            if section != "all" && item.section != section { return false }
            if needle.isEmpty { return true }
            return item.title.localizedCaseInsensitiveContains(needle)
                || item.detail.localizedCaseInsensitiveContains(needle)
        }
    }

    private func groupItems(for sectionId: String) -> [TweakItem] {
        filteredItems.filter { $0.section == sectionId }
    }

    // MARK: - Lignes de tweak

    @ViewBuilder
    private func tweakRow(_ item: TweakItem) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            switch item.kind {
            case "toggle":
                toggleRow(item)
            case "choice":
                choiceRow(item)
            case "text":
                textRow(item)
            default:
                tweakHeader(item)
            }
            if item.modified == true {
                revertButton(item)
            }
        }
        .padding(.vertical, 4)
    }

    private func tweakHeader(_ item: TweakItem) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(item.title)
                    .font(.system(size: 15))
                    .foregroundStyle(KixouTheme.text)
                    .fixedSize(horizontal: false, vertical: true)
                tweakBadges(item)
            }
            Text(item.detail)
                .font(.system(size: 12))
                .foregroundStyle(KixouTheme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func tweakBadges(_ item: TweakItem) -> some View {
        if item.modified == true {
            TechBadge(text: "MODIFIED", tone: .cyan)
        }
        if item.needsExplorer == true {
            TechBadge(text: "EXPLORER", tone: .neutral)
        }
        if item.requiresAdmin == true {
            TechBadge(text: "ADMIN", tone: .orange)
        }
    }

    private func toggleRow(_ item: TweakItem) -> some View {
        Toggle(isOn: Binding(
            get: { item.value?.boolValue ?? false },
            set: { newValue in
                KixouHaptics.tap()
                Task { await api.applyTweak(id: item.id, value: .bool(newValue)) }
            }
        )) {
            tweakHeader(item)
        }
        .tint(KixouTheme.accent)
        .disabled(api.tweaksBusy || !isAvailable)
    }

    private func optionSelected(_ item: TweakItem, _ option: TweakOption) -> Bool {
        item.value?.textValue == option.id
    }

    private func choiceRow(_ item: TweakItem) -> some View {
        VStack(alignment: .leading, spacing: KixouSpace.s) {
            tweakHeader(item)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(item.options ?? []) { option in
                        Button {
                            guard !api.tweaksBusy else { return }
                            KixouHaptics.tap()
                            Task { await api.applyTweak(id: item.id, value: .text(option.id)) }
                        } label: {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(option.label)
                                    .font(.system(size: 12, weight: .semibold))
                                if let detail = option.detail, !detail.isEmpty {
                                    Text(detail)
                                        .font(.system(size: 9))
                                        .opacity(0.8)
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(optionSelected(item, option) ? KixouTheme.accent : KixouTheme.cardRaised,
                                        in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(optionSelected(item, option) ? Color.clear : KixouTheme.stroke, lineWidth: 1))
                            .foregroundStyle(optionSelected(item, option) ? KixouTheme.onAccent : KixouTheme.secondary)
                        }
                        .buttonStyle(KixouPressStyle())
                        .disabled(api.tweaksBusy || !isAvailable)
                        .accessibilityAddTraits(optionSelected(item, option) ? .isSelected : AccessibilityTraits())
                    }
                }
                .padding(.vertical, 1)
            }
        }
    }

    private func textBinding(for item: TweakItem) -> Binding<String> {
        Binding(
            get: { drafts[item.id] ?? item.value?.textValue ?? "" },
            set: { drafts[item.id] = $0 }
        )
    }

    private func textRow(_ item: TweakItem) -> some View {
        VStack(alignment: .leading, spacing: KixouSpace.s) {
            tweakHeader(item)
            HStack(spacing: KixouSpace.s) {
                TextField(item.placeholder ?? "Text", text: textBinding(for: item))
                    .font(.kixou(size: 13))
                    .textInputAutocapitalization(.sentences)
                    .autocorrectionDisabled()
                    .foregroundStyle(KixouTheme.text)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 9)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(KixouTheme.cardRaised))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(KixouTheme.stroke, lineWidth: 1))
                    .disabled(api.tweaksBusy || !isAvailable)
                MiniButton(title: "Save", icon: "checkmark", tone: .cyan) {
                    let text = drafts[item.id] ?? item.value?.textValue ?? ""
                    KixouHaptics.tap()
                    Task {
                        await api.applyTweak(id: item.id, value: .text(text))
                        drafts[item.id] = nil
                    }
                }
                .disabled(api.tweaksBusy || !isAvailable)
            }
        }
    }

    private func revertButton(_ item: TweakItem) -> some View {
        Button {
            KixouHaptics.tap()
            Task { await api.revertTweak(id: item.id) }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "arrow.uturn.backward")
                    .font(.system(size: 10, weight: .medium))
                Text("Restore original")
                    .font(.system(size: 11, weight: .medium))
            }
            .foregroundStyle(KixouTheme.muted)
            .frame(minHeight: 28)
            .contentShape(Rectangle())
        }
        .buttonStyle(KixouPressStyle())
        .disabled(api.tweaksBusy || !isAvailable)
    }

    // MARK: - Outils

    private var toolsCard: some View {
        KixouCard(title: "Tools", icon: "square.stack.3d.up") {
            VStack(spacing: 0) {
                NavigationLink {
                    TweaksDisplayView()
                } label: {
                    KixouLinkRow(title: "Screen resolution",
                                 subtitle: displaySubtitle,
                                 icon: "rectangle.inset.filled",
                                 badge: api.tweaksDisplay?.isModified == true ? "MODIFIED" : nil,
                                 tone: .cyan)
                }
                .buttonStyle(KixouPressStyle())

                Hairline()

                NavigationLink {
                    TweaksServicesView()
                } label: {
                    KixouLinkRow(title: "Services (daemons)",
                                 subtitle: "34 services: stop or start instantly",
                                 icon: "gearshape.2",
                                 badge: servicesBadge,
                                 tone: .green)
                }
                .buttonStyle(KixouPressStyle())

                Hairline()

                NavigationLink {
                    TweaksMaintenanceView()
                } label: {
                    KixouLinkRow(title: "Maintenance & crashes",
                                 subtitle: cacheSubtitle,
                                 icon: "sparkles",
                                 badge: crashesBadge,
                                 tone: .orange)
                }
                .buttonStyle(KixouPressStyle())
            }
        }
    }

    private var displaySubtitle: String {
        guard let current = api.tweaksDisplay?.current else {
            return "Change the PC screen resolution"
        }
        return "\(current.width) × \(current.height) · \(current.refresh ?? 0) Hz"
    }

    private var servicesBadge: String? {
        let services = api.tweaksServices
        guard !services.isEmpty else { return nil }
        let running = services.filter { $0.isRunning }.count
        return "\(running) / \(services.count)"
    }

    private var cacheSubtitle: String {
        guard let cache = api.tweaksCache else {
            return "Temporary caches, WER reports and crashes"
        }
        return "\(Fmt.bytes(cache.totalBytes)) of caches · \(api.tweaksCrashes.count) crash(es)"
    }

    private var crashesBadge: String? {
        let count = api.tweaksCrashes.count
        return count > 0 ? "\(count)" : nil
    }
}
