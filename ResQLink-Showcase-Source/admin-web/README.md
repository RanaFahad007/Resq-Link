# ResQLink Admin Web

Standalone Next.js command center for the ResQLink platform. This project lives outside the Flutter showcase app and is intended for web administration only.

## Run locally

```powershell
cd admin-web
Copy-Item .env.example .env.local
npm install
npm run dev
```

Open http://localhost:3000. The dashboard uses clearly labelled sample data until `NEXT_PUBLIC_RESQLINK_API_URL` points to a reachable API. The Flutter showcase has no backend connection today, so sample records are shown on first run.

## API contract expected by the web panel

All paths are relative to the configured API base and use same-origin/cross-origin cookies (`credentials: include`). The API should apply admin authorization to every route.

- `GET /admin/users` → `Member[]`
- `GET /admin/requests` → `Emergency[]`
- `GET /admin/inventory` → `Inventory[]`
- `GET /admin/audit` → `Audit[]`
- `PATCH /admin/users/:id/status` body `{ "status": "Active" | "Suspended" }`
- `PATCH /admin/requests/:id/status` body `{ "status": "Fulfilled" | "In review" }`
- `PUT /admin/inventory/:bloodGroup` body `{ "units": number }`

See `lib/api.ts` for response types and example records. Configure `NEXT_PUBLIC_RESQLINK_API_URL` in `.env.local` (for example `http://localhost:8080/api`). Enable credentialed CORS and secure admin authentication on the API before connecting a production service. The panel never stores admin credentials.
