# ResQLink phone app

Flutter app for patients, donors, drivers and blood bank staff. One account has one role, and the app opens the matching home screen.

Start the API first with `node start-demo.mjs` in the repository root. Then:

```powershell
flutter pub get
flutter run
```

| Setting | Meaning |
|---|---|
| `--dart-define=API_URL=http://192.168.1.10:4000/api` | API address. The default `localhost` needs `adb reverse tcp:4000 tcp:4000` |
| `--dart-define=FIREBASE=true` | Shows Google and phone sign-in and turns on background push. Needs the real Firebase project |

```powershell
flutter analyze
flutter test
flutter build apk --debug
```

| Folder | Content |
|---|---|
| `lib/domain` | Data types and the interfaces the screens use |
| `lib/data` | API, live updates, GPS, stored session |
| `lib/presentation` | View models and screens |
| `lib/core` | Theme, shared widgets, settings |

`android/gradle.properties` turns off Kotlin's incremental cache because it fails on Windows when the project and the package cache are on different drives. A release build for the Play Store still needs the owner's signing key.
