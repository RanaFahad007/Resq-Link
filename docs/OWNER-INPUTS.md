# What we need from other people

The code runs fully on one computer with local substitutes. This list is what replaces them with real services.

## 1. Message for the Firebase developer

> Hi, the ResQLink code is ready: backend, blood bank, hospital and admin portals, and the mobile app. We built it against the local Firebase emulator, so your live project was not touched. To connect the real one, please:
>
> 1. Create a service-account key for `fyp-resqlink` and share it privately, not on GitHub or in a group chat. Or add our Google account as Editor; we'll send you the address.
> 2. Turn on Google and Phone sign-in in Firebase Authentication.
> 3. Confirm that the Firestore database exists, and tell us its region and whether any data in it must be kept.
> 4. Add these fingerprints to the Android app `pk.edu.resqlink.showcase`, then send the new `google-services.json`. Google sign-in needs this.
>    SHA-1: `0F:13:68:17:5A:54:F4:56:F8:E5:92:CF:63:C1:4F:42:CD:3B:45:94`
>    SHA-256: `B9:54:15:11:76:6E:40:BC:DD:B4:AB:6B:71:C8:B8:F4:82:7D:A0:2C:31:F6:86:2E:CC:46:40:05:EE:42:54:5B`
> 5. Tell us whether the project is on the Blaze (paid) plan. We may need it for SMS codes.
> 6. Please deploy our `firestore.rules` only when we switch over. They close direct app access, because all data now goes through the backend. The old app version will stop working at that moment.

## 2. Questions for the project owner

**Accounts and keys**

1. Payments: JazzCash, Easypaisa or card? Who can get the sandbox merchant ID and secret?
2. Maps: is there a Google Cloud account with billing for Google Maps? If not, is OpenStreetMap without live traffic acceptable?
3. Assistant: should it use a paid AI service? Which one, who pays, and what is the monthly limit?
4. Email: which address should send verification codes, and who can create its app password?
5. SMS: is phone sign-in required? It may cost money per message.
6. Hosting: who pays for a server that is always on, and which web address will be used?
7. Who keeps the backup of the Android signing key?

**Rules the team must agree**

8. What is the minimum gap between donations, and which eligibility questions should donors answer?
9. How far should donor and ambulance searches reach?
10. How should distance, stock, fee and travel time be weighted in rankings?
11. What are the fees per blood unit, delivery charges and refund rules?
12. At what level does stock count as low?
13. Which blood banks, drivers and hospitals will take part, and who answers when nobody accepts a request?

**Presentation and submission**

14. What are the date and time, and which features will the examiners check?
15. Will the demo use a real phone or the emulator? Will there be internet?
16. Is the December PDF the final specification?
17. Who will approve pushing the finished code to the GitHub repository?

## 3. Where each answer goes

| Item | Where | More code needed? |
|---|---|---|
| Service-account key | `GOOGLE_APPLICATION_CREDENTIALS` in `backend/.env`; remove `FIRESTORE_EMULATOR_HOST` | No, but untested with the real project |
| Email account | `SMTP_URL` and `MAIL_FROM` in `backend/.env` | No, but untested with a real mail server |
| Google and phone sign-in | New `google-services.json`, then build the app with `--dart-define=FIREBASE=true` | No, but untested |
| Background push | `PUSH_PROVIDER=fcm` in `backend/.env` and the same app build | No, but untested |
| Payment provider | `backend/src/gateway.ts` | Yes: an adapter for the chosen provider |
| Google Maps traffic | `backend/src/geo.ts` | Yes: an adapter |
| AI assistant | `backend/src/modules/assistant.ts` | Yes: an adapter |
| Team rules | `backend/src/config.ts`, all in one `policy` block | No |
| Hosting | [GO-LIVE.md](GO-LIVE.md) | No, but untested on a real host |
| Android app for everyone | `node build-app.mjs https://your-address` | No. The signing key exists on the development laptop; keep a backup |
