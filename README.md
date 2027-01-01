# ResQLink

Ambulance requests, blood orders and donor matching for Lahore, as one connected system. Final year project, University of Gujrat.

| Part | Folder | Used by |
|---|---|---|
| App for Android and browsers (Flutter) | `ResQLink-Showcase-Source/ResQLink-Showcase` | Patients, donors, drivers, blood bank staff |
| Web portals (Next.js) | `ResQLink-Showcase-Source/admin-web` | Administrators, blood banks, hospitals |
| API (Node.js, Express, TypeScript) | `ResQLink-Showcase-Source/backend` | The app and the portals |
| Demand forecast (Python) | `ResQLink-Showcase-Source/backend/forecast` | Started by the API |

Only the API reads and writes the database (Cloud Firestore). The app and portals get live changes over Socket.IO.

![Blood bank dashboard](docs/screenshots/bank-dashboard.png)

## Run it on one computer

You need Node.js 20+, Java 21 and Python 3. For the phone app you also need Flutter 3.44 and an Android emulator or phone.

```powershell
node start-demo.mjs
```

This starts a local database, adds sample data, and starts the API and the web portals. Ctrl+C saves the data and stops everything, and the next start continues with it. `node start-demo.mjs --fresh` starts again with sample data, and `--rebuild` is needed after a code change.

Then open:

- http://localhost:4000 for administrators, blood banks and hospitals
- http://localhost:4000/app/ for patients, donors and drivers, in any browser

Other devices on the same Wi-Fi use the address that the start window shows. Browsers give GPS only to `https://` addresses, so on Wi-Fi choose places by hand or use the Android app.

To work on the phone app itself:

```powershell
cd ResQLink-Showcase-Source/ResQLink-Showcase
flutter run
```

It reaches the server through USB debugging. If you connect a phone or emulator after the start, run `adb reverse tcp:4000 tcp:4000` once. To make an installable app for other phones, run `node build-app.mjs http://ADDRESS:4000` with the address from the start window.

Use a real phone or the standard Android Studio emulator. On LDPlayer the screen can stop updating, even with an empty Flutter app; reopening the app brings it back.

| Find blood | Ambulance on the way | Donor |
|---|---|---|
| ![Find blood](docs/screenshots/app-find-blood.png) | ![Ambulance](docs/screenshots/app-ambulance.png) | ![Donor](docs/screenshots/app-donor.png) |

## Demo accounts

The password is `Demo@1234` for all of them. All people and data are fictional.

| Role | Email | Use in |
|---|---|---|
| Patient | `patient@resqlink.test`, `patient2@resqlink.test` | App |
| Donor | `donor@resqlink.test` | App |
| Ambulance driver | `driver@resqlink.test`, `driver2@resqlink.test` | App |
| Blood courier | `courier@resqlink.test` | App |
| Blood bank | `bank@resqlink.test` | Web, app |
| Blood bank waiting for approval | `bank3@resqlink.test` | Web |
| Hospital | `hospital@resqlink.test` | Web |
| Administrator | `admin@resqlink.test` | Web |

[docs/DEMO.md](docs/DEMO.md) is a presentation script.

## Tests

```powershell
cd ResQLink-Showcase-Source/backend;  npm run typecheck; npm run test:emulators   # starts its own database
cd ResQLink-Showcase-Source/backend/forecast;  python -m unittest
cd ResQLink-Showcase-Source/ResQLink-Showcase;  flutter analyze; flutter test
cd ResQLink-Showcase-Source/admin-web;  npm run typecheck; npm run build
```

If Windows opens the Store instead of running `python`, use the full path of your installed `python.exe`.

Stop the demo before `test:emulators`, because both use port 8080. If the demo is running, use `npm test` instead: tests have their own database and do not touch the demo data.

## What is simulated

These outside services need accounts that the team does not have yet. The screens label them where it matters.

| Service | Now | Later |
|---|---|---|
| Payments | Test gateway that can approve, decline or stay uncertain. No real money moves | JazzCash, Easypaisa or card |
| Maps | OpenStreetMap and OSRM roads, with no live traffic. A straight-line estimate without internet | Google Maps |
| Assistant | Fixed rules for guidance and urgent wording. It gives no diagnosis | AI service |
| Email codes | Printed in the window that runs the demo | Any SMTP account |
| Google and phone sign-in, background push | Hidden | Real Firebase project |

The forecast uses generated history, and the page says so. Limits such as 90 days between donations are project settings in `backend/src/config.ts`, not medical policy.

## Documents

- [docs/DEMO.md](docs/DEMO.md): presentation script
- [docs/API.md](docs/API.md): API reference
- [docs/TRACEABILITY.md](docs/TRACEABILITY.md): each requirement with its screen and test
- [docs/GO-LIVE.md](docs/GO-LIVE.md): putting it online for real users
- [docs/OWNER-INPUTS.md](docs/OWNER-INPUTS.md): what is needed to connect real services
