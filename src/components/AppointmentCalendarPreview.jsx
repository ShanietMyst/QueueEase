import { useMemo, useState } from 'react'
import { createCalendarCells } from '../lib/bookingCalendar'
import {
  classifyAppointmentDate,
  createCalendarTestFixtures,
  getEligibleSlotsForDate,
} from '../lib/appointmentAvailability'
import './AppointmentCalendarPreview.css'

function dateKey(year, monthIndex, day) {
  return `${year}-${String(monthIndex + 1).padStart(2, '0')}-${String(day).padStart(2, '0')}`
}

function displayDate(value, options = { weekday: 'long', month: 'long', day: 'numeric', year: 'numeric' }) {
  const [year, month, day] = value.split('-').map(Number)
  return new Intl.DateTimeFormat('en-PH', { ...options, timeZone: 'UTC' }).format(new Date(Date.UTC(year, month - 1, day, 12)))
}

export function AppointmentCalendarPreview() {
  const [fixture] = useState(() => createCalendarTestFixtures())
  const [month, setMonth] = useState(() => {
    const [year, monthNumber] = fixture.month.split('-').map(Number)
    return new Date(Date.UTC(year, monthNumber - 1, 1))
  })
  const [departmentId, setDepartmentId] = useState('TEST-DEPARTMENT-A')
  const [serviceId, setServiceId] = useState('TEST-SERVICE-A')
  const [selectedDate, setSelectedDate] = useState('')
  const [selectedScheduleId, setSelectedScheduleId] = useState('')
  const services = fixture.services.filter((service) => service.departmentId === departmentId)
  const monthKey = `${month.getUTCFullYear()}-${String(month.getUTCMonth() + 1).padStart(2, '0')}`
  const monthTitle = new Intl.DateTimeFormat('en-PH', { month: 'long', year: 'numeric', timeZone: 'UTC' }).format(month)
  const cells = createCalendarCells(month.getUTCFullYear(), month.getUTCMonth())
  const monthSchedules = useMemo(
    () => monthKey === fixture.month
      ? fixture.schedules.filter((schedule) => schedule.departmentId === departmentId && schedule.serviceId === serviceId)
      : [],
    [departmentId, fixture.month, fixture.schedules, monthKey, serviceId],
  )
  const selectedDay = selectedDate
    ? classifyAppointmentDate({ date: selectedDate, schedules: monthSchedules, today: fixture.today, now: fixture.now })
    : null
  const selectedSlots = selectedDay?.status === 'available'
    ? getEligibleSlotsForDate({ date: selectedDate, schedules: monthSchedules, today: fixture.today, now: fixture.now })
    : []

  function moveMonth(offset) {
    setMonth((current) => new Date(Date.UTC(current.getUTCFullYear(), current.getUTCMonth() + offset, 1)))
    setSelectedDate('')
    setSelectedScheduleId('')
  }

  function selectDepartment(nextDepartmentId) {
    const nextServiceId = fixture.services.find((service) => service.departmentId === nextDepartmentId)?.id || ''
    setDepartmentId(nextDepartmentId)
    setServiceId(nextServiceId)
    setSelectedDate('')
    setSelectedScheduleId('')
  }

  function selectService(nextServiceId) {
    setServiceId(nextServiceId)
    setSelectedDate('')
    setSelectedScheduleId('')
  }

  return <section className="appointment-calendar-preview panel" aria-label="Appointment calendar test fixture preview">
    <div className="calendar-fixture-notice" role="note">
      <strong>{fixture.label}</strong>
      <span>This preview is isolated from browser demo records. Selecting a date or time does not create an appointment.</span>
    </div>
    <div className="panel-heading calendar-heading">
      <div><h2>Monthly availability preview</h2><p>Green means capacity remains. Red means every eligible slot is full. Gray means unavailable.</p></div>
      <div className="calendar-month-controls">
        <button type="button" className="button button-outline button-small" aria-label="Previous month" onClick={() => moveMonth(-1)}>‹</button>
        <strong aria-live="polite">{monthTitle}</strong>
        <button type="button" className="button button-outline button-small" aria-label="Next month" onClick={() => moveMonth(1)}>›</button>
      </div>
    </div>
    <div className="calendar-fixture-filters">
      <label>Fixture department<select value={departmentId} onChange={(event) => selectDepartment(event.target.value)}>{fixture.departments.map((department) => <option key={department.id} value={department.id}>{department.name} (test fixture)</option>)}</select></label>
      <label>Fixture service<select value={serviceId} onChange={(event) => selectService(event.target.value)}>{services.map((service) => <option key={service.id} value={service.id}>{service.name} (test fixture)</option>)}</select></label>
    </div>
    <div className="calendar-legend" aria-label="Availability legend">
      <span><i className="legend-green" /> Available</span>
      <span><i className="legend-red" /> Fully booked</span>
      <span><i className="legend-gray" /> Unavailable</span>
    </div>
    <div className="booking-calendar-content">
      <div className="calendar-month-grid">
        <div className="calendar-weekdays" aria-hidden="true">{['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'].map((weekday) => <span key={weekday}>{weekday}</span>)}</div>
        <div className="calendar-days">{cells.map((day, index) => {
          if (day === null) return <span className="calendar-day calendar-day-empty" key={`empty-${index}`} aria-hidden="true" />
          const key = dateKey(month.getUTCFullYear(), month.getUTCMonth(), day)
          const availability = classifyAppointmentDate({ date: key, schedules: monthSchedules, today: fixture.today, now: fixture.now })
          const label = availability.status === 'available' ? 'Available'
            : availability.status === 'full' ? 'Fully booked' : 'Unavailable'
          const remaining = availability.status === 'available'
            ? availability.slots.reduce((total, slot) => total + slot.remainingCapacity, 0)
            : 0
          return <button
            type="button"
            key={key}
            disabled={availability.status !== 'available'}
            className={`calendar-day calendar-day-${availability.status} ${selectedDate === key ? 'calendar-day-selected' : ''}`}
            aria-label={`${displayDate(key)}, ${label}${availability.status === 'available' ? `, ${remaining} spaces remaining` : ''}`}
            aria-pressed={selectedDate === key}
            onClick={() => { setSelectedDate(key); setSelectedScheduleId('') }}
          ><span className="calendar-day-number">{day}</span><span className="calendar-day-count">{availability.status === 'available' ? `${remaining} left` : availability.status === 'full' ? 'Full' : 'Unavailable'}</span></button>
        })}</div>
      </div>
      <aside className="calendar-selected-day" aria-live="polite">
        <h3>{selectedDate ? displayDate(selectedDate) : 'Select an available date'}</h3>
        {selectedSlots.length ? <fieldset className="booking-time-slots">
          <legend>Test fixture time slots</legend>
          {selectedSlots.map((slot) => <label className="booking-time-slot" key={slot.scheduleId}>
            <input
              type="radio"
              name="fixture-time-slot"
              value={slot.scheduleId}
              checked={selectedScheduleId === slot.scheduleId}
              disabled={slot.remainingCapacity < 1}
              onChange={() => setSelectedScheduleId(slot.scheduleId)}
            />
            <span><strong>{slot.startTime} - {slot.endTime}</strong><small>{slot.remainingCapacity} of {slot.capacity} spaces remaining</small></span>
          </label>)}
        </fieldset> : <p>{selectedDate ? 'No bookable test fixture slots are available for this date.' : 'Choose a green date to inspect its test fixture slots.'}</p>}
        <button type="button" className="button button-primary" disabled>
          Live booking is not connected
        </button>
        <p className="calendar-backend-status">Booking is disabled in this preview. Live availability requires the authorized backend and approved catalog.</p>
      </aside>
    </div>
  </section>
}
