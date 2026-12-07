import SwiftUI

/// All POs or the user's own, with search and a button to raise a new PO.
struct OrderListView: View {
    @Environment(AppSession.self) private var session
    @Environment(SyncEngine.self) private var sync
    @State private var view: OrderView = .mine
    @State private var cachedAt: Date?
    @State private var orders: [PurchaseOrder] = []
    @State private var search = ""
    @State private var loading = false
    @State private var error: String?
    @State private var showNew = false
    @State private var openOrderId: String?

    private var filtered: [PurchaseOrder] {
        let term = search.trimmingCharacters(in: .whitespaces)
        guard !term.isEmpty else { return orders }
        return orders.filter {
            $0.name.localizedCaseInsensitiveContains(term)
                || ($0.supplierName ?? "").localizedCaseInsensitiveContains(term)
                || $0.status.localizedCaseInsensitiveContains(term)
        }
    }

    var body: some View {
        List {
            Section {
                Picker("Show", selection: $view) {
                    ForEach(OrderView.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }
            if let error {
                Section { Text(error).foregroundStyle(.red).font(.footnote) }
            }
            if !sync.pending.isEmpty {
                Section("Raised on this device, waiting to sync") {
                    ForEach(sync.pending) { item in
                        PendingOrderRow(item: item)
                    }
                }
            }
            Section {
                if let cachedAt { CachedNote(date: cachedAt) }
                ForEach(filtered) { po in
                    NavigationLink(value: po.id) { OrderRow(po: po) }
                }
            }
        }
        .overlay {
            if !loading && orders.isEmpty && error == nil && sync.pending.isEmpty {
                ContentUnavailableView(
                    "No purchase orders",
                    systemImage: "doc.text",
                    description: Text(view == .mine ? "POs you raise will show here." : "No POs in the org yet."))
            }
        }
        .navigationTitle("Purchase Orders")
        .navigationDestination(for: String.self) { OrderDetailView(orderId: $0) }
        .navigationDestination(item: $openOrderId) { OrderDetailView(orderId: $0) }
        .safeAreaInset(edge: .top, spacing: 0) { SyncBanner() }
        .searchable(text: $search, prompt: "PO number, supplier or status")
        .refreshable { await load() }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) { AccountBadge() }
            ToolbarItem(placement: .topBarTrailing) { SyncStatusButton() }
            ToolbarItem(placement: .topBarTrailing) {
                Button { showNew = true } label: { Image(systemName: "plus") }
                    .accessibilityLabel("New purchase order")
            }
        }
        .sheet(isPresented: $showNew) {
            NewOrderView { created in
                session.ordersChanged()
                if let created { openOrderId = created.id }
            }
        }
        .task(id: "\(view.rawValue)-\(session.ordersVersion)") { await load() }
    }

    private func load() async {
        loading = true
        defer { loading = false }
        do {
            let result = try await session.fetch("orders-\(view.rawValue)") {
                try await PurchasingAPI.shared.orders(view: view)
            }
            orders = result.value
            cachedAt = result.fromCache
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }
}

struct OrderRow: View {
    let po: PurchaseOrder

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(po.name).font(.headline)
                Spacer()
                Text(Fmt.money(po.totalAmount)).font(.headline).monospacedDigit()
            }
            HStack {
                Text(po.supplierName ?? "No supplier")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
                StatusBadge(status: po.status)
            }
            if let tier = po.doaTier {
                Text(tier).font(.caption).foregroundStyle(.tertiary)
            }
        }
        .padding(.vertical, 2)
    }
}

/// A PO in the outbox, shown in the Orders list until it reaches Salesforce.
struct PendingOrderRow: View {
    let item: PendingOrder

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("New PO").font(.headline).foregroundStyle(.secondary)
                Spacer()
                Text(Fmt.money(item.total)).font(.headline).monospacedDigit()
            }
            HStack {
                Text(item.supplierName).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                Spacer()
                Label(item.state == .failed ? "Sync failed" : "Waiting to sync",
                      systemImage: item.state == .failed ? "exclamationmark.triangle.fill" : "clock")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(item.state == .failed ? .red : .orange)
            }
            if let error = item.lastError {
                Text(error).font(.caption).foregroundStyle(.red).lineLimit(2)
            }
        }
        .padding(.vertical, 2)
    }
}
