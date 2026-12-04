# QueueEase System Architecture

## Frontend

The browser application is a single-page application using React 19, JavaScript/JSX, and Vite. `src/main.jsx` mounts `src/App.jsx`; `src/App.jsx` contains the page and workflow components. Shared availability-calendar and Manila-time/CSV helpers are in `src/lib/`. Vite uses the React and Tailwind CSS plugins. The CSS is maintained in `src/index.css` and `src/App.css`.

The declared runtime dependencies are React and React DOM (`^19.3.1`), Supabase JS (`^2.119.0`), Tailwind CSS (`^4.3.5`), and the Tailwind Vite plugin (`^4.3.5`). Development/build tooling includes Vite (`^8.3.6`), the Vite React plugin (`^6.1.2`), ESLint (`^10.14.0`), and Vitest (`latest` in `package.json`). The tests use Vitest; no React browser end-to-end test framework is declared.

## Backend and Supabase integration

The active client is `src/lib/supabase.js`. It creates a Supabase JavaScript client only when `VITE_SUPABASE_URL` and `VITE_SUPABASE_PUBLISHABLE_KEY` are provided. The browser uses the publishable key; no service-role credential belongs in frontend configuration.

The frontend uses Supabase Auth, PostgREST table reads/limited updates, and PostgreSQL RPCs. Expected database behavior is defined in local SQL files under `supabase/migrations/` and `supabase/drafts/`. Several of these files identify themselves as review material; neither their presence nor frontend calls prove that hosted definitions have been applied.

The `backend/` directory contains PHP/MySQL source and SQL artifacts identified by the project README as inactive legacy material. It is not imported or called by the active React application.

## Authentication and authorization

Registration calls `supabase.auth.signUp` with email, password, full-name metadata, and contact-number metadata. The local initial SQL migration defines an Auth-user-created trigger intended to create a corresponding `public.users` profile. Login uses `supabase.auth.signInWithPassword` with an email address. Mobile-number login has been removed from the active UI and is deferred.

After Auth state changes, the frontend reads the matching `public.users` profile and, for administrators, checks the `administrators` record. The local SQL defines private helper functions and row-level security policies to scope access by active user, ownership, or administrator privileges. The hosted policy/function state has not been verified.

## Database interaction

Patient availability is requested through `get_available_slots`; appointment booking and cancellation call `book_appointment` and `cancel_appointment`. Administrative operations call RPCs for decisions, schedules, queue status/advancement, account activity, and announcements. Read paths use scoped table queries and selected summary/snapshot RPCs. Booking capacity and queue allocation rules are described in local SQL functions; their live behavior remains unverified.

## Application structure

```text
src/
  App.jsx                 Application screens and orchestration
  App.css, index.css      Application and global styles
  lib/supabase.js         Browser Supabase client
  lib/bookingCalendar.js  Calendar layout and availability helpers
  lib/queueeaseFormatting.js Manila time and CSV helpers
supabase/
  migrations/             Locally stored schema/function SQL
  drafts/                 Review-only or staged SQL drafts
  functions/              Deferred mobile-login Edge Function and helpers
backend/                  Inactive legacy PHP/MySQL material
```

## Configuration and deployment

The Vite base path is `/QueueEase/` in `github-pages` mode and `/` otherwise. The repository contains a GitHub Pages workflow under `.github/workflows/`; its presence is deployment configuration, not evidence of a completed deployment. Supabase URL, Auth settings, database objects, and deployment state require separate project-side verification.
