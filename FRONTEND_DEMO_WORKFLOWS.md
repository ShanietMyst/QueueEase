# Frontend Demo Workflows

## Demo accounts

At entry, select one of the demo roles and an account. The role selector opens the selected sample account directly; no password is requested, stored, or validated. Patient account: `patient@demo.queueease`. Administrator: `admin@demo.queueease`. Staff: `lab.staff@demo.queueease`, `consult.staff@demo.queueease`, `pharmacy.staff@demo.queueease`, or `radiology.staff@demo.queueease`. These are fictitious demo identities.

## Patient booking

1. Sign in as the patient demo.
2. Open **Appointment availability** to inspect the isolated test-fixture calendar.
3. Green, red, and gray dates show the local rule preview. It is not sourced from hospital departments, services, schedules, browser demo records, or Supabase.
4. A green fixture date exposes test time slots and remaining capacity. The booking control stays disabled; no appointment is submitted.
5. The calendar becomes live only after a reviewed backend adapter, hosted schema/permissions check, and hospital-approved department/service catalog are available.

## Arrival and queue operations

1. Select the staff account assigned to the appointment's department.
2. Open **Appointment check-in** and choose **Verify & check in** for a confirmed appointment scheduled today.
3. Verify the displayed demo details and confirm check-in. The department receives its next prefix-based number; repeating check-in is rejected.
4. Use **Call next**, **Recall**, **Skip**, **Complete**, **Mark no-show**, or **Return to waiting**. Completing an appointment marks its linked appointment Completed.
5. The patient queue view, admin monitor, public display, activity history, and notifications read from the same state.

## Hospital-wide monitoring and public display

1. Choose the administrator demo account and open **Overview** or **Queue monitor**.
2. Review all department summaries or select one department to inspect its queue records.
3. Open **Public display** from the top bar, or use the public display choice on the entry screen. The large-screen display shows department, serving number, next numbers, and waiting count. It does not render patient names.

## Administration

Use the administrator navigation to add/edit departments, services, staff assignments, schedules, booking periods, announcements, and display settings. New schedules start unpublished. Booking periods can be published/opened/closed independently. Reports and activity are calculated from the current demo snapshot.

## Reset

Use **Reset demo data** from the left sidebar to restore the bundled sample records. State is stored in this browser's localStorage and shared across same-origin tabs.

## Demo boundary

All non-calendar demo role checks and workflow rules run in the browser. The patient calendar preview uses synthetic fixtures and cannot book. The demo is for interface review only. Do not use real patient details, real credentials, or treat a demo confirmation as a real appointment.
