import SwiftUI

/// Strip under the navigation bar that says, at a glance, whether the app is
/// offline and whether anything is waiting to sync or failed. Tapping it opens
/// the sync status screen. Hidden when online with nothing pending.
struct SyncBanner: View {
    @Environment(SyncEngine.self) private var sync
    @State private var showStatus = false

    var body: some View {
        if let style {
            Button { showStatus = true } label: {
                HStack(spacing: 8) {
                    if sync.isSyncing {
                        ProgressView().tint(.white).controlSize(.small)
                    } else {
                        Image(systemName: style.icon)
                    }
                    Text(style.text).font(.footnote.weight(.semibold))
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .foregroundStyle(.white)
                .background(style.color)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Shows sync status")
            .sheet(isPresented: $showStatus) { SyncStatusView() }
        }
    }

    private struct Style { let icon: String; let text: String; let color: Color }

    private var style: Style? {
        let waiting = sync.waitingCount
        let failed = sync.failedCount
        if failed > 0 {
            return Style(icon: "exclamationmark.triangle.fill",
                         text: failed == 1 ? "1 PO failed to sync. Tap for details." : "\(failed) POs failed to sync. Tap for details.",
                         color: .red)
        }
        if !sync.isOnline {
            let suffix = waiting == 0 ? "Showing saved data." : (waiting == 1 ? "1 PO waiting to sync." : "\(waiting) POs waiting to sync.")
            return Style(icon: "wifi.slash", text: "Offline. \(suffix)", color: .gray)
        }
        if sync.isSyncing {
            return Style(icon: "arrow.triangle.2.circlepath", text: "Syncing…", color: .blue)
        }
        if waiting > 0 {
            return Style(icon: "clock.arrow.circlepath",
                         text: waiting == 1 ? "1 PO waiting to sync" : "\(waiting) POs waiting to sync",
                         color: .orange)
        }
        return nil
    }
}

/// Toolbar icon showing sync state; opens the sync status screen.
struct SyncStatusButton: View {
    @Environment(SyncEngine.self) private var sync
    @State private var showStatus = false

    var body: some View {
        Button { showStatus = true } label: {
            Image(systemName: icon)
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(color)
        }
        .accessibilityLabel("Sync status")
        .sheet(isPresented: $showStatus) { SyncStatusView() }
    }

    private var icon: String {
        if sync.failedCount > 0 { return "exclamationmark.icloud" }
        if !sync.isOnline { return "icloud.slash" }
        if sync.isSyncing || sync.waitingCount > 0 { return "arrow.triangle.2.circlepath.icloud" }
        return "checkmark.icloud"
    }

    private var color: Color {
        if sync.failedCount > 0 { return .red }
        if !sync.isOnline { return .gray }
        if sync.waitingCount > 0 { return .orange }
        return .green
    }
}

/// Full sync status: connection, last sync, every queued PO with its state and
/// any error from Salesforce, retry / discard, and recently synced POs.
struct SyncStatusView: View {
    @Environment(SyncEngine.self) private var sync
    @Environment(AppSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var confirmDiscard: PendingOrder?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    LabeledContent("Connection") {
                        Label(sync.isOnline ? "Online" : "Offline",
                              systemImage: sync.isOnline ? "wifi" : "wifi.slash")
                            .foregroundStyle(sync.isOnline ? .green : .secondary)
                    }
                    LabeledContent("Last sync", value: sync.lastSyncAt.map(relative) ?? "Never")
                    LabeledContent("Suppliers and products", value: session.refsFetchedAt.map(relative) ?? "Not downloaded")
                    if let problem = sync.lastSyncProblem {
                        Label(problem, systemImage: "info.circle")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    Button {
                        Task {
                            await sync.syncNow()
                            await session.reload()
                            session.ordersChanged()
                        }
                    } label: {
                        if sync.isSyncing {
                            HStack { ProgressView(); Text("Syncing…") }
                        } else {
                            Label("Sync now", systemImage: "arrow.triangle.2.circlepath")
                        }
                    }
                    .disabled(sync.isSyncing || !sync.isOnline)
                }

                Section {
                    if sync.pending.isEmpty {
                        Text("Nothing waiting. Every PO raised on this device is in Salesforce.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    ForEach(sync.pending) { item in
                        PendingRow(item: item)
                            .swipeActions {
                                Button(role: .destructive) { confirmDiscard = item } label: {
                                    Label("Discard", systemImage: "trash")
                                }
                                if item.state == .failed {
                                    Button { sync.retry(item.id) } label: {
                                        Label("Retry", systemImage: "arrow.clockwise")
                                    }
                                    .tint(.blue)
                                }
                            }
                    }
                } header: {
                    Text("Waiting to sync")
                } footer: {
                    if sync.failedCount > 0 {
                        Text("Failed POs were refused by Salesforce and aren't retried automatically. Fix the cause (for example, ask an admin to set DOA levels), then swipe to retry, or discard the PO.")
                    }
                }

                if !sync.recentlySynced.isEmpty {
                    Section("Recently synced") {
                        ForEach(sync.recentlySynced) { s in
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(s.name).font(.subheadline.weight(.medium))
                                    Text(s.supplierName).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(relative(s.syncedAt)).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Sync")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .confirmationDialog("Discard this PO?", isPresented: Binding(
                get: { confirmDiscard != nil }, set: { if !$0 { confirmDiscard = nil } }),
                titleVisibility: .visible, presenting: confirmDiscard) { item in
                Button("Discard PO for \(item.supplierName)", role: .destructive) { sync.discard(item.id) }
            } message: { _ in
                Text("It was never created in Salesforce and will be deleted from this device.")
            }
        }
    }

    private func relative(_ date: Date) -> String {
        date.formatted(.relative(presentation: .named))
    }
}

private struct PendingRow: View {
    let item: PendingOrder
    @Environment(SyncEngine.self) private var sync

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(item.supplierName).font(.subheadline.weight(.medium))
                Spacer()
                Text(Fmt.money(item.total)).monospacedDigit()
            }
            HStack(spacing: 6) {
                stateLabel
                Text("· \(item.lineCount) line\(item.lineCount == 1 ? "" : "s") · raised \(item.createdAt.formatted(date: .abbreviated, time: .shortened))")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if item.request.submitForApproval {
                Text("Will be submitted for approval").font(.caption).foregroundStyle(.secondary)
            }
            if let error = item.lastError {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .textSelection(.enabled)
                Text("Attempts: \(item.attempts)\(item.lastAttemptAt.map { ", last \($0.formatted(date: .omitted, time: .shortened))" } ?? "")")
                    .font(.caption2).foregroundStyle(.secondary)
                HStack {
                    Button("Retry") { sync.retry(item.id) }
                        .buttonStyle(.bordered).controlSize(.small)
                }
            }
        }
        .padding(.vertical, 2)
    }

    @ViewBuilder private var stateLabel: some View {
        switch item.state {
        case .waiting:
            Label("Waiting", systemImage: "clock").font(.caption.weight(.semibold)).foregroundStyle(.orange)
        case .sending:
            Label("Sending", systemImage: "arrow.up.circle").font(.caption.weight(.semibold)).foregroundStyle(.blue)
        case .failed:
            Label("Failed", systemImage: "exclamationmark.triangle.fill").font(.caption.weight(.semibold)).foregroundStyle(.red)
        }
    }
}

/// "Showing saved data from …" note for screens reading the offline cache.
struct CachedNote: View {
    let date: Date

    var body: some View {
        Label("Showing saved data from \(date.formatted(.relative(presentation: .named)))",
              systemImage: "externaldrive")
            .font(.caption)
            .foregroundStyle(.secondary)
    }
}
