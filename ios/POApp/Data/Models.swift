import Foundation

// Mirrors the DTOs of the Apex REST classes PurchaseOrderApi and PurchasingApi.
// The server serialises with suppressApexObjectNulls, so every field that can
// be null is optional here.

struct CurrentUser: Codable {
    let id: String
    let name: String
    let doaLevel: Int
    let allowSelfApproval: Bool?
}

struct DoaTier: Codable, Identifiable {
    let level: Int
    let label: String
    let minAmount: Decimal?
    let maxAmount: Decimal?
    var id: Int { level }

    func contains(_ amount: Decimal) -> Bool {
        (minAmount.map { amount >= $0 } ?? true) && (maxAmount.map { amount <= $0 } ?? true)
    }
}

struct DoaUser: Codable, Identifiable {
    let id: String
    let name: String
    let title: String?
    let doaLevel: Int
    let managerName: String?
}

struct DoaTable: Codable {
    let tiers: [DoaTier]
    let users: [DoaUser]

    /// The tier a PO total falls into, using the same bands as DoaService.
    func tier(for amount: Decimal) -> DoaTier? {
        tiers.sorted { $0.level < $1.level }.first { $0.contains(amount) }
    }
}

struct Supplier: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let code: String?
    let contactName: String?
    let email: String?
    let phone: String?
    let city: String?
    let country: String?
    let paymentTerms: String?

    var location: String? {
        let parts = [city, country].compactMap { $0 }.filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }
}

struct Product: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let code: String?
    let unitPrice: Decimal?
}

struct LineItem: Codable, Identifiable, Hashable {
    var id: String?
    var name: String?
    var externalId: String?
    var productId: String?
    var productName: String?
    var description: String?
    var quantity: Decimal?
    var unitOfMeasure: String?
    var unitPrice: Decimal?
    var lineTotal: Decimal?
    var quantityReceived: Decimal?

    var title: String {
        productName ?? description ?? name ?? "Line"
    }
}

enum POStatus: String, CaseIterable {
    case draft = "Draft"
    case submitted = "Submitted"
    case approved = "Approved"
    case rejected = "Rejected"
    case ordered = "Ordered"
    case partiallyReceived = "Partially Received"
    case received = "Received"
    case cancelled = "Cancelled"
}

struct PurchaseOrder: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let externalId: String?
    let supplierId: String?
    let supplierName: String?
    let status: String
    let orderDate: String?
    let expectedDeliveryDate: String?
    let deliveryAddress: String?
    let notes: String?
    let totalAmount: Decimal?
    let doaTier: String?
    let requiredDoaLevel: Int?
    let approverId: String?
    let approverName: String?
    let requestedById: String?
    let requestedByName: String?
    let submittedDate: String?
    let approvedDate: String?
    let pendingWorkItemId: String?
    let canCurrentUserApprove: Bool?
    let lines: [LineItem]?

    var statusValue: POStatus? { POStatus(rawValue: status) }
    var isPending: Bool { pendingWorkItemId != nil || statusValue == .submitted }
}

/// Body for POST /v1/purchase-orders. Nil fields are left out of the JSON.
struct NewPurchaseOrder: Codable {
    var externalId: String
    var supplierId: String
    var expectedDeliveryDate: String?
    var deliveryAddress: String?
    var notes: String?
    var lines: [LineItem]
    var submitForApproval: Bool
}

/// Error body returned by the Apex REST classes.
struct APIErrorBody: Decodable {
    let errorCode: String?
    let message: String?
}

/// Error body of the standard REST API (e.g. a missing class permission).
struct SalesforceErrorBody: Decodable {
    let errorCode: String?
    let message: String?
}

/// The request could not reach Salesforce (no connection, timeout...).
struct OfflineError: LocalizedError {
    var underlying: String?
    var errorDescription: String? { "You're offline. Salesforce couldn't be reached." }
}

struct APIError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

enum OrderView: String, CaseIterable, Identifiable {
    case mine
    case all
    var id: String { rawValue }
    var title: String { self == .mine ? "Mine" : "All" }
}
