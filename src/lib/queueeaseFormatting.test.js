import { describe, expect, it } from 'vitest'
import { csvCell, fromManilaTimestamp, toManilaTimestamp } from './queueeaseFormatting'

describe('QueueEase formatting helpers', () => {
  it('converts Manila local announcement time to and from an explicit +08 timestamp', () => {
    const timestamp = toManilaTimestamp('2026-04-05T09:30')
    expect(timestamp).toBe('2026-04-05T01:30:00.000Z')
    expect(fromManilaTimestamp(timestamp)).toBe('2026-04-05T09:30')
  })

  it('keeps null timestamps empty', () => {
    expect(toManilaTimestamp('')).toBeNull()
    expect(fromManilaTimestamp(null)).toBe('')
  })

  it('rejects invalid Manila calendar dates', () => {
    expect(() => toManilaTimestamp('2026-02-31T09:30')).toThrow('valid Manila date and time')
  })

  it.each(['=1+1', '+SUM(A1:A2)', '-1+2', '@SUM(A1:A2)', '  =2+2'])('neutralizes spreadsheet formula input %s', (value) => {
    expect(csvCell(value)).toBe(`"'${value}"`)
  })

  it('quotes and escapes ordinary CSV values without changing them', () => {
    expect(csvCell('Clinic, Main "A"')).toBe('"Clinic, Main ""A"""')
    expect(csvCell(14)).toBe('"14"')
  })
})
