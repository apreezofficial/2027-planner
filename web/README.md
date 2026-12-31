# 2027 Planner — web

Next.js App Router / TypeScript web counterpart to the existing Flutter app. Run:

```sh
cd web
npm ci
cp .env.example .env.local
npm run dev
```

Open http://localhost:3000. For production: `npm run build`, then `npm start`.

Calendar year/month/week/day, task/event/note editing, goal steps, habit logs and streaks, search, native-style theme/paper/accent settings, keyboard shortcuts, browser storage, and version-1 Flutter-compatible backup import/export. Existing native apps remain unchanged.

## Google account and cloud backup

Cloud backup is optional. Open Settings → Google account to sign in with Google, upload your local planner or restore your account backup. Local planning requires no account and data remains on this browser after sign-out; treat a shared browser accordingly.

The server-side route at `/api/planner` forwards the allowed actions to the PHP service using `PLANNER_API_URL` (server-only, no `NEXT_PUBLIC_` variables). Set `PLANNER_WEB_ORIGIN` to the exact web origin for same-origin checks. The proxy keeps the server session in an HttpOnly cookie; it never returns the session token to browser JavaScript. Google OAuth client ID/secret and callback configuration are set on PHP only. Refer to [backend setup](../backend/README.md).

Browser reminders require permission and a page running in the browser; they are not background push notifications.
