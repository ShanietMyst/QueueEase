import { describe, expect, it } from 'vitest'
import { activityActionLabel, activityActorLabel, filterActivityRows, formatActivityDate, summarizeActivityDetails } from './activityPresentation'

describe('administrator activity presentation', () => {
  it('uses human-readable labels for known recorded actions and preserves unknown action meaning', () => {
    expect(activityActionLabel('appointment_confirmed')).toBe('Appointment confirmed')
    expect(activityActionLabel('department_schedule_saved')).toBe('Department schedule saved')
    expect(activityActionLabel('new_action_type')).toBe('New Action Type')
  })

  it('does not invent actor names and includes an id only when the audit row has one', () => {
    expect(activityActorLabel('administrator', null)).toBe('Administrator')
    expect(activityActorLabel('staff', 'staff-uuid')).toBe('Staff member · ID staff-uuid')
  })

  it('formats activity dates in Manila time and handles invalid timestamps', () => {
    expect(formatActivityDate('2026-12-03T00:00:00Z')).toContain('Dec 3, 2026')
    expect(formatActivityDate('not-a-date')).toBe('Date unavailable')
  })

  it('summarizes known detail fields without displaying raw JSON', () => {
    expect(summarizeActivityDetails({ enabled: true, department_id: 12, queue_number: 'LAB-004' }))
      .toBe('Check-in: Enabled · Department ID: 12 · Queue number: LAB-004')
    expect(summarizeActivityDetails({ private_unknown_blob: { value: 'x' } })).toBe('Additional recorded details are available.')
    expect(summarizeActivityDetails(null)).toBe('No additional details recorded.')
  })

  it('filters by action, Manila calendar date, and searchable recorded fields', () => {
    const rows = [
      { action: 'appointment_confirmed', actor_type: 'administrator', actor_id: 'a1', created_at: '2026-12-03T00:30:00Z', entity_type: 'appointment', entity_id: 7, details: { status: 'Confirmed' } },
      { action: 'schedule_published', actor_type: 'administrator', actor_id: 'a1', created_at: '2026-12-02T12:00:00Z', entity_type: 'schedule', entity_id: 8, details: { is_published: true } },
    ]
    expect(filterActivityRows(rows, { action: 'appointment_confirmed' })).toHaveLength(1)
    expect(filterActivityRows(rows, { date: '2026-12-03' })).toHaveLength(1)
    expect(filterActivityRows(rows, { search: 'schedule published' })).toHaveLength(1)
  })
})
