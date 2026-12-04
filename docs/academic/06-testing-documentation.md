# QueueEase Testing and Verification

## Automated tests

The repository's `npm test` script runs Vitest. At the time this document was prepared, the suite completed with **5 test files passed and 21 tests passed**. The tests cover calendar helper behavior, Manila timestamp and CSV formatting helpers, a dependency-upgrade specification, and the deferred mobile-number normalization/CORS helpers. Passing unit tests do not prove browser-to-Supabase or database integration.

## Build

`npm run build` completed successfully with Vite. The main JavaScript bundle was approximately 529 kB and exceeded Vite's 500 kB advisory chunk-size threshold; the build still completed. This is a bundle-size notice, not evidence of a failed build.

## Lint

The full `npm run lint` check reports two `react-hooks/set-state-in-effect` errors in `src/App.jsx`, in `SystemSettings` and the auth initialization effect. These findings are outside the login changes and were present before this cleanup task; no unrelated change was made to suppress them. The targeted lint command for the changed frontend source reports only those same two findings.

## Source inspection

Patient and administrator screens and their Supabase calls were reviewed in source. This is not manual end-to-end workflow testing. No browser session, test account, or live Supabase database was used.

## Manual verification status

| Workflow | Status |
|---|---|
| Patient registration | Source-inspected; hosted Auth/profile trigger unverified. |
| Email/password login | Source-inspected; hosted Auth unverified. |
| View appointment dates and slots | Calendar helper tests pass; hosted availability RPC and rendered browser flow unverified. |
| Select an available slot | Source-inspected; browser interaction and current live availability unverified. |
| Submit an appointment | Source and local RPC design inspected; hosted RPC behavior unverified. |
| View appointment status | Source-inspected; hosted appointment and queue reads unverified. |
| Cancel an eligible appointment | Source and local RPC design inspected; hosted cancellation behavior unverified. |
| Administrator login and dashboard | Source-inspected; live Auth, role, admin membership, summary RPC, and RLS unverified. |
| Review, approve, or reject appointments | Source and local RPC design inspected; hosted RPC behavior unverified. |
| Manage schedules | Source and local RPC design inspected; hosted RPC behavior unverified. |
| View and manage queue records | Source and local RPC design inspected; hosted reads and writes unverified. |
| Access notifications and activity | Source and local SQL inspected; live reads, writes, and triggers unverified. |

## Limitations

The local SQL files do not prove the hosted schema. No SQL was executed, no hosted database was accessed, and no deployment was performed. Consequently there are no verified live test results, real-user results, performance measurements, or production availability claims in this report.
