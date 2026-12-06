import SwiftUI

/// All POs or the user's own, with search and a button to raise a new PO.
struct OrderListView: View {
    @Environment(AppSession.self) private var session
    @State private var view: OrderView = .mine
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
            Section {
                ForEach(filtered) { po in
                    NavigationLink(value: po.id) { OrderRow(po: po) }
                }
            }
        }
        .overlay {
            if !loading && orders.isEmpty && error == nil {
                ContentUnavailableView(
                    "No purchase orders",
                    systemImage: "doc.text",
                    description: Text(view == .mine ? "POs you raise will show here." : "No POs in the org yet."))
            }
        }
        .navigationTitle("Purchase Orders")
        .navigationDestination(for: String.self) { OrderDetailView(orderId: $0) }
        .navigationDestination(item: $openOrderId) { OrderDetailView(orderId: $0) }
        .searchable(text: $search, prompt: "PO number, supplier or status")
        .refreshable { await load() }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) { AccountBadge() }
            ToolbarItem(placement: .topBarTrailing) {
                Button { showNew = true } label: { Image(systemName: "plus") }
                    .accessibilityLabel("New purchase order")
            }
        }
        .sheet(isPresented: $showNew) {
            NewOrderView { created in
                session.ordersChanged()
                openOrderId = created.id
            }
        }
        .task(id: "\(view.rawValue)-\(session.ordersVersion)") { await load() }
    }

    private func load() async {
        loading = true
        defer { loading = false }
        do {
            orders = try await PurchasingAPI.shared.orders(view: view)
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
