# Equitensa Flutter App

Native Flutter app for the Equitensa PAY and FINANCE workspaces.
Uses the same accounts, companies and API as the Equitensa web application.

## Toolchain

Flutter **3.50.4**, Dart **3.14**, Material UI **1.11.0** and Cupertino UI **1.1.6**.
The Flutter version is pinned in [.fvmrc](./.fvmrc). Use FVM or a matching SDK
when running the commands below. Android uses Gradle 9.5 and AGP 9.3.1.
The temporary design compatibility bridge keeps the legacy chart dependency themed.

## First run on a Mac / Xcode

Close Xcode, pull the latest project, and double-click [Prepare iOS.command](./Prepare%20iOS.command).
It uses the pinned Flutter SDK or downloads that SDK from the official Flutter repository
into the user's cache. It prepares iOS artifacts, resolves plugins and regenerates local
paths before opening the Xcode workspace. Xcode must be installed with first-launch setup
completed and its Command Line Tools selected. Choose Runner and an iPhone Simulator, then Run.
For a physical device, also configure your signing team and Developer Mode.

If Finder cannot execute the launcher, run `bash "Prepare iOS.command"` from the project root.
To point to a backend running on another computer, run
`API_BASE=https://YOUR_STAGING_HOST bash "Prepare iOS.command"` instead. The launcher does not start
the backend. A simulator's localhost is the Mac; a real iPhone's localhost is the phone.

An Xcode shell error 127 needs the preceding error line to diagnose. One possible cause
after copying the Windows project is a generated Flutter configuration containing Windows
SDK paths. The launcher rewrites those generated files; do not copy the Windows SDK or
its generated configuration to the Mac. This preparation still requires a macOS build
to validate iOS compilation and device behavior.

## Mobile authentication and test setup

Use Flutter 3.50.4. Native release builds always use https://equitensa.de.
Set API_BASE to an HTTPS origin without a trailing slash for debug staging only.
Germany is the only supported company country. Foreign invoice recipients remain valid.

Open the Flutter project root in Android Studio. Use **Equitensa DE** for debugging
or **Equitensa DE Live** on a physical Android device for a signed release.
Both configurations target production. Use a dedicated test account.
Before signing in, check that GET /api/v1/me without credentials returns 401 AUTH_REQUIRED.
404 MOBILE_DISABLED means the operator must enable the mobile service on the server.

Android release signing reads ~/.android/equitensa/key.properties or the file named
by EQUITENSA_SIGNING_PROPERTIES. Set storeFile relative to that file, keyAlias,
storePassword and optionally keyPassword. Back up the entire signing directory
securely outside Git. For an existing Play listing verify the upload certificate
against Play Console before uploading. Debug and release signatures differ.
Build with `flutter build appbundle --release` and `flutter build apk --release`.
The backend requires migration 017 and EQUITENSA_MOBILE=1. Use synthetic data for testing.

1. In the web checkout run node scripts/mobile-lab.mjs. Use the temporary account printed there.
2. On Android connect a debug device via USB and run adb reverse tcp:3107 tcp:3107.
3. In this checkout run flutter run --dart-define=API_BASE=http://127.0.0.1:3107.
4. Sign in with the native form. Approve only the requested company, then verify the app opens.
5. Check background/resume, cold start, logout, failed approval, and isolation between companies.
6. Stop the lab with Ctrl+C. Its in-memory accounts and test records are temporary.

For the Dart client and local Express integration test run flutter test --dart-define=MOBILE_LAB=../EU-Pay-Transparency-Directive test/mobile_session_test.dart with port 3107 free.

Mobile uses a temporary in-memory session for native email sign-in, email verification and device approval. It exchanges an authorization code with S256 PKCE, client equitensa-flutter and callback eu.equitensa.equitensa:/oauth2redirect.
Tokens are stored in OS secure storage. Protected calls use /api/v1 and Bearer authentication. Web and legacy fixtures retain their cookie flow.
Registration, plan selection and password recovery forms run in Flutter. The native subscription screen collects contract details, displays the final price and requests explicit order confirmation. Invoice orders stay in Flutter. Stripe Checkout and payment method updates use a secure in-app browser, then reload the server status on resume. Account security and retention management use authenticated device routes. Selection alone does not grant paid access.
Native Pay uploads stream in chunks up to a total of 1 GiB. Transfers interrupted by app termination must be restarted.
Before release, verify platform links and signing on real iOS and Android devices. No hosted environment is provisioned by this project.

## Workspace features

Native Pay now includes the import and report workflow, job evaluation, reviews, approvals,
monthly payroll, information rights, pay criteria, national reports, employer evidence,
HR connector review, salary simulations, AVV history and subscription summaries. Native Finance includes the product catalogue, bank CSV
reconciliation, recurring drafts, receivables, document delivery records, original files,
advanced designs, confirmed issuance, email delivery, reminders and accounting transfers. Contacts use all 249 ISO recipient countries independently
of the German issuer market.

See [web feature inventory and backend limitations](./docs/web-parity.md).

## UI

Original brand asset, native launch screens/app icons and bundled Inter font.
Three swipeable introduction pages with skip and login actions. Registration
matches the web form: company first, business email, password, reporting country.
Responsive graphite account screens, password visibility/strength, server errors,
and floating Finance/Pay navigation with the create action centered between tabs.
Pushed iOS pages support the native back gesture.

Appearance offers explicit light and dark modes, with the preference saved locally.
The header toggles appearance directly; the language menu offers German and English. The app remembers the selection on the device
without changing the registered reporting country.
Switch it from the auth header, workspace header or Account settings. Documents
retain their paper colors in both modes. Returning to the app and pull-to-refresh
re-read shared backend data without replaying mutations.
Invoice rendering retains the web document templates and server totals.

## Mobile integration checks

Use Firmen & Tools in each workspace to switch company or manage team access.
Pay and Finance have independent selections. Switching company invalidates pending responses.
Review connector data and match the annual file by personnel number before starting the standard Pay import.
The simulation is local and discarded on refresh. Subscription actions use the same contract and plan checks as web checkout.

For the loopback integration suite, run the following in PowerShell with the web repository installed alongside this app.

    flutter test --no-pub --dart-define=MOBILE_LAB="$env:USERPROFILE\EU-Pay-Transparency-Directive" test/mobile_session_test.dart test/workspace_parity_test.dart test/app_test.dart test/appearance_test.dart test/pay_readiness_test.dart test/parity_ui_test.dart

Before enabling live use, test with a dedicated tenant and test mailboxes. Verify company switching, account permissions, invoice validation, SMTP delivery, reminders, provider transfers and duplicate prevention. Verify login callback and revocation on both platforms.

## Validation

- flutter analyze --no-pub
- flutter test
- flutter build web --release --no-pub
- flutter build apk --debug

iOS builds require macOS with Xcode and Apple signing configuration. The Android
debug manifest allows the local HTTP backend; release configuration requires HTTPS.

Live tests use localhost:3000 and skip if unavailable. The registration check only
creates a synthetic account when /api/health reports demo mode.


### Mobile release 0.1.4

Deploy the matching server revision with mobile enabled before installing the updated app. The new device endpoints use the existing billing, contract, retention and account services. The Android package is `eu.equitensa.equitensa`. Register the Android OAuth client with the SHA-1 fingerprints for each distribution certificate in the same Google project as the web client configured in Admin. Google sign-in appears when the server returns the public client ID at `/api/auth/google/device`. Client secrets stay on the server.

For iOS, register an iOS OAuth client for the Runner bundle identifier. Add its reversed client ID as an additional CFBundleURLSchemes entry in ios/Runner/Info.plist and build with `--dart-define=GOOGLE_IOS_CLIENT_ID=...`. Without that configuration Google sign-in stays hidden on iOS.

Check login and registration using both a linked and an unlinked Google account. Test second-factor verification and revocation on a second device. Verify Stripe checkout, cancellation, invoice delivery and subscription status with a configured staging environment before distribution. The app trusts the server order status, never the Stripe return URL.
