import SwiftUI

/// Raise a PO: pick a supplier, add lines (catalogue product or free text),
/// see the total and which DOA tier it lands in, then save as draft or submit.
struct NewOrderView: View {
    var onCreated: (PurchaseOrder) -> Void

    @Environment(AppSession.self) private var session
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
                    NavigationLink {
                        SupplierPicker(suppliers: session.suppliers, selection: $supplier)
                    } label: {
                        if let supplier {
                            VStack(alignment: .leading) {
                                Text(supplier.name)
                                if let detail = [supplier.code, supplier.location].compactMap({ $0 }).joined(separator: " · ").nilIfEmpty {
                                    Text(detail).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        } else {
                            Text("Choose a supplier").foregroundStyle(.secondary)
                        }
                    }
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
                    Text("Pick a product to fill in its list price, or type a description.")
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
                        Button(submitNow ? "Submit" : "Save") { Task { await save() } }
                            .disabled(!canSave)
                    }
                }
            }
            .interactiveDismissDisabled(saving)
            .task { if session.suppliers.isEmpty { await session.reload() } }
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
        do {
            let created = try await PurchasingAPI.shared.create(body)
            onCreated(created)
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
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
            Picker("Product", selection: Binding(
                get: { line.product?.id ?? "" },
                set: { id in
                    line.product = products.first { $0.id == id }
                    if let price = line.product?.unitPrice { line.unitPrice = price }
                })) {
                Text("None (free text)").tag("")
                ForEach(products) { p in Text(p.name).tag(p.id) }
            }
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

/// Searchable list of active suppliers.
struct SupplierPicker: View {
    let suppliers: [Supplier]
    @Binding var selection: Supplier?
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""

    private var filtered: [Supplier] {
        let term = search.trimmed
        guard !term.isEmpty else { return suppliers }
        return suppliers.filter {
            $0.name.localizedCaseInsensitiveContains(term)
                || ($0.code ?? "").localizedCaseInsensitiveContains(term)
                || ($0.city ?? "").localizedCaseInsensitiveContains(term)
        }
    }

    var body: some View {
        List(filtered) { s in
            Button {
                selection = s
                dismiss()
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(s.name).foregroundStyle(.primary)
                        Text([s.code, s.location, s.paymentTerms].compactMap { $0 }.joined(separator: " · "))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if s.id == selection?.id { Image(systemName: "checkmark").foregroundStyle(.tint) }
                }
            }
        }
        .overlay {
            if suppliers.isEmpty {
                ContentUnavailableView("No active suppliers", systemImage: "building.2")
            }
        }
        .searchable(text: $search, prompt: "Name, code or city")
        .navigationTitle("Supplier")
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
