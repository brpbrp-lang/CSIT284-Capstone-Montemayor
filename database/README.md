# Database Files

This folder contains the Firebase Realtime Database artifacts for the
**BSIT 3 - G01 Class Schedule / Timetable Viewer**.

| File | Purpose |
|---|---|
| `schedule_seed.json` | The 13-session weekly block schedule, keyed by section class ID |
| `firebase_rules.json` | Demo Realtime Database rules (public read and write) |

## Data shape

The application reads a single `schedule` node from the database root:

```text
<database-root>/
└── schedule/
    ├── mon_1/{courseCode, courseTitle, dayOfWeek, startHour, startMinute, endHour, endMinute, room, instructor, isOverload, statusNote?}
    ├── mon_2/...
    └── ... (13 sessions total)
```

- `dayOfWeek` uses full English day names (`Monday` … `Sunday`).
- `startHour`, `startMinute`, `endHour`, `endMinute` are 24-hour integers.
- `statusNote` is optional. When present it is shown as a class advisory on the dashboard,
  on schedule cards, in the details sheet, and inside the reminder notification.
- `isOverload` is reserved for future student-added subjects and is `false` for every block
  schedule row.

## Import the seed data

1. Open your project in the [Firebase console](https://console.firebase.google.com/).
2. Go to **Build → Realtime Database → Data**.
3. Open the three-dot menu and choose **Import JSON**.
4. Select `schedule_seed.json` and import it at the **root** of the database (the file is a
   map of `schedule` children). If you prefer an explicit node, paste its contents under a
   `schedule` key instead.
5. Set the database host used by the app (`kFirebaseDbHost` in
   `capstone_montemayor/lib/main.dart`) to your own
   `<project-id>-default-rtdb.asia-southeast1.firebasedatabase.app`.

You can also skip the import entirely: when the `schedule` node is empty, the app seeds it
automatically on first launch.

## Apply the rules

Paste `firebase_rules.json` into the **Rules** tab of Realtime Database and publish.

> **Warning:** these rules are for the capstone demo only. Public write access is required
> so the app can seed an empty node, but it also allows anyone with the database URL to
> overwrite the schedule. Before production use, remove public write access and restrict
> updates to an authenticated administrator, for example:
>
> ```json
> {
>   "rules": {
>     "schedule": {
>       ".read": true,
>       ".write": "auth != null && auth.token.admin == true"
>     }
>   }
> }
> ```

## Regenerate `schedule_seed.json`

The seed file is derived from the Dart schedule so the app and the database cannot drift:

```bash
cd capstone_montemayor
dart run tool/export_seed.dart > ../database/schedule_seed.json
```
