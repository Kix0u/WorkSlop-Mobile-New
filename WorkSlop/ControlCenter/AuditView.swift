import SwiftUI

/// Hardware action history: who changed which setting, when, with the previous
/// and the new value.
struct AuditView: View {
    @EnvironmentObject var api: KixouAPI

    @State private var didLoad = false
    @State private var showClearConfirm = false

    private var entries: [AuditEntry] { api.auditEntries }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: KixouSpace.section) {
                summaryCard
                listCard
            }
            .padding(.horizontal, KixouTheme.gutter)
            .padding(.top, KixouSpace.xs)
            .padding(.bottom, KixouSpace.xxl)
        }
        .scrollIndicators(.hidden)
        .background(KixouBackground())
        .navigationTitle("Audit log")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await api.fetchAudit() }
        .task {
            if !didLoad {
                didLoad = true
                await api.fetchAudit()
            }
        }
        .confirmationDialog("Clear the audit log?",
                            isPresented: $showClearConfirm,
                            titleVisibility: .visible) {
            Button("Clear", role: .destructive) {
                Task { await api.clearAudit() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The history of profile, limit and smart-plug changes cannot be recovered.")
        }
    }

    private var summaryCard: some View {
        KixouCard(title: "History", icon: "list.bullet",
                  badge: "\(entries.count)",
                  badgeTone: entries.isEmpty ? .neutral : .cyan) {
            Text("Every profile, limit or smart-plug change writes a line: the source, the previous value and the new value.")
                .font(KixouType.note)
                .foregroundStyle(KixouTheme.muted)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: KixouSpace.s) {
                ActionButton(title: "Refresh", icon: "arrow.clockwise", tone: .neutral,
                             filled: false, compact: true) {
                    Task { await api.fetchAudit() }
                }
                ActionButton(title: "Clear", icon: "trash", tone: .orange,
                             filled: false, compact: true) {
                    showClearConfirm = true
                }
            }
        }
    }

    private var listCard: some View {
        KixouCard(title: "Recent changes", icon: "clock.arrow.circlepath") {
            if entries.isEmpty {
                EmptyStateRow(text: "The log is empty. Change the profile to create the first entry.")
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                        row(entry)
                        if index < entries.count - 1 {
                            Hairline()
                        }
                    }
                }
            }
        }
    }

    private func row(_ entry: AuditEntry) -> some View {
        VStack(alignment: .leading, spacing: KixouSpace.xs) {
            HStack(spacing: KixouSpace.s) {
                Text(Fmt.clock(entry.ts))
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(KixouTheme.muted)
                    .frame(width: 44, alignment: .leading)
                Text(entry.action ?? "action")
                    .font(.system(size: 12.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(KixouTheme.text)
                    .lineLimit(1)
                Spacer(minLength: KixouSpace.xs)
                TechBadge(text: entry.sourceLabel, tone: .neutral)
            }

            if let detail = entry.detail, !detail.isEmpty {
                Text(detail)
                    .font(KixouType.note)
                    .foregroundStyle(KixouTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let transition = entry.transition {
                Text(transition)
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(KixouTheme.accent)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, KixouSpace.s)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
