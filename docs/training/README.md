# QueueEase training data

## Browser training mode

The browser demo contains fictional, repeatable training records. It is separate from live Supabase mode and is labelled **Demo mode**. Start it locally from PowerShell:

```powershell
$env:VITE_QUEUEEASE_DATA_MODE = 'demo'
npm.cmd run dev
```

Choose one of the demo patient, department staff, or administrator accounts on the sign-in screen. No password or Supabase account is used. Changes are stored in this browser only. Use **Reset demo data** in the sidebar to restore the sample catalog and records. The catalog is explicitly marked `TRAINING SAMPLE` in its descriptions.

The sample catalog includes nine fictional departments and 25 services, including General Medicine, Pediatrics, Obstetrics and Gynecology, Dental Services, Laboratory Services, Radiology and Imaging, Ophthalmology, Minor Surgery, and Pharmacy. Sample services include morning and afternoon availability, full and disabled slots, and unpublished dates. Dates are generated from the Asia/Manila business date.

The SQL fixture also contains examples of pending, confirmed, rejected, and cancelled appointments; waiting, serving, and completed queues; and announcement notifications with an audit entry. All fixture text is marked `TRAINING SAMPLE` and all identities are test-only UUIDs created by the disposable runner. The fixture does not assign passwords or create browser-login accounts. To exercise the live local auth flow, register a patient through Supabase Auth, then have an authorized administrator enable staff role and assign the department through the portal.

## Disposable SQL workflow fixture

Run `supabase/tests/run_local_workflow_tests.ps1` to create a network-disabled Docker PostgreSQL container, apply local migrations, create fictional auth fixtures through the test setup, run behavior assertions, seed the training records twice to verify idempotency, and remove the named test container when finished. This workflow is intentionally disposable; it does not create a persistent training database or browser-login credentials.

`training_sample_seed.sql` requires a transaction/session opt-in set by that runner. Do not run it against a hosted or shared database. Never use training rows as hospital records. The runner does not connect to a hosted Supabase project. It requires Docker and removes only the named disposable test container that it creates; no persistent local training database is provided.
