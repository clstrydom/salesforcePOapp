import Foundation
import Network
import SwiftUI

/// A PO raised on the device that hasn't reached Salesforce yet.
struct PendingOrder: Codable, Identifiable, Hashable {
    enum State: String, Codable { case waiting, sending, failed }

    var request: NewPurchaseOrder
    var supplierName: String
    var total: Decimal
    var lineCount: Int
    var createdAt: Date
    var state: State = .waiting
    var attempts = 0
    var lastAttemptAt: Date?
    /// Message from Salesforce when it refused the PO (validation, DOA, ...).
    var lastError: String?

    /// The externalId: the same id on every retry, so Salesforce never creates
    /// the PO twice (the create endpoint is idempotent by externalId).
    var id: String { request.externalId }

    static func == (a: PendingOrder, b: PendingOrder) -> Bool {
        a.id == b.id && a.state == b.state && a.attempts == b.attempts && a.lastError == b.lastError
    }
    func hash(into h: inout Hasher) { h.combine(id) }
}

/// A PO from the outbox that has since been created in Salesforce.
struct SyncedOrder: Codable, Identifiable, Hashable {
    var id: String          // Salesforce record id
    var name: String        // PO-000123
    var supplierName: String
    var syncedAt: Date
}

extension NewPurchaseOrder: Hashable {
    static func == (a: NewPurchaseOrder, b: NewPurchaseOrder) -> Bool { a.externalId == b.externalId }
    func hash(into h: inout Hasher) { h.combine(externalId) }
}

/// Watches connectivity, keeps the outbox of POs raised offline, and sends
/// them to Salesforce when the device is back online.
///
/// Rules:
/// - A connectivity failure leaves the PO waiting; it is retried automatically
///   when the network returns, when the app comes to the foreground, and on
///   "Sync now".
/// - An answer from Salesforce that refuses the PO marks it failed with the
///   server's message. It is not retried automatically; the user can retry
///   (e.g. after an admin fixes DOA levels) or discard it.
@Observable
@MainActor
final class SyncEngine {
    private(set) var isOnline = true
    private(set) var isSyncing = false
    private(set) var pending: [PendingOrder] = []
    private(set) var recentlySynced: [SyncedOrder] = []
    private(set) var lastSyncAt: Date?
    /// Last connectivity-level problem, e.g. "Salesforce couldn't be reached".
    private(set) var lastSyncProblem: String?
    /// Bumped whenever a queued PO reaches Salesforce, so lists reload.
    private(set) var syncedVersion = 0

    var failedCount: Int { pending.filter { $0.state == .failed }.count }
    var waitingCount: Int { pending.filter { $0.state != .failed }.count }

    private let store: LocalStore
    private let api: PurchasingAPI
    private let monitor = NWPathMonitor()

    init(store: LocalStore = .forCurrentUser(), api: PurchasingAPI = .shared) {
        self.store = store
        self.api = api
        pending = store.load([PendingOrder].self, from: "outbox") ?? []
        // A crash mid-send leaves "sending": treat it as waiting again.
        for i in pending.indices where pending[i].state == .sending { pending[i].state = .waiting }
        recentlySynced = store.load([SyncedOrder].self, from: "synced") ?? []
        lastSyncAt = store.load(Date.self, from: "lastSyncAt")

        monitor.pathUpdateHandler = { [weak self] path in
            let online = path.status == .satisfied
            Task { @MainActor in self?.connectivityChanged(online) }
        }
        monitor.start(queue: DispatchQueue(label: "po.network-monitor"))
    }

    deinit { monitor.cancel() }

    // MARK: - Outbox

    func enqueue(_ request: NewPurchaseOrder, supplierName: String, total: Decimal) {
        guard !pending.contains(where: { $0.id == request.externalId }) else { return }
        pending.append(PendingOrder(
            request: request, supplierName: supplierName, total: total,
            lineCount: request.lines.count, createdAt: .now))
        persist()
        Task { await syncNow() }
    }

    func retry(_ id: String) {
        guard let i = pending.firstIndex(where: { $0.id == id }) else { return }
        pending[i].state = .waiting
        pending[i].lastError = nil
        persist()
        Task { await syncNow() }
    }

    func discard(_ id: String) {
        pending.removeAll { $0.id == id }
        persist()
    }

    /// Sends every waiting PO, oldest first. Stops at the first connectivity
    /// failure (the rest would fail the same way).
    func syncNow() async {
        guard !isSyncing else { return }
        guard pending.contains(where: { $0.state == .waiting }) else {
            if isOnline { lastSyncProblem = nil }
            return
        }
        isSyncing = true
        defer { isSyncing = false; persist() }

        for id in pending.filter({ $0.state == .waiting }).map(\.id) {
            guard let i = pending.firstIndex(where: { $0.id == id }) else { continue }
            pending[i].state = .sending
            pending[i].attempts += 1
            pending[i].lastAttemptAt = .now
            let request = pending[i].request
            do {
                let created = try await api.create(request)
                let supplier = pending.first(where: { $0.id == id })?.supplierName ?? ""
                pending.removeAll { $0.id == id }
                recentlySynced.insert(SyncedOrder(id: created.id, name: created.name,
                                                  supplierName: created.supplierName ?? supplier,
                                                  syncedAt: .now), at: 0)
                recentlySynced = Array(recentlySynced.prefix(10))
                lastSyncAt = .now
                lastSyncProblem = nil
                syncedVersion += 1
            } catch is OfflineError {
                if let j = pending.firstIndex(where: { $0.id == id }) { pending[j].state = .waiting }
                lastSyncProblem = "Salesforce couldn't be reached. Will retry when you're back online."
                break
            } catch {
                if let j = pending.firstIndex(where: { $0.id == id }) {
                    pending[j].state = .failed
                    pending[j].lastError = error.localizedDescription
                }
            }
        }
    }

    // MARK: - Private

    private func connectivityChanged(_ online: Bool) {
        let cameBack = online && !isOnline
        isOnline = online
        if cameBack { Task { await syncNow() } }
    }

    private func persist() {
        store.save(pending, as: "outbox")
        store.save(recentlySynced, as: "synced")
        if let lastSyncAt { store.save(lastSyncAt, as: "lastSyncAt") }
    }
}
