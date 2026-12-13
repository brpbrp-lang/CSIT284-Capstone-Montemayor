# BSIT 3 - G01 Class Schedule / Timetable Viewer

A single-section, read-only **Flutter** timetable application for **BSIT 3 - G01**, backed by **Firebase Realtime Database**. Students view today's classes at a glance, browse the full weekly schedule, and receive automated **10-minute pre-class reminders** on their phones.

---

## Project Overview

### The Problem
College students in a fixed block section juggle several subjects per day, each with its own room and instructor. Printed schedules and screenshots saved in group chats do not answer the questions students actually have minute-to-minute:
* *What class do I have right now, and how much time is left?*
* *What is next, and where do I need to go?*
* *Did a room or modality change get announced today?*
* *How many hours of class do I still have today?*

Because changes are announced late (room transfers, online sessions, "room TBA"), students risk missing classes or arriving at the wrong room.

### Intended Users
* **Primary Users:** College and university students (demonstrated here using sample block schedule data for **BSIT 3 - G1** at Cebu Institute of Technology – University) who need a live, structured view of their daily and weekly classes.
* **Secondary Users (Indirect):** Class advisers, block mayors, and faculty who publish schedule updates and advisories through the Firebase Realtime Database console.

### Purpose of the Application
The application is a **read-only, single-section digital timetable**. It turns the fixed weekly block schedule into a live dashboard that always answers "what is happening now and what happens next," and it pushes a **local notification 10 minutes before every class** so students are never caught off guard.

Students cannot edit the schedule. The section's official schedule lives in **Firebase Realtime Database**, so a single update by the adviser propagates to every student device without shipping a new app version.

---

## Project Objectives

1. **Digitize the BSIT 3 - G01 block schedule** into a structured, queryable data model instead of static images or printed copies.
2. **Provide an at-a-glance daily dashboard** that shows the ongoing or next class, the remaining or countdown time, the room, and daily progress.
3. **Provide a complete weekly view** with per-day hour totals, chronological timelines, and visual status indicators for each class.
4. **Deliver reliable pre-class reminders** (10 minutes before start) using local notifications with weekly recurrence, without requiring a server push service.
5. **Centralize schedule data in the cloud** (Firebase Realtime Database) so room, time, and advisory updates reach students immediately, with an offline fallback so the app still works on weak campus Wi-Fi.
6. **Surface class advisories prominently** (room changes, online sessions) on the dashboard, on schedule cards, in the class details sheet, and inside the reminder text.
7. **Apply sound software engineering practices**: layered project organization, immutable models, dependency injection for testability, static analysis, and automated tests.

---

## Student Information

| Field | Details |
| :--- | :--- |
| **Full Name** | John Emmanuel B. Montemayor |
| **Course** | Bachelor of Science in Information Technology (BSIT) |
| **Year and Section** | Third Year – **BSIT 3 - G01** |
| **Capstone Task** | X7 – Class Schedule / Timetable Viewer |
| **Workstation Number** | WS 27 |

> **Note on the section label:** My official section is **BSIT 3 - G01**. The bundled reference schedule (`lib/data/dummy_data.dart`), the Firebase seed data, and the in-app section badge still use the `BSIT 3 - G1` label from the section used as the reference during development, so the screenshots below show that label.

---

## Features

### 1. Today Dashboard (`TodayScreen`)
* **Live focus card** in a bento-style layout that switches between two states:
  * `2h 30m · Remaining · CSIT321` with a flame icon while a class is ongoing, and
  * `45 min · Starts in · RIZAL031` with an alarm icon before the next class.
* **Daily Goal progress card** with a custom-painted concentric ring chart that tracks completed classes (`0/2`) and completed study hours (`0.5/4.5h`).
* **Automatic refresh** every 30 seconds and on app resume, so status badges and countdowns stay accurate without user interaction.
* **Instant search** by course code, course title, or room.
* **Status filters**: `All`, `Ongoing`, `Upcoming`, `Done`.
* **Empty states** for rest days ("Free · No classes today") and for empty filters.

### 2. Weekly Timetable (`WeeklyScreen`)
* **Day selector** for Monday–Saturday, with Sunday added automatically only when the data contains Sunday sessions.
* **Per-day visual status icons**: completed past days, an active ring for today, and a `zZ` marker for rest days.
* **Daily hour total** (for example `4h 30m`) for the selected day.
* **Chronological timeline cards** with the start time in the left gutter.
* **Compact and standard card variants** so the same component fits both views.

### 3. Class Details Bottom Sheet (`ClassDetailsSheet`)
* Course code pill, course title, and a status chip (`ONGOING`, `DONE`, `TODAY`, or the weekday name).
* A high-visibility **Class Advisory** card when the class carries a `statusNote`.
* Day and time, duration, room, instructor, and reminder information.
* **Copy Class Info** action that copies the whole class summary to the clipboard.

### 4. Automated 10-Minute Class Reminders (`NotificationService`)
* Schedules a **weekly recurring local notification 10 minutes before every class**.
* Uses the `Asia/Manila` time zone and recomputes reminder times whenever the schedule is refreshed.
* Requests notification permission at startup and offers an **"Allow Exact Class Alarms"** action on Android 12+ for precise delivery, falling back to battery-optimized scheduling when exact alarms are not granted.
* Places the course code in the title and the room (plus any advisory note) in the body.
* Includes a **Reminders & Sync** sheet that shows the next scheduled alert, notification permission health, the current data source, and a manual cloud refresh button.

### 5. Cloud-Synced Schedule with Offline Fallback
* Fetches `schedule.json` from Firebase Realtime Database through its REST API using `package:http` and `dart:convert` (no `firebase_core` plugin required).
* **Auto-seeds** the database with the bundled 13-session block schedule when the node is empty (`null`), so a fresh Firebase project works on first launch.
* **Graceful degradation** with three distinct paths:
  * HTTP error → retry screen with a **Use Offline Schedule** option,
  * network/timeout exception → automatic bundled-schedule fallback,
  * failed background refresh → keeps the current schedule and shows an offline snackbar.
* **Pull-to-refresh** on both screens, plus an offline badge in the headers.

### 6. Class Advisories (`statusNote`)
* Advisories published from Firebase appear as an **orange banner** on the dashboard for every affected class of the day, tap-through into details.
* Compact schedule cards show an inline campaign icon with the advisory text.
* The reminder notification body repeats the advisory so it is seen before class.

### 7. Visual Identity and Consistency
* Dark "bento" Material 3 theme with an electric-blue, yellow, orange, and green palette.
* **Deterministic subject colors**: the seven block courses are explicitly mapped to colors and icons across a six-color accent palette, and any future course code falls back to a stable hash-based theme.
* iOS-style phone frame preview (`device_frame`) when the app runs on web, Windows, macOS, or Linux, while mobile builds run full screen.

---

## Technologies Used

### Application

| Technology | Version | Purpose |
| :--- | :--- | :--- |
| **Flutter** | 3.47.7 (stable) | Cross-platform UI framework |
| **Dart** | SDK `^3.13.0` | Application language |
| **Material 3** | Built into Flutter | Theme, components, dark color scheme |

### Packages and Libraries

| Package | Version | Purpose |
| :--- | :--- | :--- |
| `http` | `^1.6.0` | REST calls to Firebase Realtime Database |
| `dart:convert` | SDK | JSON encoding/decoding of schedule payloads |
| `flutter_local_notifications` | `^23.0.4` | Weekly pre-class local notifications |
| `timezone` | `^0.11.2` | `Asia/Manila` scheduling and daylight-safe reminder math |
| `intl` | `^0.20.3` | Date and time formatting (`EEEE`, `MMM d, y`, `h:mm a`) |
| `device_frame` | `^1.4.0` | iPhone 15 Pro frame for web/desktop previews |
| `cupertino_icons` | `^1.0.8` | iOS-style icon set |
| `flutter_lints` | `^6.0.0` | Recommended static analysis rules (dev dependency) |
| `flutter_test` | SDK | Widget and unit tests (dev dependency) |
| `http/testing` | from `http` | `MockClient` used to simulate Firebase responses in tests |

### Backend, APIs, and Tooling

| Technology | Purpose |
| :--- | :--- |
| **Firebase Realtime Database** | Cloud source of truth for the section schedule (`schedule` node) |
| **Firebase REST API** | `GET`/`PUT` on `https://<project>-default-rtdb.asia-southeast1.firebasedatabase.app/schedule.json` |
| **Git / GitHub** | Version control and repository hosting |
| **Flutter CLI** | `pub get`, `analyze`, `test`, `run`, `build` |
| **Visual Studio Code / Android Studio** | Development environment |
| **Chrome (headless)** | Web preview and README screenshot capture |

---

## Software Design

### System and Layered Architecture

The application follows a **layered, widget-composed architecture** with a stateless cloud backend. Each layer has one responsibility, and dependencies point inward toward the model.

```mermaid
flowchart TD
    A[main.dart<br/>entry point] --> B[HomeShell<br/>state: loading / error / data]
    B -->|fetch + parse| C[Firebase Realtime Database<br/>REST: schedule.json]
    B -->|offline fallback| D[dummy_data.dart<br/>bundled seed schedule]
    B --> E[TodayScreen]
    B --> F[WeeklyScreen]
    E --> G[ClassCard]
    F --> G
    G --> H[ClassDetailsSheet]
    E --> I[NotificationService<br/>singleton]
    B --> I
    I --> J[flutter_local_notifications<br/>timezone: Asia/Manila]
    G --> K[SubjectColors / AppPalette]
    E --> K
    F --> K
```

| Layer | Files | Responsibility |
| :--- | :--- | :--- |
| **Entry / Bootstrap** | `lib/main.dart` (`main`, `TimetableApp`, `HomeShell`) | Widget binding, notification init, data loading, seeding, error/offline states, navigation shell |
| **Presentation – Screens** | `lib/screens/today_screen.dart`, `lib/screens/weekly_screen.dart` | Screen-level layout, filtering, time-based status computation |
| **Presentation – Widgets** | `lib/widgets/class_card.dart`, `lib/widgets/class_details_sheet.dart` | Reusable, presentation-only UI components |
| **Presentation – Theme** | `lib/theme/subject_colors.dart` | Palette, subject themes, deterministic color mapping |
| **Domain Model** | `lib/models/class_session.dart` | Immutable `ClassSession` entity, time math, formatting, JSON mapping |
| **Data / Seed** | `lib/data/dummy_data.dart` | Bundled BSIT 3 - G01 schedule and section name |
| **Service** | `lib/services/notification_service.dart` | Permission handling, reminder computation, weekly scheduling |
| **Tooling** | `tool/export_seed.dart` | Exports the bundled schedule as Firebase seed JSON |

### MVC / MVVM Interpretation

The project applies a pragmatic **MVC-with-widgets** structure:
* **Model:** `ClassSession` plus the schedule collection, mapped directly from Firebase JSON.
* **View:** `TodayScreen`, `WeeklyScreen`, `ClassCard`, and `ClassDetailsSheet` are pure widgets that render what they are given.
* **Controller / ViewModel:** The `State` objects (`_HomeShellState`, `_TodayScreenState`, `_WeeklyScreenState`) own loading, filtering, timers, and derived state, then call `setState` to rebuild the view.

### Design Patterns Applied

| Pattern | Where | Why |
| :--- | :--- | :--- |
| **Singleton** | `NotificationService.instance` | One notification plugin instance and one initialization path for the whole app |
| **Factory Constructor** | `ClassSession.fromMap` | Builds a valid entity from untrusted Firebase JSON while sanitizing values |
| **Mapper / DTO** | `ClassSession.toMap` / `fromMap` | Isolates the wire format (Firebase JSON) from the domain entity |
| **Facade** | `NotificationService` | Hides platform plugins, time zone setup, and permission APIs behind three methods |
| **Observer** | `WidgetsBindingObserver` + `Timer.periodic` | Re-evaluates time-based status on app resume and every 30 seconds |
| **Dependency Injection** | `initialClasses`, `httpClient`, `nowProvider`, `enableNotifications` | Makes screens deterministic and testable without real network calls or wall-clock time |
| **Fallback Strategy** | `HomeShell._loadClasses` | Chooses live data, retry UI, or bundled schedule depending on the failure mode |
| **Composition** | Card, sheet, and bento widgets | Small widgets composed into screens instead of deep inheritance trees |

### Class Design

```mermaid
classDiagram
    class ClassSession {
        +String id
        +String courseCode
        +String courseTitle
        +String dayOfWeek
        +int startHour
        +int startMinute
        +int endHour
        +int endMinute
        +String room
        +String instructor
        +bool isOverload
        +String statusNote
        +int startTotalMinutes
        +int endTotalMinutes
        +int durationMinutes
        +String formattedTime
        +String formattedDuration
        +bool hasStatusNote
        +copyWith()
        +fromMap(id, map)
        +toMap()
    }

    class NotificationService {
        +instance
        +init()
        +getPermissionStatus()
        +requestExactAlarmsPermission()
        +scheduleWeeklyClassReminders(classes)
        +computeNextReminderDateTime(session, now)
        +getNextUpcomingReminder(classes, now)
    }

    class HomeShell {
        -List~ClassSession~ _classes
        -bool _isLoading
        -bool _isOffline
        -String _error
        -loadClasses()
        -seedScheduleToFirebase()
    }

    class TodayScreen
    class WeeklyScreen
    class ClassCard
    class ClassDetailsSheet
    class SubjectColors

    HomeShell --> ClassSession
    HomeShell --> TodayScreen
    HomeShell --> WeeklyScreen
    HomeShell --> NotificationService
    TodayScreen --> ClassCard
    TodayScreen --> NotificationService
    WeeklyScreen --> ClassCard
    ClassCard --> ClassDetailsSheet
    ClassCard --> SubjectColors
    ClassDetailsSheet --> SubjectColors
```

### Object-Oriented Principles Applied

* **Encapsulation:** `ClassSession` exposes read-only fields and computed getters (`formattedTime`, `durationMinutes`); mutation only happens through `copyWith`.
* **Abstraction:** Screens depend on a `List<ClassSession>`, never on raw JSON maps, and the notification facade hides platform-specific details.
* **Single Responsibility:** Each file owns one concern — time math in the model, reminder math in the service, colors in the theme, rendering in widgets.
* **Immutability:** Entities are `final`/`const`; parsing sanitizes malformed payloads (clamped hours, trimmed strings, safe fallbacks) instead of throwing.
* **Open/Closed Behavior for Themes:** `SubjectColors.getTheme` maps known courses explicitly and extends safely to new codes through a stable hash fallback.
* **Polymorphic UI Composition:** `ClassCard` renders standard or compact layouts from the same data via a boolean layout mode.
* **Loose Coupling for Testability:** `httpClient`, `nowProvider`, and `initialClasses` injections let tests simulate Firebase, fixed clocks, and preloaded data.

---

## Installation and Setup Instructions

### Prerequisites

* **Flutter SDK** 3.47.x or newer on the stable channel (Dart 3.13+). Verify with `flutter --version`.
* **Git** for cloning the repository.
* **A target device**: Chrome for the framed web preview, an Android device or emulator, or Windows desktop / iOS.
* **Android Studio** with an SDK and emulator (only for Android builds).
* A **Firebase account** (free Spark plan) if you want to host your own database instance.

### 1. Clone the Repository

```bash
git clone [https://github.com/brpbrp-lang/CSIT284-Capstone-Montemayor.git](https://github.com/brpbrp-lang/CSIT284-Capstone-Montemayor.git)
cd CSIT284-Capstone-Montemayor/capstone_montemayor
```

### 2. Configure the Database (Optional — App Works Out of the Box)

The app ships with the full schedule bundled and already points to the configured Firebase Realtime Database host. To connect your own database:

1. Create a project in the [Firebase console](https://console.firebase.google.com/) and enable **Realtime Database** in the `asia-southeast1` region.
2. Replace the host in `lib/main.dart`:
   ```dart
   const String kFirebaseDbHost =
       'capstone-montemayor-default-rtdb.asia-southeast1.firebasedatabase.app';
   ```
   with your `<project-id>-default-rtdb.asia-southeast1.firebasedatabase.app`.
3. Apply the rules from `database/firebase_rules.json`:
   ```json
   {
     "rules": {
       "schedule": {
         ".read": true,
         ".write": true
       }
     }
   }
   ```
4. Import `database/schedule_seed.json` at the root in **Realtime Database → Data → Import JSON**, or leave the `schedule` node empty so the app auto-seeds it on first launch.

> Because the app communicates via Firebase's REST API, no `google-services.json`, `GoogleService-Info.plist`, or `firebase_core` plugin is required.

### 3. Install Required Dependencies

```bash
flutter pub get
```

### 4. Run the Application

```bash
# Web preview inside an iPhone 15 Pro frame (recommended for demos)
flutter run -d chrome

# Windows desktop preview
flutter run -d windows

# Android device or emulator (with native 10-minute notifications)
flutter run -d <device-id>
```

On Android 13+, accept the notification permission prompt on first launch. On Android 12+, open the bell icon in the dashboard → **Allow Exact Class Alarms** for precise 10-minute reminders.

### Repository Structure

```text
CSIT284-Capstone-Montemayor/
├── README.md                                  # Primary project documentation
├── docs/
│   └── screenshots/                           # Screenshots used in this README
├── database/
│   ├── schedule_seed.json                     # Firebase Realtime Database seed (13 sessions)
│   ├── firebase_rules.json                    # Demo Realtime Database rules
│   └── README.md                              # Import instructions
└── capstone_montemayor/                       # Flutter application package
    ├── pubspec.yaml                           # Dependencies and app metadata
    ├── analysis_options.yaml                  # Static analysis configuration
    ├── lib/
    │   ├── main.dart                          # Entry point, TimetableApp, HomeShell, navigation
    │   ├── data/dummy_data.dart               # Bundled BSIT 3 - G01 schedule (13 sessions)
    │   ├── models/class_session.dart          # Model, time math, JSON mapping
    │   ├── screens/today_screen.dart          # Dashboard, focus card, search, filters, reminders sheet
    │   ├── screens/weekly_screen.dart         # Weekly selector and per-day timeline
    │   ├── services/notification_service.dart # 10-minute pre-class reminder scheduler
    │   ├── theme/subject_colors.dart          # Palette and per-course themes
    │   └── widgets/
    │       ├── class_card.dart                # Standard and compact class cards
    │       └── class_details_sheet.dart       # Class details modal bottom sheet
    ├── test/widget_test.dart                  # 14 widget and unit tests
    └── tool/export_seed.dart                  # Regenerates database/schedule_seed.json
```

---

## Screenshots

Captured from the web build of the application (iPhone 15 Pro frame preview).

### Today Dashboard — Live Class and Daily Goal

![Today dashboard showing an ongoing class, remaining time, and daily goal rings](docs/screenshots/today-dashboard.png)

### Weekly Schedule — Day Selector and Timeline

![Weekly schedule with Monday selected, hour total, and class timeline](docs/screenshots/weekly-schedule.png)

### Class Details — Full Class Information and Actions

![Class details bottom sheet with day, room, instructor, reminder, and copy action](docs/screenshots/class-details.png)

### Reminders & Sync — Notification and Data-Source Status

![Reminders and sync sheet showing the next alert, notification status, and schedule source](docs/screenshots/reminders-sync.png)

---

## Known Limitations

1. **Single section, read-only by design.** The section label and block schedule are intentionally fixed. There is no authentication, no student/teacher roles, and no in-app create/update/delete form.
2. **No admin interface.** Schedule edits must be made in the Firebase console.
3. **Public write access in the demo rules.** Seeding an empty node requires write access; the shipped rules are for demo purposes and should be restricted before production deployment.
4. **Cold-start offline behavior.** When offline on cold start, the app falls back to the bundled seed schedule rather than persisting the last synced cloud copy.
5. **Notifications are mobile-only.** Reminders run on Android, iOS, and macOS; web and desktop previews display reminder status in the UI without scheduling OS notifications.
6. **Exact timing depends on OS permission.** Without the Android exact-alarm permission, the app falls back to battery-optimized (inexact) delivery.
7. **Reminder lead time is fixed at 10 minutes.** Students cannot customize the notification offset to 5, 15, or 30 minutes.
8. **Fixed `Asia/Manila` time zone.** Reminders assume Philippine time rather than adapting dynamically to other time zones.
9. **No exceptions calendar or overnight classes.** Holidays, exam weeks, make-up classes, and sessions crossing midnight are not modeled separately.
10. **Data-driven Sunday tab & time-based Daily Goal.** The Sunday tab appears only when Sunday sessions exist in Firebase, and the Daily Goal rings track elapsed schedule hours rather than verified attendance.

---

## Future Improvements

1. **Multi-section support** with Firebase Authentication and role-based access (student, faculty, administrator) instead of a single hard-coded section.
2. **Teacher/admin editing module** with validation and change history so advisers can publish room and time updates without using the Firebase console.
3. **Offline-first caching** using local storage (`path_provider` / `shared_preferences`) to persist the last synced schedule and highlight recent room/advisory diffs.
4. **Server-triggered push notifications** (Firebase Cloud Messaging) for same-day room changes and cancellations, complementing local weekly reminders.
5. **Configurable reminder lead time** (5, 10, 15, or 30 minutes) and per-subject mute options.
6. **Vacant break and back-to-back indicators** between consecutive classes, plus building and floor hints parsed from room codes (such as `NGE204`).
7. **Exceptions calendar** for holidays, suspensions, exam weeks, and make-up classes.
8. **Light theme and localization** (English/Filipino), along with accessibility passes for text scaling and contrast.
9. **Attendance and class-completion tracking** to tie the Daily Goal rings to verified attendance.
10. **CI/CD and hosting** with GitHub Actions running `flutter analyze` and `flutter test`, plus Firebase Hosting and mobile store distribution.
