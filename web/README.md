# 2027 Planner — web

Next.js App Router / TypeScript web counterpart to the existing Flutter app. Run:

```sh
cd web
npm ci
npm run dev
```

Open http://localhost:3000. For production: `npm run build`, then `npm start`.

Calendar year/month/week/day, task/event/note editing, goal steps, habit logs and streaks, search, native-style theme/paper/accent settings, keyboard shortcuts, browser storage, and version-1 Flutter-compatible backup import/export. Existing native apps remain unchanged.

Browser reminders require permission and a page running in the browser; they are not background push notifications. The app's data is stored locally and can be exported. Optional cloud backups are manual and require the separate `backend/` PHP service (see its README and copy `.env.example` to `.env.local`).
