# QueueEase System Feature Inventory

This repository now has a frontend-only multi-department demo. See [FRONTEND_FEATURE_INVENTORY.md](FRONTEND_FEATURE_INVENTORY.md) for feature-level detail and [SUPABASE_INTEGRATION_PLAN.md](SUPABASE_INTEGRATION_PLAN.md) for remaining backend integration requirements.

| Layer / capability | Current status | Limitation |
|---|---|---|
| Patient experience | IMPLEMENTED IN FRONTEND DEMO | Local accounts/data only; no real authentication or hospital connection |
| Staff portal | IMPLEMENTED IN FRONTEND DEMO | Department scope is simulated in browser state only |
| Administrator portal | IMPLEMENTED IN FRONTEND DEMO | Management/report values derive from browser demo records |
| Multi-department queues | IMPLEMENTED IN FRONTEND DEMO | Per-department sample queues and prefixes; no hosted schema support verified |
| Public queue display | IMPLEMENTED IN FRONTEND DEMO | Renders a privacy-limited projection of sample queue numbers |
| Booking/calendar and capacity | IMPLEMENTED IN FRONTEND DEMO | Shared demo reducer enforces frontend sample rules only |
| Notifications/activity | IMPLEMENTED IN FRONTEND DEMO | Local generated records; no email/SMS/service delivery |
| Supabase auth, persistence, RLS, RPCs | NOT CONNECTED IN THIS PHASE | Requires separate reviewed integration work and real tests |
| Legacy PHP/MySQL backend | INACTIVE / PRESERVED | Not part of active frontend and not modified in this phase |

The previous local Supabase-connected source and local migrations remain in the workspace for a later review. Their presence does not establish current hosted database behavior. No Supabase connection was made in the frontend phase.
