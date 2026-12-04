# Frontend Test Results

Checks performed locally on 2026-12-02. No authenticated Supabase session or database connection was established; read-only API schema inspection returned HTTP 401.

| Check | Result | Evidence |
|---|---|---|
| `npm.cmd test` | PASS | 8 files, 54 tests passed; includes green/red/gray calendar fixtures, department/service isolation, partial/full capacity, unpublished/disabled/closed/out-of-window/past/deadline states, capacity status policy, Manila date boundary, and fail-closed backend interface, plus existing demo workflow tests. |
| `npm.cmd run lint` | PASS | ESLint completed without errors. |
| `npm.cmd run build` | PASS WITH WARNING | Vite production build succeeded; JS 535.24 kB and CSS 60.86 kB (uncompressed). Vite reported the JavaScript chunk exceeds its 500 kB advisory threshold. |
| Browser-based visual review | NOT RUN | No browser automation/browser inspection tool was available in the session. |
| Manual four-portal E2E in browser | NOT RUN | Workflow behavior is unit-tested at the demo reducer level; visual interaction testing remains for human review. |
| Supabase integration / RLS | BLOCKED / NOT IMPLEMENTED | Hosted schema/API inspection returned HTTP 401; no backend adapter or migration was applied. |

The suite includes calendar rule functions, the fail-closed gateway contract, and demo reducer actions/selectors; it does not exercise actual pointer/keyboard interaction in a browser. Responsive layouts were implemented in CSS but not inspected in a rendered browser at each breakpoint.

