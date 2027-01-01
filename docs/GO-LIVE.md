# Going live

What to do, in order, so that real people can use ResQLink from anywhere.

## 1. Get these first

| Needed | From | Why |
|---|---|---|
| Firebase service-account key | The Firebase developer, see [OWNER-INPUTS.md](OWNER-INPUTS.md) | The real database |
| An email account that may send mail | The owner | Sign-up and password codes |
| A host that runs Node.js 20+ and Python 3 all the time, with HTTPS | The owner | The address people open. Free plans that sleep are not suitable, because offers to drivers and donors would stop |
| A decision about payment | The owner | Blood orders stay off on the real database until a payment provider is connected |

Browsers give GPS only to `https://` addresses, so HTTPS is not optional.

## 2. Set up the host

- Build command: `npm run build`
- Start command: `npm start`
- Run **one** copy only. Live updates and sign-in limits are kept in that one process.

Settings, as environment variables or in `ResQLink-Showcase-Source/backend/.env`:

| Name | Value |
|---|---|
| `FIREBASE_PROJECT_ID` | `fyp-resqlink` |
| `GOOGLE_APPLICATION_CREDENTIALS` | Path of the service-account key file on the host. Never put this file in git |
| `CALLBACK_SECRET` | A random text of at least 32 characters |
| `SMTP_URL`, `MAIL_FROM` | The email account |
| `TRUST_PROXY` | `1` when the host provides HTTPS in front of the app, which is usual |
| `PORT` | Usually set by the host |
| `PYTHON` | `python3` |

Do not set `FIRESTORE_EMULATOR_HOST`. The server refuses to start while a required setting is missing, and says which one.

## 3. Prepare the database

1. In the Firebase console, create the Firestore database if there is none, and turn on scheduled backups.
2. Deploy `backend/firestore.rules`, which close direct access. The old app version stops working at that moment.
3. Create the first administrator: in `backend`, run `npm run create-admin -- "Full name" name@example.com +923001234567`. That person then opens the sign-in page, chooses **Forgot password?** and sets a password.
4. The administrator adds hospitals, hospital staff and vehicles, and verifies the blood banks that register.

The sample accounts never reach a real database: the sample-data script refuses to run there.

## 4. Give people the app

On the computer with Flutter, run this with the real address:

```powershell
node build-app.mjs https://resqlink.example.com
```

It makes two things in `backend/public`. Copy that folder to the host; it is not in git.

| For | Address |
|---|---|
| iPhone, or anyone without the app | `https://resqlink.example.com/app/` |
| Android | `https://resqlink.example.com/resqlink.apk` |

The sign-in page links to both. Drivers should use the Android app: a browser stops sending their position when the screen turns off.

**Back up the signing key** (`release.jks` and `key.properties` in `ResQLink-Showcase/android`). Without it, installed apps can never be updated. Raise `version` in `pubspec.yaml` for every update.

## 5. Check on the real address

- [ ] Register with a real email address and receive the code
- [ ] Request an ambulance, and accept it on a driver's phone
- [ ] Walk outside with the driver's phone, screen off, and watch the map on another phone
- [ ] Register a blood bank and verify it as the administrator
- [ ] Suspend a test account; it must be signed out at once
- [ ] Restart the host; accounts must still be there

## 6. Agree before inviting the public

- A qualified medical person approves the donor and blood rules in `backend/src/config.ts`.
- Real blood banks, drivers and hospitals have agreed to take part, and someone answers when a request finds nobody.
- The owner has checked the legal requirements for blood services, ambulances and patient data, and has a privacy notice.
- Someone independent has checked the security.

Start with one blood bank and a few drivers before opening it to everyone.
