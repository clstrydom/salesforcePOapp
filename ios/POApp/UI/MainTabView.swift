import SwiftUI

struct MainTabView: View {
    @Environment(AppSession.self) private var session
    @Environment(SyncEngine.self) private var sync
    @Environment(\.scenePhase) private var scenePhase
    @State private var approvalCount = 0

    var body: some View {
        TabView {
            NavigationStack {
                OrderListView()
            }
            .tabItem { Label("Orders", systemImage: "doc.text") }

            NavigationStack {
                ApprovalsView(count: $approvalCount)
            }
            .tabItem { Label("Approvals", systemImage: "checkmark.seal") }
            .badge(approvalCount)
        }
        // Keep the Approvals badge current even before that tab is opened.
        .task(id: session.ordersVersion) {
            if let pending = try? await PurchasingAPI.shared.ordersToApprove() {
                approvalCount = pending.count
            } else if let cached = session.cached([PurchaseOrder].self, "orders-toApprove") {
                approvalCount = cached.count
            }
        }
        // Send queued POs whenever the app comes back to the foreground.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await sync.syncNow() } }
        }
        // A queued PO reached Salesforce: refresh lists.
        .onChange(of: sync.syncedVersion) { _, _ in session.ordersChanged() }
        // Back online: refresh suppliers/products and lists.
        .onChange(of: sync.isOnline) { _, online in
            if online { Task { await session.reload(); session.ordersChanged() } }
        }
        .overlay(alignment: .top) {
            if let error = session.loadError {
                ErrorBanner(message: error) { Task { await session.reload() } }
            }
        }
    }
}

/// Dismissable error strip with a retry action.
struct ErrorBanner: View {
    let message: String
    var retry: (() -> Void)?

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
            Text(message).font(.footnote).frame(maxWidth: .infinity, alignment: .leading)
            if let retry {
                Button("Retry", action: retry).font(.footnote.weight(.semibold))
            }
        }
        .padding(10)
        .foregroundStyle(.white)
        .background(RoundedRectangle(cornerRadius: 10).fill(.red.gradient))
        .padding(.horizontal)
    }
}
