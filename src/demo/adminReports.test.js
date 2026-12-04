import { describe, expect, it } from 'vitest'
import { summarizeAdminOperations } from './adminReports'

describe('administrator operational reports', () => {
  it('summarizes appointment statuses and department relationships', () => {
    const report = summarizeAdminOperations([
      { status: 'Pending', department_name: 'Medicine' },
      { status: 'Confirmed', department_name: 'Medicine' },
      { status: 'Completed', department_name: 'Laboratory' },
      { status: 'Cancelled', department_name: null },
    ])

    expect(report.totalAppointments).toBe(4)
    expect(report.statusCounts).toMatchObject({ Pending: 1, Confirmed: 1, Completed: 1, Cancelled: 1 })
    expect(report.departments).toEqual([
      { department: 'Laboratory', total: 1, pending: 0, confirmed: 0, completed: 1 },
      { department: 'Medicine', total: 2, pending: 1, confirmed: 1, completed: 0 },
      { department: 'Unassigned / legacy', total: 1, pending: 0, confirmed: 0, completed: 0 },
    ])
  })

  it('counts queue data from department snapshots without patient details', () => {
    const report = summarizeAdminOperations([], [
      { department_name: 'Medicine', currently_serving: 'MED-001', waiting: ['MED-002', 'MED-003'] },
      { department_name: 'Laboratory', currently_serving: null, waiting: [] },
    ])

    expect(report).toMatchObject({ totalAppointments: 0, waiting: 2, serving: 1, activeDepartments: 2 })
  })
})
