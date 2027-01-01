# Presentation script

About 10 minutes. It shows every role and the main requirements.

## Before you start

1. Run `node start-demo.mjs --fresh` shortly before the presentation. The sample donor request stays open for 10 minutes after the start.
2. Open the phone app and sign in as `patient@resqlink.test`. The password is always `Demo@1234`.
3. Open three browser windows, one each for `bank@`, `hospital@` and `admin@resqlink.test`. Each tab keeps its own sign-in.
4. Keep a terminal open in `ResQLink-Showcase-Source/backend`.
5. Use a real Android phone with USB debugging, or the standard Android Studio emulator. Do not present on LDPlayer: its screen stops updating after some page changes, even with an empty Flutter app.
6. Map pictures need internet. Open each map once beforehand so they load faster.

People in the audience can join from their own phones on the same Wi-Fi: see "Same Wi-Fi" in the start window, and add `/app/` for the app. University Wi-Fi often blocks this, so a phone hotspot is safer. Try it beforehand.

## 1. Ambulance (FR06, FR07, N04)

1. Terminal: `npm run demo:drive -- --drop`. It plays the driver Usman Ali.
2. App: **Ambulance**, choose a pickup and a hospital, then **Request ambulance**.
3. The driver accepts, and the vehicle moves on the map in the app, the hospital window and the admin window.
4. On the way to the hospital the driver loses connection for 20 seconds. The app keeps the last position and shows its time. Then the kept positions arrive and the map catches up.
5. Hospital: **Record arrival** with the case number.

To show the driver's side instead, sign in on a second phone as `driver@resqlink.test`. Use `npm run demo:drive -- --gps` if the phone stays on the table: the script only moves the vehicle and you press the buttons.

## 2. Blood order (FR03, FR08, FR09)

1. App: **Find blood**, choose a group and units. Banks are ranked, with the reasons.
2. Choose a bank, attach any photo or PDF as the prescription, choose delivery, and pay in the test gateway.
3. Bank: the order appears by itself under **Online orders**. Review the prescription and approve it.
4. Terminal: `npm run demo:drive -- --as courier@resqlink.test`. Bank: **Find a courier**.
5. The order becomes Delivered in the app and the portal.

Short of time? Order `OR-1031` is already paid and waiting for review.

## 3. Donors (FR04, FR05)

1. Hospital: **Donor requests**, **New request**, group B+.
2. Phone signed in as `donor@resqlink.test`: the request appears. Accept it.
3. Hospital: the donor's name and phone number appear only now.

## 4. Administration (FR01, FR02, FR10)

1. **Blood banks**: review Ravi Blood Services and verify it. Patients can find it only after this.
2. **Members**: suspend `patient2@resqlink.test`. That person is signed out at once and cannot sign in. Restore them afterwards.
3. **Cases**: open the ambulance or order from before. Every step shows who did it and when.
4. **Reports**: change the period and export a CSV file.

## 5. Forecast and assistant (FR11, FR12)

1. Bank: **Forecast and alerts**, **Run forecast**. AB− and O− are marked as likely shortages. The page compares the forecast error with simply repeating the last period.
2. App: **Assistant**, type "my father has chest pain". It shows the emergency number 1122 and a button to request an ambulance.

## If something goes wrong

| Problem | Do this |
|---|---|
| The app cannot reach the server | `adb reverse tcp:4000 tcp:4000`, then try again in the app |
| The screen stops responding on LDPlayer | Close and reopen the app. Nothing is lost, because the data is on the server |
| The map is grey | No internet. Tracking and status still work |
| No donor can be found | Offers ended after 10 minutes. Make a new request |
| Anything else | Ctrl+C, then start it again with `--fresh`. It takes under a minute |
