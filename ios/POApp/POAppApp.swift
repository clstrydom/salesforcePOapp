import SwiftUI
import SalesforceSDKCore

/// The SDK must be initialised in an app delegate before any UI appears.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        SalesforceManager.initializeSDK()
        // Plain OAuth refresh_token grant. Hybrid auth mints web-session cookies
        // (only needed for Salesforce-hosted web views) and asks for web scopes
        // that the External Client App doesn't grant.
        SalesforceManager.shared.useHybridAuthentication = false
        // Consumer key, callback and scopes come from bootconfig.plist; the login
        // host (the org's My Domain) from Info.plist SFDCOAuthLoginHost.
        #if !DEBUG
        // Release builds are locked to the configured My Domain (no gear icon).
        let loginConfig = SalesforceLoginViewControllerConfig()
        loginConfig.showsSettingsIcon = false
        UserAccountManager.shared.loginViewControllerConfig = loginConfig
        #endif
        return true
    }
}

@main
struct POAppApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}
