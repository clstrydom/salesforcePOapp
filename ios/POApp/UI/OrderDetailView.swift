import SwiftUI

/// One PO with its supplier, line items, DOA routing and the actions its
/// status allows.
struct OrderDetailView: View {
    let orderId: String

    @Environment(AppSession.self) private var session
    @Environment(SyncEngine.self) private var sync
    @State private var po: PurchaseOrder?
    @State private var cachedAt: Date?
    @State private var error: String?
    @State private var sheet: DecisionSheet.Kind?
    @State private var working = false
    @State private var confirmCancel = false

    var body: some View {
        Group {
            if let po {
                content(po)
            } else if let error {
                ContentUnavailableView("Couldn't load the PO", systemImage: "exclamationmark.triangle",
                                       description: Text(error))
            } else {
                ProgressView()
            }
        }
        .navigationTitle(po?.name ?? "Purchase Order")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: orderId) { await load() }
        .refreshable { await load() }
        .sheet(item: Binding(get: { sheet.map(SheetItem.init) }, set: { sheet = $0?.kind })) { item in
            if let po {
                DecisionSheet(po: po, kind: item.kind) { updated in
                    self.po = updated
                    session.ordersChanged()
                }
            }
        }
        .confirmationDialog("Cancel this purchase order?", isPresented: $confirmCancel, titleVisibility: .visible) {
            Button("Cancel PO", role: .destructive) { Task { await move(.cancelled) } }
        }
    }

    @ViewBuilder
    private func content(_ po: PurchaseOrder) -> some View {
        List {
            Section {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(Fmt.money(po.totalAmount)).font(.title2.bold()).monospacedDigit()
                        if let tier = po.doaTier {
                            Text(tier).font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    StatusBadge(status: po.status)
                }
                if let cachedAt { CachedNote(date: cachedAt) }
            }

            if let error {
                Section { Text(error).foregroundStyle(.red).font(.footnote) }
            }

            actionSection(po)

            Section("Supplier") {
                if let supplier = session.suppliers.first(where: { $0.id == po.supplierId }) {
                    SupplierSummary(supplier: supplier)
                } else {
                    Text(po.supplierName ?? "–")
                }
            }

            Section("Line items") {
                ForEach(Array((po.lines ?? []).enumerated()), id: \.offset) { _, line in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(line.title).font(.subheadline.weight(.medium))
                            Spacer()
                            Text(Fmt.money(line.lineTotal)).monospacedDigit()
                        }
                        Text("\(Fmt.number(line.quantity)) \(line.unitOfMeasure ?? "") × \(Fmt.money(line.unitPrice))")
                            .font(.caption).foregroundStyle(.secondary)
                        if let received = line.quantityReceived, received > 0 {
                            Text("Received \(Fmt.number(received))").font(.caption).foregroundStyle(.teal)
                        }
                    }
                }
                if (po.lines ?? []).isEmpty {
                    Text("No line items").foregroundStyle(.secondary)
                }
            }

            Section("Approval") {
                LabeledContent("Required DOA level", value: po.requiredDoaLevel.map(String.init) ?? "–")
                LabeledContent("Approver", value: po.approverName ?? "Not assigned")
                LabeledContent("Requested by", value: po.requestedByName ?? "–")
                if let s = Fmt.dateTime(po.submittedDate) { LabeledContent("Submitted", value: s) }
                if let a = Fmt.dateTime(po.approvedDate) { LabeledContent("Approved", value: a) }
            }

            Section("Details") {
                if let d = Fmt.day(po.orderDate) { LabeledContent("Order date", value: d) }
                if let d = Fmt.day(po.expectedDeliveryDate) { LabeledContent("Expected delivery", value: d) }
                if let a = po.deliveryAddress, !a.isEmpty {
                    VStack(alignment: .leading) {
                        Text("Delivery address").font(.caption).foregroundStyle(.secondary)
                        Text(a)
                    }
                }
                if let n = po.notes, !n.isEmpty {
                    VStack(alignment: .leading) {
                        Text("Notes").font(.caption).foregroundStyle(.secondary)
                        Text(n)
                    }
                }
            }
        }
        .disabled(working)
    }

    @ViewBuilder
    private func actionSection(_ po: PurchaseOrder) -> some View {
        let status = po.statusValue
        let me = session.me
        if !sync.isOnline {
            Section {
                Label("You're offline. Approvals and status changes need a connection.", systemImage: "wifi.slash")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        Section {
            if po.pendingWorkItemId != nil {
                if po.canCurrentUserApprove == true {
                    HStack {
                        Button { sheet = .approve } label: {
                            Label("Approve", systemImage: "checkmark").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent).tint(.green)
                        Button { sheet = .reject } label: {
                            Label("Reject", systemImage: "xmark").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered).tint(.red)
                    }
                } else if let me, po.approverId == me.id {
                    Label("This PO needs DOA level \(po.requiredDoaLevel ?? 0). Yours is \(me.doaLevel), so you can't approve it.",
                          systemImage: "lock")
                        .font(.footnote).foregroundStyle(.secondary)
                } else {
                    Label("Waiting for \(po.approverName ?? "the approver")", systemImage: "hourglass")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            if status == .draft || status == .rejected {
                Button { sheet = .submit } label: {
                    Label("Submit for approval", systemImage: "paperplane")
                }
                .disabled((po.lines ?? []).isEmpty)
            }
            if status == .rejected {
                Button { Task { await move(.draft) } } label: {
                    Label("Back to draft", systemImage: "arrow.uturn.backward")
                }
            }
            if status == .approved {
                Button { Task { await move(.ordered) } } label: {
                    Label("Mark as ordered", systemImage: "shippingbox")
                }
            }
            if status == .ordered || status == .partiallyReceived {
                Button { Task { await move(.received) } } label: {
                    Label("Mark as received", systemImage: "tray.and.arrow.down")
                }
            }
            if let status, ![.submitted, .received, .cancelled].contains(status) {
                Button(role: .destructive) { confirmCancel = true } label: {
                    Label("Cancel PO", systemImage: "xmark.circle")
                }
            }
        }
        .disabled(!sync.isOnline)
    }

    private func load() async {
        do {
            let result = try await session.fetch("order-\(orderId)") {
                try await PurchasingAPI.shared.order(id: orderId)
            }
            po = result.value
            cachedAt = result.fromCache
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func move(_ status: POStatus) async {
        working = true
        defer { working = false }
        do {
            po = try await PurchasingAPI.shared.setStatus(id: orderId, status)
            error = nil
            session.ordersChanged()
        } catch {
            self.error = error.localizedDescription
        }
    }
}

private struct SheetItem: Identifiable {
    let kind: DecisionSheet.Kind
    var id: String { "\(kind)" }
}

struct SupplierSummary: View {
    let supplier: Supplier

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(supplier.name).font(.headline)
                if let code = supplier.code {
                    Text(code).font(.caption).foregroundStyle(.secondary)
                }
            }
            if let contact = supplier.contactName { Text(contact).font(.subheadline) }
            if let location = supplier.location {
                Label(location, systemImage: "mappin.and.ellipse").font(.caption)
            }
            if let terms = supplier.paymentTerms {
                Label(terms, systemImage: "creditcard").font(.caption)
            }
            HStack(spacing: 16) {
                if let phone = supplier.phone,
                   let url = URL(string: "tel:\(phone.filter { !$0.isWhitespace })") {
                    Link(destination: url) { Label("Call", systemImage: "phone") }
                }
                if let email = supplier.email, let url = URL(string: "mailto:\(email)") {
                    Link(destination: url) { Label("Email", systemImage: "envelope") }
                }
            }
            .font(.caption.weight(.semibold))
            .padding(.top, 2)
        }
        .foregroundStyle(.primary)
    }
}
