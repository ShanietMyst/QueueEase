import { useCallback, useEffect, useRef, useState } from 'react'
import { FeedbackContext } from './FeedbackContext'
import { runConfirmedAction, userSafeMessage } from './feedbackMessages'

export function FeedbackProvider({ children }) {
  const [toasts, setToasts] = useState([])
  const [dialog, setDialog] = useState(null)
  const timers = useRef(new Map())
  const dialogLock = useRef({ current: false })
  const confirmationOpen = useRef(false)
  const dialogRef = useRef(null)
  const confirmButtonRef = useRef(null)
  const openerRef = useRef(null)

  const dismiss = useCallback((id) => {
    const timer = timers.current.get(id)
    if (timer) window.clearTimeout(timer)
    timers.current.delete(id)
    setToasts((items) => items.filter((item) => item.id !== id))
  }, [])

  const notify = useCallback((input) => {
    const value = typeof input === 'string' ? { message: input } : input || {}
    const id = `${Date.now()}-${Math.random()}`
    const type = ['success', 'error', 'warning', 'info'].includes(value.type) ? value.type : 'info'
    const item = { id, type, title: value.title || ({ success: 'Success', error: 'Unable to complete', warning: 'Please note', info: 'Information' }[type]), message: userSafeMessage(value.message || 'Done.'), duration: value.duration ?? 6000 }
    setToasts((items) => [...items.slice(-3), item])
    if (item.duration > 0) timers.current.set(id, window.setTimeout(() => dismiss(id), item.duration))
    return id
  }, [dismiss])

  const confirm = useCallback((options) => new Promise((resolve) => {
    if (confirmationOpen.current || !options?.action) { resolve(false); return }
    confirmationOpen.current = true
    openerRef.current = document.activeElement
    setDialog({
      title: options.title || 'Please confirm', message: options.message || 'Continue with this action?',
      confirmLabel: options.confirmLabel || 'Confirm', cancelLabel: options.cancelLabel || 'Cancel',
      tone: options.tone === 'warning' ? 'warning' : 'danger', successMessage: options.successMessage || '',
      action: options.action, resolve,
    })
  }), [])

  const closeDialog = useCallback((answer) => {
    if (dialogLock.current.current) return
    const active = dialog
    setDialog(null)
    confirmationOpen.current = false
    active?.resolve(answer)
    requestAnimationFrame(() => openerRef.current?.focus?.())
  }, [dialog])

  const accept = useCallback(() => {
    const active = dialog
    if (!active || dialogLock.current.current) return
    setDialog({ ...active, busy: true })
    requestAnimationFrame(() => dialogRef.current?.focus())
    void runConfirmedAction(true, dialogLock.current, async () => {
      try {
        const result = await active.action()
        if (result !== false && active.successMessage) notify({ type: 'success', title: 'Completed', message: active.successMessage })
        setDialog(null)
        confirmationOpen.current = false
        active.resolve(result !== false)
        requestAnimationFrame(() => openerRef.current?.focus?.())
      } catch (error) {
        notify({ type: 'error', title: 'Unable to complete', message: userSafeMessage(error) })
        setDialog(null)
        confirmationOpen.current = false
        active.resolve(false)
        requestAnimationFrame(() => openerRef.current?.focus?.())
      }
    })
  }, [dialog, notify])

  useEffect(() => {
    if (!dialog) return undefined
    confirmButtonRef.current?.focus()
    const onKeyDown = (event) => {
      if (event.key === 'Escape' && !dialogLock.current.current) { event.preventDefault(); closeDialog(false); return }
      if (event.key !== 'Tab') return
      const items = dialogRef.current?.querySelectorAll('button:not(:disabled)')
      if (!items?.length) { event.preventDefault(); dialogRef.current?.focus(); return }
      const first = items[0]
      const last = items[items.length - 1]
      if (event.shiftKey && document.activeElement === first) { event.preventDefault(); last.focus() }
      else if (!event.shiftKey && document.activeElement === last) { event.preventDefault(); first.focus() }
    }
    document.addEventListener('keydown', onKeyDown)
    return () => document.removeEventListener('keydown', onKeyDown)
  }, [dialog, closeDialog])

  useEffect(() => () => { for (const timer of timers.current.values()) window.clearTimeout(timer) }, [])

  const value = { notify, confirm }
  return <FeedbackContext.Provider value={value}>{children}
    <div className="qe-toast-stack" aria-label="Notifications">{toasts.map((item) => <section className={`qe-toast qe-toast-${item.type}`} key={item.id} role={item.type === 'error' ? 'alert' : 'status'}>
      <span className="qe-feedback-icon" aria-hidden="true"><FeedbackIcon type={item.type} /></span><div><strong>{item.title}</strong><p>{item.message}</p></div><button type="button" className="qe-toast-close" aria-label="Dismiss notification" onClick={() => dismiss(item.id)}>×</button>
    </section>)}</div>
    {dialog && <div className="qe-modal-backdrop" onMouseDown={(event) => { if (event.target === event.currentTarget) closeDialog(false) }}>
      <section className={`qe-confirm-modal qe-confirm-${dialog.tone}`} ref={dialogRef} tabIndex={-1} role="alertdialog" aria-modal="true" aria-labelledby="qe-confirm-title" aria-describedby="qe-confirm-message">
        <span className="qe-confirm-icon" aria-hidden="true"><FeedbackIcon type={dialog.tone === 'danger' ? 'warning' : 'info'} /></span>
        <h2 id="qe-confirm-title">{dialog.title}</h2><p id="qe-confirm-message">{dialog.message}</p>
        <div className="qe-confirm-actions"><button type="button" className="qe-confirm-cancel" disabled={dialog.busy} onClick={() => closeDialog(false)}>{dialog.busy ? 'Please wait…' : dialog.cancelLabel}</button><button type="button" ref={confirmButtonRef} className="qe-confirm-accept" disabled={dialog.busy} onClick={accept}>{dialog.busy ? 'Processing…' : dialog.confirmLabel}</button></div>
      </section>
    </div>}
  </FeedbackContext.Provider>
}

function FeedbackIcon({ type }) {
  const paths = {
    success: <><path d="m5 12 4 4L19 6" /></>,
    error: <><path d="M12 8v5" /><path d="M12 17h.01" /><path d="M10.3 3.9 2.8 17a2 2 0 0 0 1.8 3h14.8a2 2 0 0 0 1.8-3l-7.5-13.1a2 2 0 0 0-3.4 0Z" /></>,
    warning: <><path d="M12 8v5" /><path d="M12 17h.01" /><path d="M10.3 3.9 2.8 17a2 2 0 0 0 1.8 3h14.8a2 2 0 0 0 1.8-3l-7.5-13.1a2 2 0 0 0-3.4 0Z" /></>,
    info: <><circle cx="12" cy="12" r="9" /><path d="M12 11v5" /><path d="M12 8h.01" /></>,
  }
  return <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">{paths[type] || paths.info}</svg>
}
