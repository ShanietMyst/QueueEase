# Test Results

Fresh local verification on 2026-12-04 for the current release candidate:

| Check | Result |
|---|---|
| npm.cmd test | PASS - 17 files, 116 tests |
| npm.cmd run lint | PASS |
| npm.cmd run build -- --mode github-pages | PASS |
| Isolated SQL workflow suite | Previously reported PASS; not rerun on this date |
| Browser end-to-end workflow | NOT VERIFIED |
| Live patient booking / availability / invitation email | NOT VERIFIED |

Frontend tests include synthetic calendar fixtures and mocked Supabase adapter responses. The isolated SQL suite uses a local disposable database. Neither is a production end-to-end test. Production object/history facts are summarized in the operations runbook; do not infer live availability or booking success from object presence.