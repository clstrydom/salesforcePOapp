import SwiftUI
import SalesforceSDKCore

/// Gates the app on Salesforce auth. With no current user the SDK shows its
/// login screen (the org's My Domain page); tokens stay in the keychain after.
struct RootView: View {
    @State private var isAuthenticated = false
    @State private var session = AppSession()

    var body: some View {
        Group {
            if isAuthenticated {
                MainTabView()
                    .environment(session)
                    .environment(session.sync)
                    .task { await session.loadIfNeeded() }
            } else {
                ProgressView("Signing in…")
            }
        }
        .task { bootstrapAuth() }
    }

    private func bootstrapAuth() {
        // Fires on logout, on an admin revoking the token (refresh rejected),
        // and on user switch. On logout drop the per-user caches and show the
        // login screen again.
        AuthHelper.registerBlock(forCurrentUserChangeNotifications: {
            Task { @MainActor in
                if UserAccountManager.shared.currentUserAccount == nil {
                    session = AppSession()
                    isAuthenticated = false
                    AuthHelper.loginIfRequired {
                        Task { @MainActor in
                            session = AppSession()
                            isAuthenticated = true
                        }
                    }
                } else {
                    session = AppSession()
                    isAuthenticated = true
                }
            }
        })
        AuthHelper.loginIfRequired {
            Task { @MainActor in
                // Build the session after login so its cache is the signed-in user's.
                session = AppSession()
                isAuthenticated = true
            }
        }
    }
}

/// Per-user data shared across screens: who I am, my DOA level, the DOA table,
/// and the supplier and product pick lists. Everything is cached on the device
/// so the app opens, and a PO can be raised, without a connection.
@Observable
@MainActor
final class AppSession {
    var me: CurrentUser?
    var doa: DoaTable?
    var suppliers: [Supplier] = []
    var products: [Product] = []
    var loadError: String?
    /// When the reference data was last fetched from Salesforce.
    var refsFetchedAt: Date?
    /// Bumped after any change to a PO so every list reloads.
    var ordersVersion = 0

    let store: LocalStore
    let sync: SyncEngine
    private var loaded = false

    private struct Refs: Codable {
        var me: CurrentUser
        var doa: DoaTable
        var suppliers: [Supplier]
        var products: [Product]
    }

    init() {
        store = .forCurrentUser()
        sync = SyncEngine(store: store)
        if let cached = store.load(Cached<Refs>.self, from: "refs") {
            apply(cached.value)
            refsFetchedAt = cached.fetchedAt
        }
    }

    func loadIfNeeded(api: PurchasingAPI = .shared) async {
        guard !loaded else { return }
        await reload(api: api)
    }

    func reload(api: PurchasingAPI = .shared) async {
        guard sync.isOnline || me == nil else { return }   // offline: keep the cached copy
        do {
            async let m = api.me()
            async let d = api.doa()
            async let s = api.suppliers()
            async let p = api.products()
            let refs = Refs(me: try await m, doa: try await d, suppliers: try await s, products: try await p)
            apply(refs)
            refsFetchedAt = .now
            store.save(Cached(value: refs, fetchedAt: .now), as: "refs")
            loaded = true
            loadError = nil
        } catch is OfflineError {
            // Cached data stands; the offline banner already says why.
            loadError = me == nil ? "You're offline and nothing is cached yet. Connect once to download suppliers and products." : nil
        } catch {
            loadError = error.localizedDescription
        }
    }

    private func apply(_ refs: Refs) {
        me = refs.me
        doa = refs.doa
        suppliers = refs.suppliers
        products = refs.products
    }

    func ordersChanged() { ordersVersion += 1 }

    // MARK: - Cached reads

    /// Fetches from Salesforce and caches; when offline returns the cached copy.
    /// `fromCache` tells the caller it's showing saved data.
    func fetch<T: Codable>(_ key: String, _ call: () async throws -> T) async throws -> (value: T, fromCache: Date?) {
        // Known offline: answer from the cache at once instead of waiting for a timeout.
        if !sync.isOnline, let cached = store.load(Cached<T>.self, from: key) {
            return (cached.value, cached.fetchedAt)
        }
        do {
            let value = try await call()
            store.save(Cached(value: value, fetchedAt: .now), as: key)
            return (value, nil)
        } catch let error as OfflineError {
            if let cached = store.load(Cached<T>.self, from: key) { return (cached.value, cached.fetchedAt) }
            throw error
        }
    }

    func cached<T: Codable>(_ type: T.Type, _ key: String) -> T? {
        store.load(Cached<T>.self, from: key)?.value
    }
}
