# ResQLink API

Base address: `/api` on the address of the site, so `http://localhost:4000/api` on this computer. Requests and answers are JSON, except file uploads.

- **Sign-in:** send `Authorization: Bearer <token>` with the token from `/auth/login` or `/auth/register`.
- **Errors:** every error has the form `{ "error": { "code", "message", "details" } }`. `message` can be shown to the user.
- **Access:** the server reads the role from the account, never from the request. A record that belongs to someone else answers `403` with no detail about it.
- **Validation:** request bodies are checked with zod; the exact fields are in `backend/src/schemas.ts` and beside each route.

## Accounts
| Route | Who | Purpose |
|---|---|---|
| `POST /auth/register` | Anyone | Creates a patient, donor, driver or bank account and sends a 6-digit code |
| `POST /auth/verify`, `/auth/resend` | Signed in | Confirms the email address, or sends a new code |
| `POST /auth/login`, `/auth/logout` | | Opens or ends a session |
| `POST /auth/forgot`, `/auth/reset` | Anyone | Resets the password by emailed code and ends old sessions |
| `POST /auth/firebase` | Anyone | Exchanges a Google or phone sign-in. Needs the real Firebase project |
| `GET`, `PATCH /me` | Signed in | Reads or changes the own profile |
| `GET /notifications`, `POST /notifications/read` | Signed in | In-app notifications |
| `POST /me/push-token` | Signed in | Registers a phone for background push |

## Blood
| Route | Who | Purpose |
|---|---|---|
| `GET /banks/search` | Patient, hospital | Verified banks ranked by distance, fee and usable stock, with the reasons |
| `GET /bank/stock`, `POST /bank/lots`, `PATCH /bank/lots/:id` | Bank | Stock in batches with expiry and fee |
| `POST /uploads`, `GET /uploads/:id` | Patient; also the bank that reviews the order | Prescription file, 5 MB at most |
| `POST /orders`, `GET /orders`, `GET /orders/:id` | Patient, bank, admin | Places an order, which holds the units for 15 minutes |
| `POST /orders/:id/cancel` | Patient | Cancels an order |
| `POST /orders/:id/approve`, `/refund`, `/handover`, `/dispatch` | Bank | Reviews, refunds, hands over, or sends a courier |
| `GET /payments`, `POST /payments/:ref/reconcile` | Bank; admin may read | Payments, and decisions on uncertain ones |
| `POST /payments/callback` | Payment provider | Signed notice. A repeated notice changes nothing |
| `POST /sandbox/:ref/authorise` | Patient | Test gateway only: approve, decline or leave uncertain |

## Donors
| Route | Who | Purpose |
|---|---|---|
| `POST /donor-requests`, `GET /donor-requests`, `GET /donor-requests/:id` | Patient, hospital; admin may read | Asks nearby compatible donors |
| `POST /donor-requests/:id/widen`, `/fulfil`, `/cancel` | Requester | Searches further, completes or cancels |
| `GET /donor/offers`, `POST /donor/offers/:id/respond` | Donor | Accepts or declines |

## Ambulances and couriers
| Route | Who | Purpose |
|---|---|---|
| `POST /trips` | Patient, hospital | Requests an ambulance |
| `GET /trips`, `GET /trips/:id` | People on the trip, admin | Status, route, last location and history |
| `POST /trips/:id/accept`, `/decline`, `/advance`, `/fixes` | Driver | Answers an offer, records progress, sends GPS positions |
| `POST /trips/:id/retry`, `/cancel` | Requester, bank | Searches again or cancels |
| `GET /trips/:id/fixes` | Admin | Every recorded position |
| `GET /driver/vehicle`, `POST /driver/status` | Driver | Assigned vehicle, on or off duty |

## Hospital, assistant and forecast
| Route | Who | Purpose |
|---|---|---|
| `GET /hospitals` | Signed in | Destinations |
| `GET`, `POST /hospital/receipts`, `POST /hospital/receipts/:id/reconcile` | Hospital | Records what arrived against a case |
| `POST /assistant` | Signed in | Guidance, urgency check and the right request screen |
| `GET`, `POST /bank/forecast` | Bank | Reads or runs the 14-day forecast |
| `GET /admin/forecasts` | Admin | Latest forecast of every bank |

## Administration (admin only)
`GET /admin/overview`, `/admin/users`, `/admin/banks`, `/admin/vehicles`, `/admin/events`, `/admin/cases/:id`, `/admin/reports`

`POST /admin/users/:id/status`, `/admin/staff`, `/admin/banks/:id/decision`, `/admin/hospitals`, `/admin/vehicles`, `/admin/vehicles/:id/driver`

## Live updates (Socket.IO, same port)
Connect with `auth: { token }`. The server chooses what each connection receives.

| Event | Content |
|---|---|
| `changed` | `{ entity, id }`. Read the record again through the API |
| `trip:fix` | `{ tripId, fix: { lat, lng, at } }`. The arrival time comes from the trip |
| `notification` | The new notification |

`GET /health` answers without sign-in.
