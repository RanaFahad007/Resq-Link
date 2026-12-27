# ResQLink Showcase

This standalone Flutter app is an offline FYP demonstration. Install ResQLink-Showcase.apk on Android 7 or later. It has a separate app ID so earlier connected builds can stay installed.

## Present the app

1. Tap Skip, select Patient and tap Login with empty fields.
2. Choose Request ambulance, pick a destination and tap Confirm pickup. Note the request ID.
3. Go back to Home. Tap Switch role, choose Ambulance Driver, tap Login and open the matching request. Accept the trip, arrive at pickup, start the trip and complete it. Return to the Patient role and check Activity → Closed.
4. Try Patient → Find blood. Submit a request and open it as Voluntary Donor to offer a donation. Open the same request as Blood Bank and reserve units. The available inventory changes.
5. Choose a role and select Create an account. Use a sample name and finish the optional forms. The Admin member list will show the updated profile.
6. Use Profile → Reset demo to restore the original examples.

## What is simulated

The app uses one sample profile per role. Login always opens that role. Registration updates that role's sample profile. Passwords are ignored. Member status changes appear in the admin demo only. No real sign-in, database connection, dispatch, GPS, medical assessment, donation, call or message takes place. The assistant uses predefined replies. Changes are held in memory on one device and clear when the app process ends. Use fictional details only.

## Developer notes

Developed with Flutter 3.50.3. Run these commands from this directory with Flutter and the Android toolchain installed.

    flutter pub get
    flutter analyze
    flutter test
    flutter build apk --release

The included Gradle configuration uses a local debug signing identity for development builds. The packaged showcase uses a separate demo signature. To install a locally rebuilt APK with a different signature, remove the previous showcase first. No signing secrets are included.

The lib directory contains the screen controller, reusable widgets, demo data, account pages, dashboards and service flows. The previews directory contains Flutter-rendered samples at 390 × 844 logical pixels.
