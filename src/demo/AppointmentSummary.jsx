import { prettyDate } from './helpers'
import { Badge, Empty, Icon } from './ui'

export function AppointmentCard({ state, item }) {
  if (!item) return <Empty title="No upcoming appointments" text="Your next visit will appear here." />
  return <div className="appointment-card">
    <div className="date-tile">
      <strong>{new Date(`${item.date}T12:00:00+08:00`).toLocaleDateString('en-PH', { day: 'numeric', timeZone: 'Asia/Manila' })}</strong>
      <span>{new Date(`${item.date}T12:00:00+08:00`).toLocaleDateString('en-PH', { month: 'short', timeZone: 'Asia/Manila' }).toUpperCase()}</span>
    </div>
    <div className="appointment-card-main">
      <div className="row-between"><strong>{item.purpose}</strong><Badge status={item.status} /></div>
      <span>{state.departments.find((department) => department.id === item.departmentId)?.name} - {state.services.find((service) => service.id === item.serviceId)?.name}</span>
      <small><Icon name="clock" /> {prettyDate(item.date)} - {item.time}</small>
    </div>
  </div>
}
