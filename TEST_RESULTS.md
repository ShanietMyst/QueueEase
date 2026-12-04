# Test Results

Local calendar implementation verified on 2026-12-02. See [FRONTEND_TEST_RESULTS.md](FRONTEND_TEST_RESULTS.md) for detailed scope.

| Check | Result |
|---|---|
| `npm.cmd test` | PASS - 8 files, 54 tests |
| `npm.cmd run lint` | PASS |
| `npm.cmd run build` | PASS WITH WARNING - JS 535.24 kB, CSS 60.86 kB; Vite advises code splitting above 500 kB |
| Browser rendered E2E | NOT RUN - no browser automation available |
| Supabase integration/RLS | NOT IMPLEMENTED - hosted API schema inspection returned HTTP 401; no adapter or migration applied |

Calendar tests use labeled synthetic fixtures. They do not prove hosted database behavior, production authorization, or pixel-level rendering.