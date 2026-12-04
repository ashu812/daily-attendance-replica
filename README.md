# Daily Attendance Replica

A Flutter replica of the audited Staff, Cashbook, and Settings app. The pilot opens on the welcome screen and uses Truecaller one-tap sign-in. Each invited account has a separate local SQLite database. The pre-login database from previous builds remains on the device. Reports open Android's PDF share sheet.

## Build

Use Flutter 3.50.1, Dart 3.14, JDK 17, and the Android SDK. Run `flutter pub get`, `flutter analyze`, and `flutter test`. Set `DAILY_ATTENDANCE_AUTH_URL` at build time. The phone test APK uses the USB configuration below and the local debug signing certificate. Use owner-managed signing for distribution.

The app can run alongside the original as `com.dailyattendance.staff_book`. Backup exports are password-encrypted files. Help opens a draft in an email app and the referral screen shares an invitation link. Hosted backup, hosted chat, and referral rewards require the owner's service integration.

## Sign-in and offline access

The first sign-in needs Truecaller and a reachable authentication service. After verification, the app keeps that account's session in the Android Keystore-backed vault and opens its local records during a temporary outage, including on a cold start. It checks the session in the background and on resume. Offline access ends at the server-issued deadline. The pilot uses an eight-hour session. Signing out or receiving a confirmed server rejection clears local access. Install this upgrade online once to migrate an older token-only session.

## USB testing

Keep the tester list outside this source folder as a private JSON file with a `numbers` array of phone numbers in international format. Run the backend with Node.js 22 or later.

    flutter build apk --release --target-platform android-arm64 --dart-define=DAILY_ATTENDANCE_AUTH_URL=http://127.0.0.1:8787
    pwsh -File pilot/run-local.ps1 -TestersFile C:\path\to\private\testers.json
    adb reverse tcp:8787 tcp:8787

Keep the backend running and use USB forwarding for first sign-in and online revalidation. The backend compares the Truecaller-verified number with the private tester list. Run `node --test pilot/server.test.mjs` to verify session persistence, expiry, logout, and allowlist changes without calling Truecaller.

In the Truecaller Developer Console, save the pilot project's consent screen and add the same invited numbers under Test Numbers. The console handles access to Truecaller's test consent flow. The local tester file controls who can enter Daily Attendance Replica. Error 40406 means Truecaller did not find the consent-screen details.

## Owner-hosted staging

Place the Node service behind an owner-managed HTTPS reverse proxy on the same host. Forward `/auth/*` and `/health` to its loopback listener. Use Node.js 22.13 or later for persistent sessions. Configure `TRUECALLER_ANDROID_CLIENT_ID`, `DAILY_ATTENDANCE_TESTERS_FILE`, `DAILY_ATTENDANCE_SESSION_DB`, and `DAILY_ATTENDANCE_TESTER_HMAC_KEY`. Keep the tester file, session database, and stable 64-character hexadecimal HMAC key in owner-controlled private storage. Use the same key across service restarts. The database stores the bearer-token digest, keyed tester fingerprint, account identifier, and expiry.

    flutter build apk --release --target-platform android-arm64 --dart-define=DAILY_ATTENDANCE_AUTH_URL=https://attendance-qa.example.com

Use the actual staging hostname and the Truecaller Android Client ID registered to the APK's package name and signing certificate. Old USB sessions must sign in again when switching to the staging endpoint. A dedicated original-app account with test data and no-charge access to Staff lets us compare both apps without going through trial billing.

## Cloudflare-hosted pilot

The Worker in `pilot/wrangler.jsonc` exposes the same sign-in endpoints over HTTPS. A SQLite-backed Durable Object stores one-time sign-in attempts and sessions. Keep the Truecaller Android client ID, a stable 64-character hexadecimal HMAC key, and the approved tester fingerprints in Cloudflare Worker secrets. The fingerprint list is a JSON array of lowercase HMAC-SHA256 digests of the full international-format phone numbers, including the leading `+`.

    wrangler deploy --config pilot/wrangler.jsonc --secrets-file /path/to/private/pilot-secrets.json
    node --test pilot/server.test.mjs pilot/hosted_auth.test.mjs

Use `TRUECALLER_ANDROID_CLIENT_ID`, `DAILY_ATTENDANCE_TESTER_HMAC_KEY`, and `DAILY_ATTENDANCE_TESTER_FINGERPRINTS` as the secret names. Build the Android APK with the resulting HTTPS origin as `DAILY_ATTENDANCE_AUTH_URL`. Keep the package and signing certificate registered for the Truecaller pilot.
