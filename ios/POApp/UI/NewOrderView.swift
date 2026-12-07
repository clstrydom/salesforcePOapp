import SwiftUI

/// Raise a PO: pick a supplier, add lines (catalogue product or free text),
/// see the total and which DOA tier it lands in, then save as draft or submit.
struct NewOrderView: View {
    /// Called with the created PO, or nil when it was queued to sync later.
    var onCreated: (PurchaseOrder?) -> Void

    @Environment(AppSession.self) private var session
    @Environment(SyncEngine.self) private var sync
    @Environment(\.dismiss) private var dismiss

    // One id per form, so a retried save never creates a second PO.
    @State private var externalId = UUID().uuidString
    @State private var supplier: Supplier?
    @State private var hasDeliveryDate = true
    @State private var deliveryDate = Calendar.current.date(byAdding: .day, value: 14, to: .now) ?? .now
    @State private var deliveryAddress = ""
    @State private var notes = ""
    @State private var lines: [DraftLine] = [DraftLine()]
    @State private var submitNow = true
    @State private var saving = false
    @State private var error: String?

    private var total: Decimal { lines.reduce(0) { $0 + $1.total } }
    private var validLines: [DraftLine] { lines.filter(\.isValid) }
    private var canSave: Bool { supplier != nil && !validLines.isEmpty && !saving }

    var body: some View {
        NavigationStack {
            Form {
                Section("Supplier") {
                    TypeaheadField(
                        placeholder: "Search suppliers",
                        items: session.suppliers,
                        selection: $supplier,
                        searchText: { [$0.name, $0.code, $0.city, $0.country].compactMap { $0 }.joined(separator: " ") },
                        title: \.name,
                        subtitle: { [$0.code, $0.location, $0.paymentTerms].compactMap { $0 }.joined(separator: " · ") })
                }

                Section {
                    ForEach($lines) { $line in
                        LineEditor(line: $line, products: session.products)
                    }
                    .onDelete { lines.remove(atOffsets: $0) }
                    Button { lines.append(DraftLine()) } label: {
                        Label("Add line", systemImage: "plus.circle")
                    }
                } header: {
                    Text("Line items")
                } footer: {
                    Text("Search for a product to fill in its list price, or leave it blank and type a description.")
                }

                Section("Total") {
                    LabeledContent("PO total") {
                        Text(Fmt.money(total)).font(.headline).monospacedDigit()
                    }
                    if let tier = session.doa?.tier(for: total) {
                        LabeledContent("DOA tier", value: tier.label)
                        if let approver = likelyApprover(level: tier.level) {
                            Text("Needs an approver with DOA level \(tier.level) or higher, e.g. \(approver).")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }

                Section("Delivery") {
                    Toggle("Expected delivery date", isOn: $hasDeliveryDate)
                    if hasDeliveryDate {
                        DatePicker("Date", selection: $deliveryDate, in: Date.now..., displayedComponents: .date)
                    }
                    TextField("Delivery address", text: $deliveryAddress, axis: .vertical)
                        .lineLimit(2...4)
                    TextField("Notes", text: $notes, axis: .vertical)
                        .lineLimit(2...6)
                }

                if !sync.isOnline {
                    Section {
                        Label("You're offline. The PO will be saved on this device and sent to Salesforce automatically when you're back online.",
                              systemImage: "wifi.slash")
                            .font(.footnote)
                    }
                }

                Section {
                    Toggle("Submit for approval now", isOn: $submitNow)
                } footer: {
                    Text(submitNow
                         ? "The PO goes straight to the approver for its DOA tier."
                         : "The PO is saved as a draft you can edit in Salesforce and submit later.")
                }

                if let error {
                    Section { Text(error).foregroundStyle(.red) }
                }
            }
            .navigationTitle("New Purchase Order")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if saving {
                        ProgressView()
                    } else {
                        Button(sync.isOnline ? (submitNow ? "Submit" : "Save") : "Save offline") { Task { await save() } }
                            .disabled(!canSave)
                    }
                }
            }
            .interactiveDismissDisabled(saving)
            .task { if session.suppliers.isEmpty { await session.reload() } }
            .overlay {
                if session.suppliers.isEmpty && !sync.isOnline {
                    ContentUnavailableView("No suppliers on this device", systemImage: "wifi.slash",
                        description: Text("Connect once so the app can download suppliers and products, then you can raise POs offline."))
                        .background(.background)
                }
            }
        }
    }

    private func likelyApprover(level: Int) -> String? {
        session.doa?.users
            .filter { $0.doaLevel >= level }
            .min { $0.doaLevel < $1.doaLevel }?
            .name
    }

    private func save() async {
        guard let supplier else { return }
        saving = true
        defer { saving = false }
        let body = NewPurchaseOrder(
            externalId: externalId,
            supplierId: supplier.id,
            expectedDeliveryDate: hasDeliveryDate ? Fmt.apiDay(deliveryDate) : nil,
            deliveryAddress: deliveryAddress.trimmed.nilIfEmpty,
            notes: notes.trimmed.nilIfEmpty,
            lines: validLines.map { $0.apiLine(poExternalId: externalId) },
            submitForApproval: submitNow)
        guard sync.isOnline else { return queue(body, supplier: supplier) }
        do {
            let created = try await PurchasingAPI.shared.create(body)
            onCreated(created)
            dismiss()
        } catch is OfflineError {
            // Lost the connection while saving: keep it for later. Same
            // externalId, so it can't be created twice if the first call landed.
            queue(body, supplier: supplier)
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func queue(_ body: NewPurchaseOrder, supplier: Supplier) {
        sync.enqueue(body, supplierName: supplier.name, total: total)
        onCreated(nil)
        dismiss()
    }
}

/// A line being edited in the new-PO form.
struct DraftLine: Identifiable, Equatable {
    let id = UUID()
    var product: Product?
    var description = ""
    var quantity: Decimal = 1
    var unitOfMeasure = "Each"
    var unitPrice: Decimal?

    static let units = ["Each", "Box", "Hour", "Day", "Kg", "Litre", "Metre"]

    var total: Decimal { quantity * (unitPrice ?? 0) }
    var isValid: Bool {
        (product != nil || !description.trimmed.isEmpty) && quantity > 0 && (unitPrice ?? -1) >= 0
    }

    func apiLine(poExternalId: String) -> LineItem {
        LineItem(
            externalId: "\(poExternalId)-\(id.uuidString.prefix(8))",
            productId: product?.id,
            description: description.trimmed.nilIfEmpty,
            quantity: quantity,
            unitOfMeasure: unitOfMeasure,
            unitPrice: unitPrice)
    }

    static func == (a: DraftLine, b: DraftLine) -> Bool { a.id == b.id }
}

private struct LineEditor: View {
    @Binding var line: DraftLine
    let products: [Product]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TypeaheadField(
                placeholder: "Search products (or leave blank)",
                items: products,
                selection: Binding(
                    get: { line.product },
                    set: { product in
                        line.product = product
                        if let price = product?.unitPrice { line.unitPrice = price }
                    }),
                searchText: { [$0.name, $0.code].compactMap { $0 }.joined(separator: " ") },
                title: \.name,
                subtitle: { p in
                    [p.code, p.unitPrice.map { Fmt.money($0) }].compactMap { $0 }.joined(separator: " · ")
                })
            TextField(line.product == nil ? "Description" : "Description (optional)", text: $line.description)
            HStack {
                TextField("Qty", value: $line.quantity, format: .number)
                    .keyboardType(.decimalPad)
                    .frame(maxWidth: 70)
                Picker("Unit", selection: $line.unitOfMeasure) {
                    ForEach(DraftLine.units, id: \.self) { Text($0) }
                }
                .labelsHidden()
                Spacer()
                TextField("Unit price", value: $line.unitPrice, format: .number.precision(.fractionLength(0...2)))
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: 120)
            }
            HStack {
                Spacer()
                Text(Fmt.money(line.total)).font(.caption).foregroundStyle(.secondary).monospacedDigit()
            }
        }
        .padding(.vertical, 4)
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
