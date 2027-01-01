# ResQLink web portals

One Next.js app with three portals: `/admin`, `/bank` and `/hospital`. After sign-in each account opens its own portal, and the API checks the role again on every request.

Start everything with `node start-demo.mjs` in the repository root. To work on the portals only, with the API already running:

```powershell
Copy-Item .env.example .env.local
npm install
npm run dev
```

`NEXT_PUBLIC_API_URL` in `.env.local` is the API address. It is fixed when the app is built, so build again after changing it.

| Path | Content |
|---|---|
| `app/` | Sign-in page and one route for each portal |
| `views/` | The screens of each portal |
| `components/` | Tables, forms, charts, map and navigation |
| `lib/` | API calls, session and live updates, number and date formats |

The session token is kept in `sessionStorage`, so closing the tab signs out.
