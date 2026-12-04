import { describe, expect, it } from 'vitest'
import { acquireActionLock, hasRequiredText, isValidPasswordConfirmation } from './adminFormValidation'

describe('admin form guards', () => {
  it('rejects missing and whitespace-only required text', () => {
    expect(hasRequiredText('Announcement title', 'Message')).toBe(true)
    expect(hasRequiredText('  ', 'Message')).toBe(false)
    expect(hasRequiredText('Title', '')).toBe(false)
  })

  it('requires a sufficiently long matching password confirmation', () => {
    expect(isValidPasswordConfirmation({ password: 'correct horse', confirm: 'correct horse' })).toBe(true)
    expect(isValidPasswordConfirmation({ password: 'short', confirm: 'short' })).toBe(false)
    expect(isValidPasswordConfirmation({ password: 'long enough', confirm: 'different' })).toBe(false)
  })

  it('blocks a second submission while the first action is in flight', () => {
    const lock = { current: false }
    const release = acquireActionLock(lock)
    expect(release).toBeTypeOf('function')
    expect(acquireActionLock(lock)).toBeNull()
    release()
    expect(lock.current).toBe(false)
    expect(acquireActionLock(lock)).toBeTypeOf('function')
  })
})
