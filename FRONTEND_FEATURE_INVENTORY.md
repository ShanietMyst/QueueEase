# Frontend Feature Inventory

| Experience | Feature | Status | Notes |
|---|---|---|---|
| Active frontend | Patient, Staff, Administrator, Public Display demo routes | Restored locally | Mounted through `src/main.jsx` ? `src/demo/DemoApp.jsx`; browser-only sample data, not production authentication or records |
| Patient | Dashboard, appointments/history, queue, notifications, profile | Present in active demo | Local browser demo workflows |
| Patient | Full booking form and compact calendar | Present in active demo | Patient information, department/service fields, purpose, date/time area, notes; no fake appointment success |
| Patient | Availability colors | Implemented and tested with labeled fixtures | Green means eligible capacity, red means all eligible slots full, gray means unavailable; production calendar currently fails closed with no backend schedules |
| Patient | Department/service selection and booking persistence | Blocked | Approved hospital catalog and verified backend adapter unavailable; controls/submission disabled |
| Administrator | Dashboard, queue, departments, services, staff, schedules, appointments, reports, announcements, settings, activity | Present in active demo | Sample data and local browser behavior only; not hospital management in production |
| Staff | Queue and check-in workflows | Present in active demo | Demo records only; no production authorization or persistence |
| Backend | Transactional capacity, hosted persistence, RLS | Not verified/connected | Requires authorized Supabase inspection and approved catalog |
| Checks | Tests, lint, production build | Passed locally | 54 tests across 8 files; no browser E2E tool available |
