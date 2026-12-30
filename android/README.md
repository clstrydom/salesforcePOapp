# Purchase Orders: Android app

Native Android app (Kotlin, Jetpack Compose, Salesforce Mobile SDK 14.0.1), the
counterpart of the iPhone app in `ios/`. It uses the same Apex REST API and the
same `PO Mobile` External Client App, so nothing in Salesforce had to change.

Runs on Android 12 (API 31) and newer, the minimum for Mobile SDK 14.

## What it does

- **Sign in** with Salesforce in the phone's browser (OAuth with PKCE). The Mobile SDK stores the tokens encrypted.
- **Orders**: your POs or all POs, search, pull to refresh, PO detail with supplier (call, email), line items, DOA tier and approver.
- **New PO**: type-ahead search for suppliers and products (7 matches at a time), free-text lines, live total and DOA tier, save as draft or submit.
- **Approvals**: POs waiting on you, with a count on the tab. Approve or reject with comments. Approve is only offered when your DOA level covers the PO; Salesforce enforces it regardless.
- **Lifecycle**: submit, back to draft, mark ordered, mark received, cancel.
- **Offline**: lists, PO details, suppliers and products are saved on the device. A PO raised offline is queued and sent when the network returns while the app is running, when the app is next opened, or on "Sync now". Approvals and status changes need a connection.

A queued PO keeps one `externalId` through every retry and the create endpoint is
idempotent on it, so a dropped connection never creates a PO twice. If Salesforce
can't be reached (or answers 401, 429, 502, 503 or 504) the PO keeps waiting. If
Salesforce refuses it, it is marked failed with the server's message, to retry or
discard on the Sync screen.

## Build and run

Open the `android/` folder in Android Studio and press Run. On the command line:

```bash
cd android
./gradlew assembleDebug        # app/build/outputs/apk/debug/app-debug.apk
./gradlew testDebugUnitTest    # tests; pictures of each screen in app/build/screenshots
```

`LiveOrgTest` is skipped unless `PO_LIVE_URL` (the org's My Domain URL) and
`PO_LIVE_TOKEN` (an access token) are set. It creates one PO in that org and
leaves it Cancelled.

There is no release signing yet: a Play Store or company release needs its own key.

## Configuration

| Setting | Where |
| --- | --- |
| Login host (the org's My Domain) | `app/src/main/res/xml/servers.xml` |
| Consumer key, callback URL, scopes | `app/src/main/res/values/bootconfig.xml` |
| Currency amounts are shown in | `po_currency` in `bootconfig.xml` |
| Callback scheme (`poapp`) | the `LoginActivity` intent filter in `AndroidManifest.xml` |

A consumer key is not a secret (public client with PKCE). Each org that gets the
External Client App issues its own: see `ios/README.md` for how to read it.

## Code map

| File | Purpose |
| --- | --- |
| `POApplication.kt`, `MainActivity.kt` | SDK start-up, sign-in, one session per user |
| `data/PurchasingApi.kt` | the Apex REST endpoints and their errors |
| `data/SalesforceTransport.kt` | sends requests through the SDK's `RestClient` |
| `data/AppSession.kt` | cached reads, reference data, refresh signals |
| `data/SyncEngine.kt` | the outbox of POs raised offline |
| `ui/` | one file per screen, plus shared components |
