# Supabase Calendar Integration Status and Plan

## Current status

The active application mounts src/ActiveApp.jsx and uses the Supabase-backed src/demo/LiveApp.jsx by default. Browser demo mode is selected only when VITE_QUEUEEASE_DATA_MODE=demo is explicitly configured. Active RPC adapters are in src/lib/integration/supabaseAdapters.js; the patient calendar gateway is connected to catalog, availability, and booking RPC calls through that adapter.

This verifies source wiring only. Automated frontend tests use fixtures and mocked Supabase responses. Production object/history facts supplied for this review do not establish live schedule availability, booking success, RLS behavior, invitation email delivery, or an end-to-end browser workflow. Do not use fixture results as live production evidence. No production data or settings were changed for this documentation review.

## Local interface contract

The availability gateway normalizes responses and submits bookings through the injected adapter. The active Supabase adapter calls the department-aware catalog, calendar, and booking RPCs. Fixture and mocked adapter tests validate frontend rules/mapping only; src/components/AppointmentCalendarPreview.jsx is a separate fixture-driven preview, not the live calendar.

## Required before production end-to-end claims

1. Restore authorized Supabase access and inspect the exact hosted schema and migration history.
2. Obtain the hospital-approved department/service catalog.
3. Verify schedule, booking-period, appointment, capacity, RPC, and RLS contracts.
4. For any code changes, keep adapter calls behind the gateway and expose no privileged credentials to the browser.
5. Verify transactional capacity enforcement, authorization boundaries, persistence, Manila date boundaries, and concurrent booking behavior in an authorized nonproduction or controlled environment before claiming production behavior.

Do not apply local migration drafts without reconciling them against the verified hosted migration history. Do not infer real departments or services from fixtures or local drafts. Source wiring does not establish that production availability is currently offered or that booking succeeds. Do not claim either until a live, authorized smoke test verifies it.
