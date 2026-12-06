import SwiftUI
import SalesforceSDKCore

/// Toolbar avatar with the user's initials. Tap for name, DOA level, the
/// connected org, the app version, and sign out.
struct AccountBadge: View {
    @State private var showInfo = false

    private var account: UserAccount? { UserAccountManager.shared.currentUserAccount }

    var body: some View {
        Button { showInfo = true } label: {
            Text(initials)
                .font(.caption.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(Circle().fill(Color.accentColor))
        }
        .accessibilityLabel("Account")
        .popover(isPresented: $showInfo) {
            AccountInfoCard(account: account)
                .presentationCompactAdaptation(.popover)
        }
    }

    private var initials: String {
        let name = account?.idData.displayName ?? ""
        let letters = name.split(separator: " ").prefix(2).compactMap(\.first)
        let result = String(letters).uppercased()
        return result.isEmpty ? "?" : result
    }
}

private struct AccountInfoCard: View {
    let account: UserAccount?
    @Environment(AppSession.self) private var session

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(account?.idData.displayName ?? "Signed in").font(.headline)
            if let email = account?.idData.email, !email.isEmpty {
                Label(email, systemImage: "envelope").font(.subheadline).foregroundStyle(.secondary)
            }
            if let me = session.me {
                Label("DOA level \(me.doaLevel)", systemImage: "checkmark.seal").font(.subheadline)
            }
            Divider()
            Label(serverHost, systemImage: "server.rack").font(.subheadline)
            Label("Version \(appVersion)", systemImage: "info.circle")
                .font(.subheadline).foregroundStyle(.secondary)
            Divider()
            Button(role: .destructive) {
                UserAccountManager.shared.logout()
            } label: {
                Label("Sign out", systemImage: "rectangle.portrait.and.arrow.right")
            }
        }
        .padding()
        .frame(minWidth: 260, alignment: .leading)
    }

    private var serverHost: String {
        guard let url = account?.credentials.instanceUrl else { return "–" }
        return url.host() ?? url.absoluteString
    }

    private var appVersion: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(short) (\(build))"
    }
}
