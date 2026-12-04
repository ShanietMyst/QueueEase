import { createCalendarCells } from '../lib/bookingCalendar'
import { classifyAppointmentDate } from '../lib/appointmentAvailability'
import { manilaDateString } from '../lib/businessDate'

const weekdays = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat']

function dateKey(year, monthIndex, day) {
  return `${year}-${String(monthIndex + 1).padStart(2, '0')}-${String(day).padStart(2, '0')}`
}

function displayMonth(month) {
  return new Intl.DateTimeFormat('en-PH', { month: 'long', year: 'numeric', timeZone: 'UTC' }).format(month)
}

/** Patient-facing compact calendar. Empty schedules are intentional until the backend gateway is configured. */
export function AppointmentCalendar({ month, setMonth, schedules = [], selectedDate = '', onSelectDate = () => {}, loading = false }) {
  const year = month.getUTCFullYear()
  const monthIndex = month.getUTCMonth()
  const cells = createCalendarCells(year, monthIndex)
  const today = manilaDateString()
  const moveMonth = (offset) => setMonth((current) => new Date(Date.UTC(current.getUTCFullYear(), current.getUTCMonth() + offset, 1)))

  return <section className="patient-calendar-compact" aria-label="Appointment availability calendar">
    <div className="patient-calendar-head"><div><strong>{displayMonth(month)}</strong><small>{loading ? 'Loading published availability…' : 'Published appointment availability'}</small></div><div><button type="button" aria-label="Previous month" onClick={() => moveMonth(-1)}>‹</button><button type="button" aria-label="Next month" onClick={() => moveMonth(1)}>›</button></div></div>
    <div className="patient-calendar-legend"><span><i className="green" /> Available</span><span><i className="red" /> Fully booked</span><span><i className="gray" /> Unavailable</span></div>
    <div className="patient-calendar-grid"><div className="patient-calendar-weekdays">{weekdays.map((day) => <span key={day}>{day}</span>)}</div><div className="patient-calendar-days">{cells.map((day, index) => {
      if (!day) return <span aria-hidden="true" key={`empty-${index}`} />
      const key = dateKey(year, monthIndex, day)
      const availability = classifyAppointmentDate({ date: key, schedules, today })
      const reasonLabel = {
        remaining_capacity: 'available',
        capacity_full: 'fully booked',
        administrator_disabled: 'disabled by the hospital',
        schedule_unpublished: 'not published',
        booking_period_unpublished: 'booking period not published',
        booking_period_closed: 'booking period closed',
        past_date: 'past date',
        unavailable: 'unavailable',
      }[availability.reason] || 'unavailable'
      const available = availability.status === 'available' && !loading
      return <button type="button" disabled={!available} aria-pressed={selectedDate === key} onClick={() => onSelectDate(key)} className={`status-${availability.status} ${selectedDate === key ? 'selected' : ''}`} data-availability-reason={availability.reason} aria-label={`${key}, ${reasonLabel}${available ? ', selectable' : ''}`} key={key}>{day}</button>
    })}</div></div>
    <p className="patient-calendar-status" role="status">{loading ? 'Checking published schedules…' : schedules.length ? 'Dates with remaining published capacity are selectable.' : 'No published availability for this department and service in this month.'}</p>
  </section>
}
