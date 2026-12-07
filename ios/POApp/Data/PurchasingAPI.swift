import Foundation
import SalesforceSDKCore

/// Async wrapper over the org's Apex REST endpoints:
///   /services/apexrest/v1/purchase-orders/...   (PurchaseOrderApi)
///   /services/apexrest/v1/purchasing/...        (PurchasingApi)
/// RestClient adds the bearer token and refreshes it on a 401.
final class PurchasingAPI {
    static let shared = PurchasingAPI()

    private let decoder = JSONDecoder()
    private let encoder = JSONEncoder()

    // MARK: - Reference data

    func me() async throws -> CurrentUser { try await send(.GET, "/v1/purchasing/me") }
    func doa() async throws -> DoaTable { try await send(.GET, "/v1/purchasing/doa") }
    func suppliers() async throws -> [Supplier] { try await send(.GET, "/v1/purchasing/suppliers") }
    func products() async throws -> [Product] { try await send(.GET, "/v1/purchasing/products") }

    // MARK: - Purchase orders

    func orders(view: OrderView) async throws -> [PurchaseOrder] {
        try await send(.GET, "/v1/purchase-orders", query: ["view": view.rawValue])
    }

    /// POs waiting on the current user's approval.
    func ordersToApprove() async throws -> [PurchaseOrder] {
        try await send(.GET, "/v1/purchase-orders", query: ["view": "toApprove"])
    }

    func order(id: String) async throws -> PurchaseOrder {
        try await send(.GET, "/v1/purchase-orders/\(id)")
    }

    /// Creates a PO with its lines in one call. Idempotent by externalId, so a
    /// retry after a dropped connection returns the PO created the first time.
    func create(_ po: NewPurchaseOrder) async throws -> PurchaseOrder {
        try await send(.POST, "/v1/purchase-orders", body: try encoder.encode(po))
    }

    func submit(id: String, comments: String?) async throws -> PurchaseOrder {
        try await action(id, "submit", ["comments": comments])
    }

    func approve(id: String, comments: String?) async throws -> PurchaseOrder {
        try await action(id, "approve", ["comments": comments])
    }

    func reject(id: String, comments: String?) async throws -> PurchaseOrder {
        try await action(id, "reject", ["comments": comments])
    }

    /// Manual lifecycle move: Ordered, Partially Received, Received, Cancelled,
    /// or Draft (from Rejected).
    func setStatus(id: String, _ status: POStatus) async throws -> PurchaseOrder {
        try await action(id, "status", ["status": status.rawValue])
    }

    // MARK: - Transport

    private func action(_ id: String, _ verb: String, _ body: [String: String?]) async throws -> PurchaseOrder {
        let data = try JSONSerialization.data(withJSONObject: body.compactMapValues { $0 })
        return try await send(.POST, "/v1/purchase-orders/\(id)/\(verb)", body: data)
    }

    private func send<T: Decodable>(
        _ method: RestRequest.Method,
        _ path: String,
        query: [String: String]? = nil,
        body: Data? = nil
    ) async throws -> T {
        let request = RestRequest(method: method, path: path, queryParams: query)
        request.endpoint = "/services/apexrest"   // Apex REST, not /services/data
        if let body {
            request.setCustomRequestBodyData(body, contentType: "application/json")
        }

        let response: RestResponse
        do {
            response = try await RestClient.shared.send(request: request)
        } catch let error as RestClientError {
            #if DEBUG
            print("PurchasingAPI \(method.rawValue) \(path) failed:\n\(String(describing: error))")
            #endif
            if Self.isConnectivity(error) { throw OfflineError() }
            throw Self.readable(error)
        } catch let error as URLError {
            throw OfflineError(underlying: error.localizedDescription)
        }

        let data = response.asData()
        if let err = try? decoder.decode(APIErrorBody.self, from: data), let message = err.message {
            throw APIError(message: message)
        }
        return try decoder.decode(T.self, from: data)
    }

    /// True when the request never got an HTTP answer: no network, DNS or TLS
    /// failure, timeout, connection lost. Such requests are safe to retry later.
    static func isConnectivity(_ error: RestClientError) -> Bool {
        guard case let .apiFailed(_, underlying, urlResponse) = error, urlResponse == nil else { return false }
        let ns = underlying as NSError
        if ns.domain == NSURLErrorDomain { return true }
        if let inner = ns.userInfo[NSUnderlyingErrorKey] as? NSError, inner.domain == NSURLErrorDomain { return true }
        return false
    }

    /// Turns an SDK error into the server's own message where there is one:
    /// {"errorCode","message"} from the Apex classes, or the standard
    /// [{"errorCode","message"}] array from the platform.
    private static func readable(_ error: RestClientError) -> Error {
        guard case let .apiFailed(response, underlying, _) = error else { return error }
        var payload: Any? = response
        if let data = response as? Data {
            payload = try? JSONSerialization.jsonObject(with: data)
            if payload == nil, let text = String(data: data, encoding: .utf8), !text.isEmpty {
                return APIError(message: text)
            }
        } else if let text = response as? String,
                  let data = text.data(using: .utf8) {
            payload = (try? JSONSerialization.jsonObject(with: data)) ?? text
        }
        if let dict = payload as? [String: Any], let message = dict["message"] as? String {
            return APIError(message: message)
        }
        if let list = payload as? [[String: Any]], let message = list.first?["message"] as? String {
            return APIError(message: message)
        }
        if let text = payload as? String, !text.isEmpty {
            return APIError(message: text)
        }
        return underlying
    }
}
