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
                        Task { @MainActor in isAuthenticated = true }
                    }
                } else {
                    session = AppSession()
                    isAuthenticated = true
                }
            }
        })
        AuthHelper.loginIfRequired {
            Task { @MainActor in isAuthenticated = true }
        }
    }
}

/// Per-user data shared across screens: who I am, my DOA level, the DOA table,
/// and the supplier and product pick lists.
@Observable
@MainActor
final class AppSession {
    var me: CurrentUser?
    var doa: DoaTable?
    var suppliers: [Supplier] = []
    var products: [Product] = []
    var loadError: String?
    /// Bumped after any change to a PO so every list reloads.
    var ordersVersion = 0

    private var loaded = false

    func loadIfNeeded(api: PurchasingAPI = .shared) async {
        guard !loaded else { return }
        await reload(api: api)
    }

    func reload(api: PurchasingAPI = .shared) async {
        do {
            async let m = api.me()
            async let d = api.doa()
            async let s = api.suppliers()
            async let p = api.products()
            me = try await m
            doa = try await d
            suppliers = try await s
            products = try await p
            loaded = true
            loadError = nil
        } catch {
            loadError = error.localizedDescription
        }
    }

    func ordersChanged() { ordersVersion += 1 }
}
