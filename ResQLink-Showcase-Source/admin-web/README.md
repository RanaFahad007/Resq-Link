# ResQLink web portals

One Next.js app with three portals: `/admin`, `/bank` and `/hospital`. After sign-in each account opens its own portal, and the API checks the role again on every request.

Start everything with `node start-demo.mjs` in the repository root. To work on the portals only, with the API already running:

```powershell
npm install
npm run dev
```

`npm run dev` opens on port 3000 and calls the API on port 4000. The built portals are served through the API's own address, so they work from any address without a setting.

| Path | Content |
|---|---|
| `app/` | Sign-in page and one route for each portal |
| `views/` | The screens of each portal |
| `components/` | Tables, forms, charts, map and navigation |
| `lib/` | API calls, session and live updates, number and date formats |

The session token is kept in `sessionStorage`, so closing the tab signs out.
