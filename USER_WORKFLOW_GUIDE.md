# QueueEase User Workflow Guide

The current user-facing workflows run in a frontend-only demo. Use fictitious data only. See [FRONTEND_DEMO_WORKFLOWS.md](FRONTEND_DEMO_WORKFLOWS.md) for the complete sequence and demo accounts.

## Patient

1. Choose the patient demo account or create a local patient demo profile.
2. Request an appointment by selecting a department, service, available date, and time slot.
3. Track Pending, Confirmed, Rejected, Cancelled, and Completed appointment states.
4. Appointment confirmation does not assign a queue number.
5. For a confirmed appointment on the current demo date, department staff verifies arrival and checks the patient in.
6. Follow the assigned queue status and read patient notifications.
7. Update the demo profile name and phone number if needed.

## Department staff

1. Select a staff demo account. Its assigned department is shown in the staff workspace.
2. Review confirmed appointments under **Appointment check-in** and verify details before admitting to the queue.
3. Use **Queue management** to call the next waiting patient, recall, skip, complete, mark no-show, or return a skipped record to waiting.
4. Review department queue activity history.

## Administrator

1. Review and confirm/reject pending requests.
2. Manage departments, services, staff demo assignments, schedules, and booking periods.
3. Monitor all department queues at once or filter to a department.
4. Review derived reports, activity history, announcements, and display settings.

## Public display

Open **Public display** from a portal top bar or the entry screen. It projects queue numbers and department status only; it does not render sample patient names.

## Limits

This is not a real authentication or hospital service. State resides in browser localStorage and can be edited. No Supabase connection, real notifications, production access control, or real patient data is involved. Reset demo data from the left sidebar.
