# 2027 Planner — PHP backend

Optional encrypted-transport cloud backup API for the offline-first planner. No framework or Composer required. PHP 8.2+.

## Run locally

From the repository root:

```sh
PLANNER_SERVER_SECRET="$(openssl rand -hex 32)" PLANNER_ORIGINS=http://localhost:3000 php -S localhost:8000 -t backend/public
```

Use a **stable**, private server secret for persistent backups (store it securely between restarts). Set `NEXT_PUBLIC_PLANNER_API=http://localhost:8000` in `web/.env.local`.

- `GET /planner.php`: download the backup for a private sync key.
- `PUT /planner.php`: validate and atomically store a version-1 planner JSON backup, max 2 MB.
- Both require `Authorization: Bearer <private-key>`. Generate a key in web Settings. Any client holding that key can read/replace the backup; treat it like a password.
- Each key maps to an isolated HMAC-derived filename. The server does not store raw keys. Data is stored as JSON, not encrypted at rest.

Deploy behind HTTPS. Set document root to `backend/public` only; configure `PLANNER_SERVER_SECRET`, comma-separated `PLANNER_ORIGINS`, and optionally `PLANNER_STORAGE` (outside public root, writable by PHP). Apply host-level rate limits and storage quotas before exposing publicly. No account or automatic sync: upload/restore are explicit, uploads replace previous server snapshots. Native apps can exchange the same backup JSON manually.
