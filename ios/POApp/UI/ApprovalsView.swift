import SwiftUI

/// POs waiting on the current user. Approve or reject by swiping, or open one
/// to see its lines first. The server enforces DOA; the app only hides the
/// approve action when the user's level is clearly too low.
struct ApprovalsView: View {
    @Environment(AppSession.self) private var session
    @Environment(SyncEngine.self) private var sync
    @Binding var count: Int
    @State private var cachedAt: Date?
    @State private var orders: [PurchaseOrder] = []
    @State private var loading = false
    @State private var error: String?
    @State private var decision: Decision?

    var body: some View {
        List {
            if let me = session.me {
                Section {
                    LabeledContent("Your DOA level", value: "\(me.doaLevel)")
                    if let tier = session.doa?.tiers.first(where: { $0.level == me.doaLevel }) {
                        Text("You can approve up to \(tier.label).")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            if let error {
                Section { Text(error).foregroundStyle(.red).font(.footnote) }
            }
            Section {
                if let cachedAt { CachedNote(date: cachedAt) }
                if !sync.isOnline && !orders.isEmpty {
                    Label("Approving and rejecting need a connection.", systemImage: "wifi.slash")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                ForEach(orders) { po in
                    NavigationLink(value: po.id) { OrderRow(po: po) }
                        .swipeActions(edge: .trailing) {
                            if sync.isOnline {
                            Button { decision = Decision(po: po, approve: false) } label: {
                                Label("Reject", systemImage: "xmark")
                            }
                            .tint(.red)
                            }
                        }
                        .swipeActions(edge: .leading) {
                            if sync.isOnline && canApprove(po) {
                                Button { decision = Decision(po: po, approve: true) } label: {
                                    Label("Approve", systemImage: "checkmark")
                                }
                                .tint(.green)
                            }
                        }
                }
            } header: {
                Text("Waiting for you")
            }
        }
        .overlay {
            if !loading && orders.isEmpty && error == nil {
                ContentUnavailableView(
                    "Nothing to approve",
                    systemImage: "checkmark.seal",
                    description: Text("POs routed to you for approval show here."))
            }
        }
        .navigationTitle("Approvals")
        .navigationDestination(for: String.self) { OrderDetailView(orderId: $0) }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) { AccountBadge() }
            ToolbarItem(placement: .topBarTrailing) { SyncStatusButton() }
        }
        .safeAreaInset(edge: .top, spacing: 0) { SyncBanner() }
        .refreshable { await load() }
        .task(id: session.ordersVersion) { await load() }
        .sheet(item: $decision) { d in
            DecisionSheet(po: d.po, approve: d.approve) { _ in session.ordersChanged() }
        }
    }

    private func canApprove(_ po: PurchaseOrder) -> Bool {
        guard let me = session.me else { return true }
        return me.doaLevel >= (po.requiredDoaLevel ?? 0)
    }

    private func load() async {
        loading = true
        defer { loading = false }
        do {
            let result = try await session.fetch("orders-toApprove") {
                try await PurchasingAPI.shared.ordersToApprove()
            }
            orders = result.value
            cachedAt = result.fromCache
            count = orders.count
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }
}

struct Decision: Identifiable {
    let po: PurchaseOrder
    let approve: Bool
    var id: String { po.id + (approve ? "-a" : "-r") }
}

/// Confirm an approve / reject / submit with optional comments.
struct DecisionSheet: View {
    enum Kind { case approve, reject, submit }

    let po: PurchaseOrder
    let kind: Kind
    var onDone: (PurchaseOrder) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var comments = ""
    @State private var working = false
    @State private var error: String?

    init(po: PurchaseOrder, approve: Bool, onDone: @escaping (PurchaseOrder) -> Void) {
        self.init(po: po, kind: approve ? .approve : .reject, onDone: onDone)
    }

    init(po: PurchaseOrder, kind: Kind, onDone: @escaping (PurchaseOrder) -> Void) {
        self.po = po
        self.kind = kind
        self.onDone = onDone
    }

    private var title: String {
        switch kind {
        case .approve: "Approve \(po.name)"
        case .reject: "Reject \(po.name)"
        case .submit: "Submit \(po.name)"
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Supplier", value: po.supplierName ?? "–")
                    LabeledContent("Total", value: Fmt.money(po.totalAmount))
                    if let tier = po.doaTier { LabeledContent("DOA tier", value: tier) }
                    if kind == .submit, let approver = po.approverName {
                        LabeledContent("Approver", value: approver)
                    }
                }
                Section(kind == .reject ? "Reason" : "Comments (optional)") {
                    TextField(kind == .reject ? "Why is it rejected?" : "Comments",
                              text: $comments, axis: .vertical)
                        .lineLimit(3...6)
                }
                if let error {
                    Section { Text(error).foregroundStyle(.red) }
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(actionLabel) { Task { await run() } }
                        .disabled(working)
                }
            }
            .disabled(working)
        }
        .presentationDetents([.medium, .large])
    }

    private var actionLabel: String {
        switch kind {
        case .approve: "Approve"
        case .reject: "Reject"
        case .submit: "Submit"
        }
    }

    private func run() async {
        working = true
        defer { working = false }
        let note = comments.trimmingCharacters(in: .whitespacesAndNewlines)
        let c = note.isEmpty ? nil : note
        do {
            let updated: PurchaseOrder
            switch kind {
            case .approve: updated = try await PurchasingAPI.shared.approve(id: po.id, comments: c)
            case .reject: updated = try await PurchasingAPI.shared.reject(id: po.id, comments: c)
            case .submit: updated = try await PurchasingAPI.shared.submit(id: po.id, comments: c)
            }
            onDone(updated)
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
