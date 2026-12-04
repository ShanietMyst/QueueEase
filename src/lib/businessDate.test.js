import { describe, expect, it } from 'vitest'
import { appointmentCheckinDateStatus, manilaDateString } from './businessDate'

describe('Manila business date', () => {
  it('uses Asia/Manila when UTC is on the previous calendar day', () => {
    expect(manilaDateString(new Date('2026-06-01T16:30:00.000Z'))).toBe('2026-06-02')
  })

  it('keeps late Manila business time on its local date', () => {
    expect(manilaDateString(new Date('2026-06-01T15:59:00.000Z'))).toBe('2026-06-01')
  })

  it('compares date-only appointment values with the Manila business date', () => {
    const now = new Date('2026-12-04T16:30:00.000Z')
    const today = manilaDateString(now)
    expect(today).toBe('2026-12-05')
    expect(appointmentCheckinDateStatus('2026-12-04', today)).toBe('past')
    expect(appointmentCheckinDateStatus('2026-12-05', today)).toBe('today')
    expect(appointmentCheckinDateStatus('2026-12-06', today)).toBe('future')
  })

  it('rejects invalid date-only values without parsing them as local or UTC timestamps', () => {
    expect(appointmentCheckinDateStatus('2026-02-30', '2026-02-28')).toBe('invalid')
    expect(appointmentCheckinDateStatus('2026-12-04T00:00:00Z', '2026-12-04')).toBe('invalid')
  })
})
