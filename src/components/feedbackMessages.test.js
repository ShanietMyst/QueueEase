import { describe, expect, it, vi } from 'vitest'
import { executeOnce, runConfirmedAction, userSafeMessage } from './feedbackMessages'

describe('feedback message safety and action guard', () => {
  it('hides database internals and credentials from user-facing errors', () => {
    expect(userSafeMessage('SQLSTATE 42501: permission denied for function public.staff_call')).toBe('You do not have permission to perform this action.')
    expect(userSafeMessage('relation private_table does not exist')).not.toContain('private_table')
  })

  it('uses clear messages for session, network, and capacity failures', () => {
    expect(userSafeMessage('JWT token expired')).toMatch(/session has expired/i)
    expect(userSafeMessage('Failed to fetch')).toMatch(/connection problem/i)
    expect(userSafeMessage('booking capacity full')).toMatch(/no longer available/i)
  })

  it('explains known database check-in failures and retains their diagnostic codes', () => {
    for (const code of [
      'CHECKIN_DISABLED',
      'CHECKIN_DATE_MISMATCH',
      'CONFIRMED_APPOINTMENT_REQUIRED',
      'DEPARTMENT_SERVICE_NOT_CONFIGURED',
      'DEPARTMENT_CHECKIN_FORBIDDEN',
      'APPOINTMENT_ALREADY_CHECKED_IN',
    ]) {
      expect(userSafeMessage({ message: code })).toContain(code)
      expect(userSafeMessage({ message: code })).not.toMatch(/SQLSTATE|postgres/i)
    }
  })

  it('explains when a staff account is inactive or unavailable', () => {
    expect(userSafeMessage({ message: 'ACTIVE_STAFF_REQUIRED' })).toContain('active staff account')
  })

  it('runs a confirmation action once while the first request is pending', async () => {
    const lock = { current: false }
    let finish
    const operation = vi.fn(() => new Promise((resolve) => { finish = resolve }))
    const first = executeOnce(lock, operation)
    await expect(executeOnce(lock, operation)).resolves.toBe(false)
    expect(operation).toHaveBeenCalledTimes(1)
    finish(true)
    await expect(first).resolves.toBe(true)
    expect(lock.current).toBe(false)
  })

  it('does not execute the confirmed action when the user cancels', () => {
    const action = vi.fn()
    expect(runConfirmedAction(false, { current: false }, action)).toBe(false)
    expect(action).not.toHaveBeenCalled()
  })
})
