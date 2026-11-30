# QueueEase

QueueEase is an appointment and queue-management application built with React 19 and Vite. Its active backend is Supabase: PostgreSQL for application data, Supabase Auth for identity and sessions, and PostgreSQL RPC functions for server-side business rules. Supabase also hosts the backend services. The React app connects directly to Supabase using its project URL and publishable key.

## Requirements

- Node.js 20.19+ or 22.12+
- npm
- A Supabase project configured for QueueEase
- A modern browser

## Local development

Create `.env.local` in the project root with the Supabase project URL and publishable key:

```env
VITE_SUPABASE_URL=https://your-project.supabase.co
VITE_SUPABASE_PUBLISHABLE_KEY=your-supabase-publishable-key
```

Then install dependencies and start Vite:

```powershell
npm ci
npm run dev
```

Open the local URL printed by Vite, normally `http://localhost:5173`.

Never put a Supabase `service_role` key, database password, or other server secret in a `VITE_` variable. Vite variables are included in browser code. Use the publishable key and enforce access through PostgreSQL grants, row-level security, and authorized RPC functions.

## Supabase database changes

The configured project reference is `thwuxazrlrkcfjjvozab`. The hosted schema could not be fully introspected from this workspace; frontend calls identify expected objects but do not confirm deployed columns, signatures, grants, or policies. Local SQL under `supabase/` is untracked review material, not proof that any migration or database object is deployed. Do not apply it or assume it matches the hosted database.

The frontend uses the existing `users`, `administrators`, `appointments`, `queue_records`, `schedules`, `activity_logs`, and `notifications` objects, plus the `get_available_slots`, `book_appointment`, appointment/queue administration, profile, and queue snapshot RPCs. The live columns, signatures, grants, and row-level security policies have not been independently confirmed.

## GitHub Pages deployment

The workflow in [`.github/workflows/deploy-pages.yml`](.github/workflows/deploy-pages.yml) builds and deploys the frontend to GitHub Pages. Set these GitHub Actions repository or environment variables for the deployment environment:

- `VITE_SUPABASE_URL`
- `VITE_SUPABASE_PUBLISHABLE_KEY`

The workflow checks that both values are present before building. GitHub Pages hosts the static frontend; QueueEase's active backend, database, authentication, and RPCs remain hosted by Supabase. Configure Supabase Auth's allowed site and redirect URLs for the local frontend and deployed site.

## Active application features

The React app provides patient registration, email/password login, patient appointment and queue views, notifications, and admin appointment, schedule, queue, reporting, announcement, and account workflows. Mobile numbers are retained as patient contact information; mobile-number login is deferred, and its Edge Function and review-only SQL remain inactive. Appointment booking uses the existing availability RPC and booking workflow; it does not depend on the local service-catalog or publication drafts.

Do not treat the presence of a screen or a local SQL draft as proof that its end-to-end workflow is deployed. Verify frontend behavior, RPC implementation, authorization, and database objects for each feature.

## Checks

```powershell
npm run lint
npm run build
npm test
```

## Inactive legacy files

The `backend/` PHP/MySQL files and their migrations are retained as inactive legacy material. They are not part of QueueEase's active application or deployment. Do not run them, connect to them, copy them into a web server, or use them to implement new features. All new application work uses the existing React/Vite and Supabase architecture.
