# Purchase Orders: iOS app

Native iPhone/iPad app (Swift, SwiftUI, Salesforce Mobile SDK 13.2.1 via SPM) on
top of the same Apex REST API as the React UI.

## What it does (v1)

- **Sign in** with Salesforce (OAuth + PKCE through the `PO Mobile` External Client App). Tokens stay in the keychain.
- **Orders** tab: your POs or all POs, search, pull to refresh, PO detail with supplier, line items, DOA tier and approver.
- **New PO**: pick a supplier, add lines (catalogue product with its list price, or free text), live total and DOA tier preview, save as draft or submit straight away. Creates are idempotent (`externalId`), so a retry never makes a second PO.
- **Approvals** tab: POs waiting on you, with a badge count. Approve or reject by swipe or from the detail screen, with comments. Approve is only offered when your DOA level covers the PO; the server enforces it regardless.
- Lifecycle buttons: submit, back to draft, mark ordered, mark received, cancel.
- **Offline**: raise a PO with no connection. It is saved on the device (outbox) and sent automatically when the network returns, when the app comes to the foreground, or on "Sync now". Lists, PO details, suppliers, products and the DOA table are cached per user, so the app opens and browses offline (with a "saved data from ..." note). A banner shows Offline / waiting / syncing / failed; the cloud icon opens a Sync screen with every queued PO, its state, attempts and Salesforce's error message, plus Retry and Discard. Approvals and status changes need a connection.

### How sync works

Queued POs go through the same `POST /v1/purchase-orders` call as online ones, so DOA routing and validation run in one Salesforce transaction. Each PO carries a fixed `externalId`; the endpoint is idempotent on it, so a retry after a dropped connection can never create a duplicate. A failure with no HTTP answer (offline, timeout) leaves the PO waiting; an answer that refuses the PO (validation, no approver with enough DOA) marks it failed with the message and it waits for Retry or Discard. MobileSync/SmartStore weren't used because they sync records one by one, which would bypass the API's single-transaction create + submit.

## Build

Open `ios/POApp.xcodeproj` in Xcode 16+, pick an iPhone simulator and press Cmd-R.
The project is committed, so XcodeGen is optional. To regenerate it from
`project.yml` instead (adds the consumer-key build script for other orgs):

```bash
cd ios
xcodegen generate          # creates POApp.xcodeproj (gitignored)
open POApp.xcodeproj       # pick an iPhone simulator, Cmd-R
```

For a real device, set your team in Signing & Capabilities (or `DEVELOPMENT_TEAM` in `project.yml`).

## Configuration

`project.yml` holds the per-org settings:

| Setting | Value (dev org) | Goes to |
| --- | --- | --- |
| `SF_LOGIN_HOST` | `orgfarm-86b1168179-dev-ed.develop.my.salesforce.com` | `Info.plist` `SFDCOAuthLoginHost` |
| `SF_CONSUMER_KEY` | the dev org's `PO Mobile` ECA key | bundled `bootconfig.plist` (post-build script) |
| `SF_OAUTH_SCHEME` | `poapp` | URL scheme + `poapp://oauth/callback` |

A consumer key is not a secret here (public client with PKCE). Each org that
gets the ECA issues its own key: after deploying to a new org, retrieve
`ExtlClntAppGlobalOauthSettings:PO_Mobile_glbloauth` and copy its
`consumerKey` into `project.yml`. Debug builds keep the login screen's gear icon
so you can switch org on the device; Release builds lock the host.

## Salesforce side

- `force-app/main/default/externalClientApps/PO_Mobile.eca-meta.xml` plus its OAuth
  settings and policy: callback `poapp://oauth/callback`, scopes Basic/Api/RefreshToken,
  PKCE required, no secret for web server or refresh flows, all users may
  self-authorise, refresh token valid until revoked, IP restrictions relaxed.
- Users need the `Purchasing_User` (or `Purchasing_Admin`) permission set for the
  Apex REST classes and objects, and a `DOA Level` on their User record to approve.

## Code map

| File | Purpose |
| --- | --- |
| `POApp/POAppApp.swift` | SDK bootstrap (app delegate) |
| `POApp/Data/PurchasingAPI.swift` | async wrapper over `/services/apexrest/v1/...`, server error messages surfaced |
| `POApp/Data/Models.swift` | DTOs matching `PurchaseOrderApi` / `PurchasingApi` |
| `POApp/UI/RootView.swift` | auth gate + per-user session cache (me, DOA table, suppliers, products) |
| `POApp/UI/OrderListView.swift`, `OrderDetailView.swift`, `NewOrderView.swift`, `ApprovalsView.swift` | screens |
