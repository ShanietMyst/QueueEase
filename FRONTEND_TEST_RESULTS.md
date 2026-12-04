# Frontend Test Results

Fresh local checks performed on 2026-12-04 against the release candidate:

| Check | Result | Evidence / scope |
|---|---|---|
| npm.cmd test | PASS | 17 files, 116 tests. Includes calendar fixture/classifier and mocked adapter tests plus existing component/domain tests. |
| npm.cmd run lint | PASS | ESLint completed without errors. |
| npm.cmd run build -- --mode github-pages | PASS | GitHub Pages mode production build completed. |
| Browser visual review / manual portal E2E | NOT RUN | No browser workflow was exercised in this verification. |
| Live Supabase booking, availability, and RLS workflow | NOT VERIFIED | Tests use local fixtures/mocks and do not query production. |

Calendar fixture tests cover normalized availability states and date/capacity rules. Supabase adapter tests mock RPC responses and verify mapping, calls, and error handling. They do not prove deployed RPC signatures, production grants/RLS, current catalog or availability, persistence, or successful booking. The isolated SQL suite is separate and is not a browser or production integration test.