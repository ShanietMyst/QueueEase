const KNOWN_APPOINTMENT_STATUSES = ['Pending', 'Confirmed', 'Rejected', 'Cancelled', 'Completed']

export function summarizeAdminOperations(appointments = [], queues = []) {
  const statusCounts = Object.fromEntries(KNOWN_APPOINTMENT_STATUSES.map((status) => [status, 0]))
  const byDepartment = new Map()

  for (const appointment of appointments) {
    const status = String(appointment.status || 'Unknown')
    statusCounts[status] = (statusCounts[status] || 0) + 1
    const department = appointment.department_name || 'Unassigned / legacy'
    const row = byDepartment.get(department) || { department, total: 0, pending: 0, confirmed: 0, completed: 0 }
    row.total += 1
    if (status === 'Pending') row.pending += 1
    if (status === 'Confirmed') row.confirmed += 1
    if (status === 'Completed') row.completed += 1
    byDepartment.set(department, row)
  }

  return {
    totalAppointments: appointments.length,
    statusCounts,
    departments: [...byDepartment.values()].sort((left, right) => left.department.localeCompare(right.department)),
    waiting: queues.reduce((count, department) => count + (department.waiting?.length || 0), 0),
    serving: queues.filter((department) => Boolean(department.currently_serving)).length,
    activeDepartments: queues.length,
  }
}
