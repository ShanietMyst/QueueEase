import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { supabase, supabaseConfigured } from '../lib/supabase'
import { createSupabaseAdapters } from '../lib/integration/supabaseAdapters'
import { classifyAppointmentDate } from '../lib/appointmentAvailability'
import { appointmentCheckinDateStatus, manilaDateString } from '../lib/businessDate'
import { departmentColorKey } from '../lib/departmentColors'
import { AppointmentCalendar } from '../components/AppointmentCalendar'
import { FeedbackProvider } from '../components/FeedbackProvider'
import { useFeedback } from '../components/useFeedback'
import { userSafeMessage } from '../components/feedbackMessages'
import { acquireActionLock, hasRequiredText, isValidPasswordConfirmation } from './adminFormValidation'
import { requiresStaffInvitationPasswordSetup } from './invitationSetup'
import { prepareWalkinRegistrationRequest, retireWalkinRegistrationRequest, startNewWalkinRegistrationRequest } from './walkinRegistrationRequest'
import { summarizeAdminOperations } from './adminReports'
import { activityActionLabel, activityActorLabel, filterActivityRows, formatActivityDate, summarizeActivityDetails } from './activityPresentation'
import { Badge, Button, Empty, Field, Icon, Panel, PortalLayout, SectionHeading, Table } from './ui'
import './demo.css'

const adapters = supabase ? createSupabaseAdapters(supabase) : null

function errorText(error) {
  if (!error) return ''
  return userSafeMessage(error)
}

function normalizeCatalog(value) {
  const data = typeof value === 'string' ? JSON.parse(value) : value || {}
  return {
    departments: (data.departments || []).map((item) => ({ id: String(item.id), code: item.code, name: item.name, description: item.description || '' })),
    services: (data.services || []).map((item) => ({ id: String(item.id), departmentId: String(item.department_id), code: item.code, name: item.name, description: item.description || '' })),
  }
}

function toPortalActor(profile) {
  return { id: profile.id, role: profile.role === 'admin' ? 'admin' : profile.role === 'staff' ? 'staff' : 'patient', name: profile.full_name, email: profile.email, phone: profile.contact_number }
}

export default function LiveApp() {
  return <FeedbackProvider><LiveAppContent /></FeedbackProvider>
}

function LiveAppContent() {
  const { notify } = useFeedback()
  const [session, setSession] = useState(null)
  const [profile, setProfile] = useState(null)
  const [invitationSetup, setInvitationSetup] = useState(null)
  const [invitationSetupBusy, setInvitationSetupBusy] = useState(false)
  const [invitationSetupError, setInvitationSetupError] = useState('')
  const [page, setPage] = useState('login')
  const [displayMode, setDisplayMode] = useState(() => window.location.hash === '#/display')
  const [authLoading, setAuthLoading] = useState(Boolean(supabaseConfigured))
  const [authError, setAuthError] = useState('')

  const loadIdentity = useCallback(async (nextSession) => {
    setSession(nextSession)
    if (!nextSession?.user) { setProfile(null); setInvitationSetup(null); return false }
    const nextProfile = await adapters.auth.profile(nextSession.user.id)
    if (requiresStaffInvitationPasswordSetup(nextSession.user, nextProfile)) {
      setProfile(null)
      setInvitationSetup({ email: nextSession.user.email || '' })
      setInvitationSetupError('')
      return false
    }
    if (!nextProfile || !nextProfile.is_active) throw new Error('This QueueEase account is inactive or has no verified profile.')
    setProfile(nextProfile)
    setInvitationSetup(null)
    setInvitationSetupError('')
    setPage('dashboard')
    return true
  }, [])

  async function completeInvitationPasswordSetup(password, confirmation) {
    setInvitationSetupBusy(true)
    setInvitationSetupError('')
    try {
      if (password.length < 8 || password.length > 72) throw new Error('Choose a password between 8 and 72 characters.')
      if (password !== confirmation) throw new Error('The passwords do not match.')
      const { error } = await supabase.auth.updateUser({ password })
      if (error) throw error
      const { data, error: sessionError } = await supabase.auth.getSession()
      if (sessionError) throw sessionError
      if (!data.session || !await loadIdentity(data.session)) {
        throw new Error('Your invitation is not active yet. Confirm the invitation email, then submit your password again.')
      }
    } catch (error) {
      setInvitationSetupError(errorText(error))
    } finally {
      setInvitationSetupBusy(false)
    }
  }

  useEffect(() => {
    const syncDisplay = () => setDisplayMode(window.location.hash === '#/display')
    window.addEventListener('hashchange', syncDisplay)
    return () => window.removeEventListener('hashchange', syncDisplay)
  }, [])

  useEffect(() => {
    if (!adapters) return undefined
    let alive = true
    adapters.auth.session().then(async ({ data, error }) => {
      if (error) throw error
      if (alive) await loadIdentity(data.session)
    }).catch((error) => { if (alive) { setAuthError(errorText(error)); notify({ type: 'error', title: 'Sign-in could not be restored', message: errorText(error) }) } }).finally(() => { if (alive) setAuthLoading(false) })
    const { data: listener } = supabase.auth.onAuthStateChange((_event, nextSession) => {
      if (!nextSession) { setSession(null); setProfile(null); setPage('login'); return }
      queueMicrotask(() => loadIdentity(nextSession).catch((error) => { setAuthError(errorText(error)); notify({ type: 'error', title: 'Account could not be loaded', message: errorText(error) }) }))
    })
    return () => { alive = false; listener.subscription.unsubscribe() }
  }, [loadIdentity, notify])

  async function signOut() {
    setAuthError('')
    try { const { error } = await adapters.auth.signOut(); if (error) throw error }
    catch (error) { setAuthError(errorText(error)); notify({ type: 'error', title: 'Sign out failed', message: errorText(error) }) }
  }

  if (displayMode) return supabaseConfigured ? <PublicLiveDisplay /> : <ConnectionRequired />
  if (!supabaseConfigured) return <ConnectionRequired />
  if (authLoading) return <StatusPage title="Connecting securely" message="Restoring the authenticated QueueEase session..." />
  if (session && invitationSetup) return <InvitationPasswordSetup email={invitationSetup.email} busy={invitationSetupBusy} error={invitationSetupError} onSubmit={completeInvitationPasswordSetup} />
  if (!session || !profile) return <AuthPage error={authError} setError={setAuthError} onAuthenticated={loadIdentity} notify={notify} />
  const actor = toPortalActor(profile)
  if (actor.role === 'patient') return <PatientLivePortal actor={actor} page={page} setPage={setPage} onLogout={signOut} />
  if (actor.role === 'admin') return <AdminLivePortal actor={actor} page={page} setPage={setPage} onLogout={signOut} />
  return <StaffLivePortal actor={actor} page={page} setPage={setPage} onLogout={signOut} />
}

function ConnectionRequired() {
  return <main className="login-page"><section className="login-card connection-card"><span className="mini-label">QUEUEEASE</span><h1>Live connection is not configured</h1><p>Sign-in and hospital workflows are disabled because this build has no Supabase project configuration. No browser sample data is loaded.</p><Badge tone="orange">LIVE BACKEND REQUIRED</Badge></section></main>
}

function StatusPage({ title, message }) { return <main className="login-page"><section className="login-card"><h1>{title}</h1><p role="status">{message}</p></section></main> }

function InvitationPasswordSetup({ email, busy, error, onSubmit }) {
  const [password, setPassword] = useState('')
  const [confirmation, setConfirmation] = useState('')
  return <main className="login-page"><section className="login-card">
    <span className="mini-label">STAFF INVITATION</span>
    <h1>Set your staff password</h1>
    <p>{email ? `Invitation for ${email} confirmed.` : 'Your invitation email is confirmed.'} Choose a password to activate your QueueEase staff account.</p>
    <form className="register-form" onSubmit={(event) => { event.preventDefault(); onSubmit(password, confirmation) }}>
      <Field label="New password"><input required type="password" minLength="8" maxLength="72" autoComplete="new-password" value={password} onChange={(event) => setPassword(event.target.value)} /></Field>
      <Field label="Confirm new password"><input required type="password" minLength="8" maxLength="72" autoComplete="new-password" value={confirmation} onChange={(event) => setConfirmation(event.target.value)} /></Field>
      {error && <p role="alert" className="form-error">{error}</p>}
      <Button full disabled={busy || password !== confirmation}>{busy ? 'Activating account...' : 'Set password and activate account'}</Button>
    </form>
  </section></main>
}

function AuthPage({ error, setError, onAuthenticated, notify }) {
  const [registering, setRegistering] = useState(false)
  const [loading, setLoading] = useState(false)
  const [form, setForm] = useState({ fullName: '', contactNumber: '', email: '', password: '' })
  async function submit(event) {
    event.preventDefault(); setError(''); setLoading(true)
    try {
      const response = registering
        ? await adapters.auth.register(form)
        : await adapters.auth.signIn({ email: form.email, password: form.password })
      if (response.error) throw response.error
      if (response.data.session) await onAuthenticated(response.data.session)
      else if (registering) setError('Account request received. Complete the email verification step before signing in.')
    } catch (submitError) { setError(errorText(submitError)); notify({ type: 'error', title: registering ? 'Registration failed' : 'Sign-in failed', message: errorText(submitError) }) }
    finally { setLoading(false) }
  }
  return <main className="login-page"><div className="login-top"><a className="brand" href="#"><span className="brand-mark"><Icon name="ticket" /></span><span>queue<span className="brand-accent">ease</span></span></a><Badge tone="green">SUPABASE AUTH</Badge></div><div className="login-layout"><section className="login-intro"><div className="eyebrow"><span className="eyebrow-dot" /> Hospital outpatient services</div><h1>Appointments and queues,<br /><span>all in one place.</span></h1><p>Sign in to your QueueEase account. Access is determined by your authenticated database role.</p><div className="login-assurance"><span><Icon name="shield" /></span><div><strong>Secure account access</strong><small>Patient, staff, and administrator permissions come from the backend profile.</small></div></div></section><section className="login-card"><span className="mini-label">{registering ? 'PATIENT REGISTRATION' : 'QUEUEEASE ACCOUNT'}</span><h2>{registering ? 'Create your patient account' : 'Sign in'}</h2><p>{registering ? 'Use your existing identity details. The database assigns the account role.' : 'Use the email and password for your QueueEase account.'}</p><form className="register-form" onSubmit={submit}>{registering && <><Field label="Full name"><input required minLength="2" value={form.fullName} onChange={(event) => setForm({ ...form, fullName: event.target.value })} /></Field><Field label="Mobile number"><input required value={form.contactNumber} onChange={(event) => setForm({ ...form, contactNumber: event.target.value })} /></Field></>}<Field label="Email address"><input required type="email" autoComplete="email" value={form.email} onChange={(event) => setForm({ ...form, email: event.target.value })} /></Field><Field label="Password"><input required type="password" autoComplete={registering ? 'new-password' : 'current-password'} minLength={registering ? 8 : undefined} value={form.password} onChange={(event) => setForm({ ...form, password: event.target.value })} /></Field>{error && <p role="alert" className="form-error">{error}</p>}<Button full disabled={loading}>{loading ? 'Please wait...' : registering ? 'Create patient account' : 'Sign in'} <Icon name="arrow" /></Button></form><button className="display-link" onClick={() => { setError(''); setRegistering(!registering) }}>{registering ? 'Back to sign in' : 'Register as a patient'}</button><a className="display-link" href="#/display">Open public queue display</a></section></div></main>
}

function useLiveData(loader, key = '') {
  const [data, setData] = useState(null)
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState('')
  const loaderRef = useRef(loader)
  useEffect(() => { loaderRef.current = loader }, [loader])
  const reload = useCallback(async () => {
    setLoading(true); setError('')
    try { setData(await loaderRef.current()); return true }
    catch (failure) { setError(errorText(failure)); setData(null); return false }
    finally { setLoading(false) }
  }, [])
  useEffect(() => {
    let current = true
    Promise.resolve().then(() => {
      if (current) { setLoading(true); setError('') }
      return loaderRef.current()
    }).then((value) => {
      if (current) { setData(value); setError('') }
    }).catch((failure) => {
      if (current) { setData(null); setError(errorText(failure)) }
    }).finally(() => { if (current) setLoading(false) })
    return () => { current = false }
  }, [key])
  return { data, loading, error, reload }
}

function PatientLivePortal({ actor, page, setPage, onLogout }) {
  const { notify, confirm } = useFeedback()
  const [month, setMonth] = useState(() => { const now = new Date(); return new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), 1)) })
  const monthKey = `${month.getUTCFullYear()}-${String(month.getUTCMonth() + 1).padStart(2, '0')}`
  const [catalog, setCatalog] = useState({ departments: [], services: [] })
  const [catalogLoading, setCatalogLoading] = useState(true)
  const [departmentId, setDepartmentId] = useState('')
  const [serviceId, setServiceId] = useState('')
  const [date, setDate] = useState('')
  const [scheduleId, setScheduleId] = useState('')
  const [purpose, setPurpose] = useState('')
  const [notes, setNotes] = useState('')
  const [busy, setBusy] = useState(false)
  const actionLock = useRef(false)
  const [queueOnline, setQueueOnline] = useState(() => navigator.onLine !== false)
  const [profileForm, setProfileForm] = useState({ fullName: actor.name, contactNumber: actor.phone })
  const [profile, setProfile] = useState(actor)
  const pageData = useLiveData(async () => {
    const [appointments, queues, notifications] = await Promise.all([adapters.patient.appointments(), adapters.patient.queues(), adapters.patient.notifications()])
    return { appointments, queues, notifications }
  }, actor.id)
  const reloadPageData = pageData.reload
  useEffect(() => {
    const refresh = () => { if (document.visibilityState === 'visible' && navigator.onLine !== false) reloadPageData() }
    const timer = window.setInterval(refresh, 15000)
    window.addEventListener('online', refresh)
    document.addEventListener('visibilitychange', refresh)
    return () => { window.clearInterval(timer); window.removeEventListener('online', refresh); document.removeEventListener('visibilitychange', refresh) }
  }, [reloadPageData])
  const liveQueueData = useLiveData(() => adapters.patient.liveQueues(), actor.id)
  const reloadLiveQueues = liveQueueData.reload
  useEffect(() => {
    const refresh = () => { if (document.visibilityState === 'visible' && navigator.onLine !== false) reloadLiveQueues() }
    const markOnline = () => { setQueueOnline(true); refresh() }
    const markOffline = () => setQueueOnline(false)
    const timer = window.setInterval(refresh, 5000)
    window.addEventListener('online', markOnline)
    window.addEventListener('offline', markOffline)
    document.addEventListener('visibilitychange', refresh)
    return () => { window.clearInterval(timer); window.removeEventListener('online', markOnline); window.removeEventListener('offline', markOffline); document.removeEventListener('visibilitychange', refresh) }
  }, [reloadLiveQueues])
  const availability = useLiveData(async () => {
    if (!departmentId || !serviceId) return []
    return adapters.availability.loadAvailability({ departmentId, serviceId, month: monthKey })
  }, `${departmentId}|${serviceId}|${monthKey}`)
  useEffect(() => {
    adapters.catalog.loadBookingCatalog().then((result) => {
      const value = normalizeCatalog(result); setCatalog(value)
      setDepartmentId((current) => current || value.departments[0]?.id || '')
      setServiceId((current) => current || value.services.find((service) => service.departmentId === value.departments[0]?.id)?.id || '')
    }).catch((failure) => notify({ type: 'error', title: 'Booking catalog unavailable', message: errorText(failure) })).finally(() => setCatalogLoading(false))
  }, [notify])
  const services = useMemo(() => catalog.services.filter((service) => service.departmentId === departmentId), [catalog, departmentId])
  const schedules = useMemo(() => (availability.data || []).map((row) => ({ ...row, date: row.date || row.serviceDate, startTime: row.timeSlot })), [availability.data])
  const selectedDay = classifyAppointmentDate({ date, schedules, today: manilaDateString() })
  const selectedSlots = selectedDay.slots || []
  async function action(request, successMessage, reload = pageData.reload) {
    const release = acquireActionLock(actionLock)
    if (!release) return false
    setBusy(true)
    try {
      await request()
      const refreshed = await reload()
      if (refreshed) notify({ type: 'success', title: 'Completed', message: successMessage })
      else notify({ type: 'warning', title: 'Saved, refresh needed', message: `${successMessage} Your updated data could not be loaded; refresh to retry.` })
      return true
    } catch (failure) { notify({ type: 'error', title: 'Unable to complete', message: errorText(failure) }); return false }
    finally { release(); setBusy(false) }
  }
  async function book(event) {
    event.preventDefault()
    const slot = selectedSlots.find((item) => String(item.scheduleId) === String(scheduleId))
    if (!slot) { notify({ type: 'info', title: 'Choose an available time', message: 'Choose a date and time with published remaining capacity.' }); return }
    const departmentName = catalog.departments.find((item) => item.id === departmentId)?.name || 'selected department'
    const serviceName = catalog.services.find((item) => item.id === serviceId)?.name || 'selected service'
    if (await confirm({
      title: 'Submit appointment request?',
      message: `Request ${serviceName} in ${departmentName} for ${date} at ${slot.timeSlot}? The request will be pending administrator review.`,
      confirmLabel: 'Submit request', tone: 'warning',
      action: () => action(() => adapters.availability.bookAppointment({ departmentId, serviceId, scheduleId: slot.scheduleId, date, timeSlot: slot.timeSlot, purpose, notes }), 'Appointment request submitted. It is pending administrator review.'),
    })) {
      setPurpose(''); setNotes(''); setDate(''); setScheduleId('')
    }
  }
  async function saveProfile(event) {
    event.preventDefault()
    await action(async () => {
      const { data, error } = await supabase.from('users').update({ full_name: profileForm.fullName, contact_number: profileForm.contactNumber }).eq('id', actor.id).select('id,full_name,email,contact_number,role,is_active').single()
      if (error) throw error
      setProfile({ ...actor, name: data.full_name, phone: data.contact_number })
    }, 'Profile updated.', async () => {})
  }
  const title = { dashboard: 'Your care, made easier', book: 'Book an appointment', appointments: 'My appointments', queue: 'My queue', notifications: 'Notifications', profile: 'My profile' }[page] || 'Your care, made easier'
  const appts = pageData.data?.appointments || []
  const notesList = pageData.data?.notifications || []
  const myQueues = pageData.data?.queues || []
  const status = (item) => item.status

  return <PortalLayout role="patient" actor={{ ...actor, name: profile.name }} page={page} setPage={setPage} title={title} subtitle="Your outpatient visits and queue updates in one place." mode="live" onLogout={onLogout}>
    {pageData.loading && <p className="live-status" role="status">Loading your account data...</p>}{pageData.error && <ErrorPanel error={pageData.error} retry={pageData.reload} />}
    {page === 'dashboard' && <div className="page-stack"><SectionHeading eyebrow="PATIENT PORTAL" title={`Good day, ${profile.name.split(' ')[0]}.`} text="Your appointments and notifications are loaded from your authenticated QueueEase account." action={<Button onClick={() => setPage('book')}>Book an appointment</Button>} /><div className="stat-grid"><LiveStat label="Appointments" value={appts.length} /><LiveStat label="Queue records" value={myQueues.length} /><LiveStat label="Unread notifications" value={notesList.filter((item) => !item.is_read).length} /></div><PatientLiveQueueTracker data={liveQueueData.data} loading={liveQueueData.loading} error={liveQueueData.error} offline={!queueOnline} onRefresh={liveQueueData.reload} onBook={() => setPage('book')} appointments={appts} queueRecords={myQueues} departments={catalog.departments} /><Panel title="Upcoming and recent appointments">{appts.length ? <Table headers={['Visit', 'Date', 'Time', 'Status']} rows={appts.slice(0, 5).map((item) => [item.purpose, item.appointment_date || 'Date not available', item.time_slot || 'Time not available', <Badge status={status(item)} />])} /> : !pageData.loading && <Empty title="No appointments" text="Published bookable services will appear on the appointment page." />}</Panel></div>}
    {page === 'book' && <div className="page-stack"><SectionHeading eyebrow="PLAN YOUR VISIT" title="Book an appointment" text="Availability is loaded from published schedules. Only dates with remaining capacity can be selected." /><form className="booking-form-demo" onSubmit={book}><Panel title="Patient information" subtitle="Details from your authenticated patient profile."><div className="booking-fields-demo"><Field label="Full name"><input readOnly value={profile.name} /></Field><Field label="Mobile number"><input readOnly value={profile.phone || ''} /></Field><Field label="Email address"><input readOnly value={profile.email} /></Field></div></Panel><Panel title="Department and service"><div className="booking-fields-demo"><Field label="Department"><select value={departmentId} onChange={(event) => { setDepartmentId(event.target.value); const first = catalog.services.find((service) => service.departmentId === event.target.value); setServiceId(first?.id || ''); setDate(''); setScheduleId('') }}><option value="">Select department</option>{catalog.departments.map((item) => <option key={item.id} value={item.id}>{item.name}</option>)}</select></Field><Field label="Service"><select value={serviceId} onChange={(event) => { setServiceId(event.target.value); setDate(''); setScheduleId('') }}><option value="">Select service</option>{services.map((item) => <option key={item.id} value={item.id}>{item.name}</option>)}</select></Field></div>{!catalog.departments.length && catalogLoading && <p role="status">Loading the hospital's active bookable catalog...</p>}</Panel><Panel title="Choose a date and time" subtitle="Green dates have remaining capacity; red dates are published but full or disabled; gray dates are unavailable."><AppointmentCalendar month={month} setMonth={(update) => { setMonth(update); setDate(''); setScheduleId('') }} schedules={schedules} loading={availability.loading || !departmentId || !serviceId} selectedDate={date} onSelectDate={(value) => { setDate(value); setScheduleId('') }} />{availability.error && <ErrorPanel error={availability.error} retry={availability.reload} />}{date && <Field label="Available time"><select value={scheduleId} onChange={(event) => setScheduleId(event.target.value)}><option value="">Choose a time</option>{selectedSlots.map((slot) => <option key={slot.scheduleId} value={slot.scheduleId}>{slot.timeSlot} ({slot.remainingCapacity} remaining)</option>)}</select></Field>}</Panel><Panel title="Visit details"><div className="booking-fields-demo"><Field label="Purpose of visit"><input required value={purpose} onChange={(event) => setPurpose(event.target.value)} /></Field><Field label="Additional notes"><textarea rows="3" value={notes} onChange={(event) => setNotes(event.target.value)} /></Field></div><Button disabled={busy || availability.loading || !scheduleId || !purpose.trim()}>{busy ? 'Submitting...' : 'Request appointment'}</Button></Panel></form></div>}
    {page === 'appointments' && <div className="page-stack"><SectionHeading eyebrow="VISIT HISTORY" title="My appointments" text="Your appointment status and department/service details come from your authenticated account history." />{appts.length ? <Panel><Table headers={['Department','Service','Purpose','Date','Time','Status','Queue','Action']} rows={appts.map((item) => [item.department_name || 'Historical / unassigned', item.service_name || 'Unavailable', item.purpose, item.appointment_date || '-', item.time_slot || '-', <Badge status={status(item)} />, item.queue_number ? `${item.queue_number} - ${item.queue_status}` : '-', ['Pending', 'Confirmed'].includes(item.status) && !item.queue_number ? <button className="text-link danger-link" disabled={busy} onClick={() => confirm({ title: 'Cancel appointment?', message: 'Are you sure you want to cancel this appointment? If the hospital has already started processing it, cancellation may not be possible.', cancelLabel: 'Keep appointment', confirmLabel: 'Yes, cancel appointment', action: () => action(() => adapters.patient.cancelAppointment(item.id), 'Appointment cancelled.') })}>Cancel</button> : '-'])} /></Panel> : !pageData.loading && !pageData.error && <Empty title="No appointments" text="Appointments you book will appear here." />}</div>}
    {page === 'queue' && <div className="page-stack"><SectionHeading eyebrow="MY LIVE QUEUE" title="Track my queue" text="Your queue cards only include check-ins connected to your authenticated appointments. No wait-time estimate is shown." /><PatientLiveQueueTracker data={liveQueueData.data} loading={liveQueueData.loading} error={liveQueueData.error} offline={!queueOnline} onRefresh={liveQueueData.reload} onBook={() => setPage('book')} appointments={appts} queueRecords={myQueues} departments={catalog.departments} /></div>}
    {page === 'notifications' && <div className="page-stack"><SectionHeading eyebrow="UPDATES" title="Notifications" text="Notifications available to your account." />{notesList.length ? <Panel><Table headers={['Update', 'Message', 'Received', '']} rows={notesList.map((item) => [item.title, item.message, new Date(item.created_at).toLocaleString(), item.is_read ? 'Read' : <button className="text-link" disabled={busy} onClick={() => action(() => adapters.patient.markNotificationRead(item.id), 'Notification marked read.')}>Mark read</button>])} /></Panel> : !pageData.loading && <Empty title="No notifications" text="Account notifications will appear here." />}</div>}
    {page === 'profile' && <div className="page-stack"><SectionHeading eyebrow="ACCOUNT" title="My profile" text="Update the profile fields authorized for your account." /><Panel title="Personal information"><form className="profile-form" onSubmit={saveProfile}><Field label="Full name"><input required value={profileForm.fullName} onChange={(event) => setProfileForm({ ...profileForm, fullName: event.target.value })} /></Field><Field label="Email"><input readOnly value={profile.email} /></Field><Field label="Mobile number"><input required value={profileForm.contactNumber} onChange={(event) => setProfileForm({ ...profileForm, contactNumber: event.target.value })} /></Field><Button disabled={busy}>Save profile</Button></form></Panel></div>}
  </PortalLayout>
}

function PatientLiveQueueTracker({ data, loading, error, offline, onRefresh, onBook, appointments = [], queueRecords = [], departments = [] }) {
  const queues = Array.isArray(data) ? data : []
  const appointmentById = new Map(appointments.map((appointment) => [String(appointment.id), appointment]))
  const recordById = new Map(queueRecords.map((record) => [String(record.id), record]))
  return <Panel title="My Live Queue" subtitle="Only appointments checked in to your account are shown. Queue position uses verified priority and FIFO order; no wait-time estimate is used." action={<Button variant="outline" size="small" onClick={onRefresh} disabled={loading || offline}>Refresh</Button>}>
    {offline && <p className="form-error" role="alert">You are offline. Queue status is hidden until the connection returns and a fresh response loads.</p>}
    {error && <p className="form-error" role="alert">Queue update failed: {error} Queue status is hidden until a fresh response is available.</p>}
    {loading && <p className="live-status" role="status">{queues.length ? 'Refreshing queue status...' : 'Loading your queue status...'}</p>}
    {!loading && !error && !queues.length && <div className="patient-queue-empty"><Empty icon="ticket" title="No checked-in queues" text="When staff checks in one of your confirmed appointments, its department queue will appear here." /><Button variant="outline" onClick={onBook}>View appointments and booking</Button></div>}
    {!!queues.length && !error && !offline && <div className="patient-live-queue-list">{queues.map((queue) => {
      const status = queue.status
      const ahead = Number(queue.people_ahead || 0)
      const label = status === 'Serving' ? 'Now Serving' : status === 'Waiting' && ahead <= 2 ? 'Almost Your Turn' : status
      const activeStage = status === 'Serving' ? 2 : ahead <= 2 ? 1 : 0
      const tone = status === 'Serving' ? 'teal' : status === 'Completed' ? 'green' : status === 'Skipped' || status === 'No-show' ? 'orange' : status === 'Cancelled' ? 'neutral' : 'blue'
      const record = recordById.get(String(queue.queue_id))
      const appointment = record && appointmentById.get(String(record.appointment_id))
      const department = departments.find((item) => item.name === queue.department_name)
      const checkedIn = record?.checked_in_at ? new Date(record.checked_in_at) : null
      const checkInLabel = checkedIn && !Number.isNaN(checkedIn.getTime()) ? checkedIn.toLocaleString('en-PH', { timeZone: 'Asia/Manila', dateStyle: 'medium', timeStyle: 'short' }) : 'Check-in time not provided'
      return <article className={`patient-live-queue-card dept-color-${departmentColorKey(department?.id ?? `historical:${queue.department_name}`)}`} key={queue.queue_id}>
        <div className="patient-live-queue-heading"><div><span className="mini-label">YOUR QUEUE NUMBER</span><strong className="patient-live-queue-number">{queue.queue_number}</strong></div><Badge tone={tone}>{label}</Badge></div>
        <div className="patient-live-queue-meta"><span><small>DEPARTMENT</small><strong>{queue.department_name}</strong></span><span><small>SERVICE</small><strong>{queue.service_name}</strong></span></div>
        <div className="patient-live-queue-progress"><div><small>NOW SERVING</small><strong>{queue.currently_serving || 'No number being served'}</strong></div><div><small>PEOPLE AHEAD</small><strong>{status === 'Waiting' ? ahead : '—'}</strong></div></div>
        {['Waiting', 'Serving'].includes(status) && <ol className="patient-queue-stage" aria-label="Queue progress">{['Waiting', 'Almost your turn', 'Serving'].map((stage, index) => <li key={stage} className={index <= activeStage ? 'stage-reached' : ''} aria-current={index === activeStage ? 'step' : undefined}>{stage}</li>)}</ol>}
        {status === 'Waiting' && ahead <= 2 && <p className="queue-almost-alert" role="status">Almost your turn: {ahead === 0 ? 'you are next.' : `${ahead} ${ahead === 1 ? 'person' : 'people'} ahead.`}</p>}
        <div className="patient-queue-details"><span><small>CHECKED IN</small><strong>{checkInLabel}</strong></span>{appointment && <span><small>APPOINTMENT</small><strong>{appointment.appointment_date || 'Date unavailable'} · {appointment.time_slot || 'Time unavailable'}</strong></span>}</div>
        <footer><span className="queue-live-indicator"><i /> {offline ? 'Offline' : error ? 'Connection unavailable' : loading ? 'Updating' : 'Live · refreshes every 5 seconds'}</span><span>Queue updated {queue.updated_at ? new Date(queue.updated_at).toLocaleTimeString('en-PH', { timeZone: 'Asia/Manila', hour:'2-digit', minute:'2-digit', second:'2-digit' }) : 'time unavailable'}</span></footer>
      </article>
    })}</div>}
  </Panel>
}
function AdminLivePortal({ actor, page, setPage, onLogout }) {
  const { notify, confirm } = useFeedback()
  const portalData = useLiveData(() => adapters.administrator.portalSnapshot(), actor.id)
  const hospitalQueueData = useLiveData(
    () => page === 'queue' ? adapters.administrator.hospitalQueueSnapshot() : Promise.resolve(null),
    `${actor.id}:${page === 'queue' ? 'queue' : 'idle'}`,
  )
  const appointmentData = useLiveData(() => adapters.administrator.appointments(), actor.id)
  const settingsData = useLiveData(() => adapters.administrator.settings(), actor.id)
  const activityData = useLiveData(() => adapters.administrator.activityLogs(), actor.id)
  const reloadHospitalQueue = hospitalQueueData.reload
  const [busy, setBusy] = useState(false)
  const actionLock = useRef(false)
  const [accountName, setAccountName] = useState(actor.name)
  const [profileForm, setProfileForm] = useState({ fullName: actor.name, contactNumber: actor.phone || '' })
  const [passwordForm, setPasswordForm] = useState({ password: '', confirm: '' })
  const [announcement, setAnnouncement] = useState({ title: '', message: '' })
  const [activitySearch, setActivitySearch] = useState('')
  const [activityAction, setActivityAction] = useState('all')
  const [activityDate, setActivityDate] = useState('')
  const [activityPage, setActivityPage] = useState(0)

  useEffect(() => {
    if (page !== 'queue') return undefined
    const refresh = () => { if (document.visibilityState === 'visible' && navigator.onLine !== false) reloadHospitalQueue() }
    const timer = window.setInterval(refresh, 10000)
    window.addEventListener('online', refresh)
    document.addEventListener('visibilitychange', refresh)
    return () => { window.clearInterval(timer); window.removeEventListener('online', refresh); document.removeEventListener('visibilitychange', refresh) }
  }, [page, reloadHospitalQueue])

  async function runAction(action, success, reload = portalData.reload) {
    const release = acquireActionLock(actionLock)
    if (!release) return false
    setBusy(true)
    try {
      const result = await action()
      const refreshed = await reload()
      const refreshFailed = refreshed === false || (Array.isArray(refreshed) && refreshed.some((result) => result === false))
      if (result?.invited && result?.activated === false) {
        notify({ type: 'warning', title: 'Invitation sent; setup pending', message: result.error || 'Retry activation from Staff Management. The staff member cannot use department operations until setup completes.' })
        return true
      }
      if (result?.status === 'sending') {
        notify({ type: 'warning', title: 'Invitation is being processed', message: result.error || 'Another send attempt holds the invitation briefly. Refresh Staff Management and retry if it remains pending.' })
        return true
      }
      if (result?.status === 'activated' || result?.activated === true) {
        const message = refreshFailed
          ? 'The staff account is active. Refresh Staff Management to confirm the current inventory.'
          : 'The staff member accepted the invitation and the account is active.'
        notify({ type: refreshFailed ? 'warning' : 'success', title: refreshFailed ? 'Activated, refresh needed' : 'Staff account active', message })
        return true
      }
      notify({ type: refreshFailed ? 'warning' : 'success', title: refreshFailed ? 'Saved, refresh needed' : 'Completed', message: refreshFailed ? `${success} The updated data could not be loaded; refresh to retry.` : success })
      return true
    } catch (failure) {
      notify({ type: 'error', title: 'Unable to complete', message: errorText(failure) })
      return false
    } finally {
      release()
      setBusy(false)
    }
  }

  async function setCheckin(enabled) {
    if (!enabled) {
      await confirm({ title: 'Disable staff check-in?', message: 'Staff will not be able to check in appointments or create new queue entries until check-in is enabled again.', confirmLabel: 'Disable check-in', action: () => runAction(() => adapters.administrator.setCheckinEnabled(false), 'Staff check-in disabled.', settingsData.reload) })
      return
    }
    await runAction(() => adapters.administrator.setCheckinEnabled(enabled), `Staff check-in ${enabled ? 'enabled' : 'disabled'}.`, settingsData.reload)
  }

  const portal = portalData.data || {}
  const appointments = portal.appointments ?? appointmentData.data ?? []
  const queues = portal.queues || []
  const hospitalQueues = hospitalQueueData.data?.queues || []
  const today = manilaDateString()
  const actorForLayout = { ...actor, name: accountName }
  const title = ({ appointments: 'Appointment management', queue: 'Hospital-wide queue monitor', reports: 'Operational reports', announcements: 'Announcements', activity: 'Activity history', settings: 'Settings & account' })[page] || 'Administrator operations'
  const operationalReport = summarizeAdminOperations(portal.appointments || appointments, queues)
  const activityRows = useMemo(() => filterActivityRows(activityData.data || [], {
    search: activitySearch, action: activityAction, date: activityDate,
  }), [activityData.data, activitySearch, activityAction, activityDate])
  const activityPageSize = 20
  const activityPageCount = Math.ceil(activityRows.length / activityPageSize)
  const visibleActivityRows = activityRows.slice(activityPage * activityPageSize, (activityPage + 1) * activityPageSize)
  const activityActions = useMemo(() => [...new Set((activityData.data || []).map((item) => item.action).filter(Boolean))].sort(), [activityData.data])

  return <PortalLayout role="admin" actor={actorForLayout} page={page} setPage={setPage} title={title} subtitle="Hospital-wide operations" mode="live" onLogout={onLogout}>
    {page === 'dashboard' && <div className="page-stack">
      <SectionHeading eyebrow="HOSPITAL OPERATIONS" title="Administrator overview" text="Today’s appointment and department queue activity." action={<Button variant="outline" onClick={() => { portalData.reload(); appointmentData.reload() }}>Refresh</Button>} />
      {(portalData.error || appointmentData.error) && <ErrorPanel error={portalData.error || appointmentData.error} retry={() => { portalData.reload(); appointmentData.reload() }} />}
      {(portalData.loading || appointmentData.loading) && <p role="status">Loading hospital overview...</p>}
      <div className="stat-grid"><LiveStat label="Appointments today" value={appointments.filter((item) => item.appointment_date === today).length} /><LiveStat label="Pending review" value={appointments.filter((item) => item.status === 'Pending').length} /><LiveStat label="Patients waiting" value={queues.reduce((total, item) => total + (item.waiting || []).length, 0)} /><LiveStat label="Departments serving" value={queues.filter((item) => item.currently_serving).length} /></div>
      <Panel title="Department queues" action={<Button size="small" variant="outline" onClick={() => setPage('queue')}>Open queue monitor</Button>}>
        {queues.length ? <Table headers={['Department','Now serving','Waiting']} rows={queues.map((item) => [item.department_name, item.currently_serving || 'No number', item.waiting?.join(', ') || 'None'])} /> : !portalData.loading && <Empty title="No active departments" text="There are no active department queues to show." />}
      </Panel>
      <Panel title="Pending appointment requests" action={<Button size="small" variant="outline" onClick={() => setPage('appointments')}>Review appointments</Button>}>
        {appointments.filter((item) => item.status === 'Pending').length ? <Table headers={['Patient','Purpose','Date','Department','Status']} rows={appointments.filter((item) => item.status === 'Pending').slice(0,5).map((item) => [item.full_name,item.purpose,item.appointment_date || '...',item.department_name || '...',<Badge status={item.status}/>])} /> : <Empty title="No pending requests" text="New appointment requests will appear here." />}
      </Panel>
    </div>}
    {page === 'appointments' && <div className="page-stack">
      <SectionHeading eyebrow="APPOINTMENT REVIEW" title="Appointment management" text="Confirming or rejecting a request does not create a queue record." />
      {appointmentData.error && <ErrorPanel error={appointmentData.error} retry={appointmentData.reload} />}
      {appointmentData.loading && <p role="status">Loading appointments...</p>}
      {appointments.length > 0 && !appointmentData.error && <Panel><Table headers={['Patient', 'Department', 'Service', 'Purpose', 'Date', 'Time', 'Status', 'Review']} rows={appointments.map((item) => [
        <><strong>{item.full_name}</strong><small>{item.email}</small></>, item.department_name || 'Historical / unassigned', item.service_name || '—', item.purpose,
        item.appointment_date || '...', item.time_slot || '...', <Badge status={item.status} />,
        item.status === 'Pending' ? <div className="table-actions">
          <button className="text-link success-link" disabled={busy} onClick={() => confirm({ title: 'Confirm appointment?', message: 'Confirm this appointment request? This will update its status but will not create a queue number.', confirmLabel: 'Confirm appointment', tone: 'warning', action: () => runAction(() => adapters.administrator.decideAppointment(item.id, 'Confirmed'), 'Appointment confirmed.', async () => { await Promise.all([appointmentData.reload(), portalData.reload()]) }) })}>Confirm</button>
          <button className="text-link danger-link" disabled={busy} onClick={() => confirm({ title: 'Reject appointment?', message: 'Are you sure you want to reject this appointment request?', confirmLabel: 'Reject appointment', action: () => runAction(() => adapters.administrator.decideAppointment(item.id, 'Rejected'), 'Appointment rejected.', async () => { await Promise.all([appointmentData.reload(), portalData.reload()]) }) })}>Reject</button>
        </div> : '...',
      ])} /></Panel>}
      {!appointmentData.loading && !appointmentData.error && !appointments.length && <Empty title="No appointments" text="No appointment records are visible to this administrator account." />}
    </div>}
    {page === 'queue' && <div className="page-stack">
      <SectionHeading eyebrow="ADMINISTRATOR ONLY · PATIENT DETAILS" title="Hospital-wide queue monitor" text={`Full queue rows across active departments for ${hospitalQueueData.data?.serviceDate || manilaDateString()}.`} action={<Button size="small" variant="outline" disabled={hospitalQueueData.loading} onClick={reloadHospitalQueue}>Refresh</Button>} />
      {hospitalQueueData.loading && <p role="status">{hospitalQueues.length ? 'Refreshing hospital queue...' : 'Loading hospital queue...'}</p>}
      {hospitalQueueData.error && <ErrorPanel error={hospitalQueueData.error} retry={reloadHospitalQueue} />}
      {!hospitalQueueData.loading && !hospitalQueueData.error && hospitalQueues.length > 0 && <Panel title="Today’s queue entries" subtitle="Patient names are visible only in this authenticated administrator view. Queue records are read-only here."><Table headers={['Department', 'Queue number', 'Patient', 'Service', 'Priority', 'Status', 'Checked in (Manila)']} rows={hospitalQueues.map((item) => [item.departmentName, item.queueNumber, item.patientName || 'Name unavailable', item.serviceName || 'Service unavailable', item.priority, <Badge status={item.status} />, item.checkedInAt ? new Date(item.checkedInAt).toLocaleString('en-PH', { timeZone: 'Asia/Manila', dateStyle: 'medium', timeStyle: 'short' }) : 'Time unavailable'])} /></Panel>}
      {!hospitalQueueData.loading && !hospitalQueueData.error && !hospitalQueues.length && <Empty title="No queue entries today" text="No queue records exist for the current Manila business date in active departments." />}
    </div>}
    {page === 'reports' && <div className="page-stack">
      <SectionHeading eyebrow="DATABASE-BACKED SUMMARY" title="Operational reports" text="Appointment totals use the administrator snapshot. Queue counts reflect the current active-department snapshot." action={<Button size="small" variant="outline" disabled={portalData.loading} onClick={() => { portalData.reload(); appointmentData.reload() }}>Refresh</Button>} />
      {(portalData.error || appointmentData.error) && <ErrorPanel error={portalData.error || appointmentData.error} retry={() => { portalData.reload(); appointmentData.reload() }} />}
      {(portalData.loading || appointmentData.loading) && <p role="status">Loading operational data...</p>}
      <div className="stat-grid"><LiveStat label="Appointments in report" value={operationalReport.totalAppointments} /><LiveStat label="Pending" value={operationalReport.statusCounts.Pending} /><LiveStat label="Confirmed" value={operationalReport.statusCounts.Confirmed} /><LiveStat label="Completed" value={operationalReport.statusCounts.Completed} /><LiveStat label="Waiting now" value={operationalReport.waiting} /><LiveStat label="Departments serving" value={operationalReport.serving} /></div>
      <Panel title="Appointments by department" subtitle="Historical records without a department relationship remain grouped as unassigned.">
        {operationalReport.departments.length ? <Table headers={['Department','Total','Pending','Confirmed','Completed']} rows={operationalReport.departments.map((row) => [row.department,row.total,row.pending,row.confirmed,row.completed])} /> : !portalData.loading && <Empty title="No appointment data" text="Appointments will appear here after they are recorded in Supabase." />}
      </Panel>
      <Panel title="Appointment status totals"><Table headers={['Status','Count']} rows={Object.entries(operationalReport.statusCounts).map(([status,count]) => [status,count])} /></Panel>
    </div>}
    {page === 'settings' && <div className="page-stack">
      <SectionHeading eyebrow="SYSTEM SETTINGS" title="Check-in and account controls" text="Hospital settings use administrator-only database operations. Account changes apply to your signed-in account." />
      {settingsData.error && <ErrorPanel error={settingsData.error} retry={settingsData.reload} />}
      {settingsData.loading && <p role="status">Loading current settings...</p>}
      {settingsData.data && <Panel title="Appointment check-in">
        <p>Current backend setting: <strong>{settingsData.data.find((item) => item.setting_name === 'queueease_checkin_enabled')?.setting_value || 'MISSING'}</strong></p>
        <div className="action-row"><Button disabled={busy} variant="outline" onClick={() => setCheckin(false)}>Disable check-in</Button><Button disabled={busy} onClick={() => setCheckin(true)}>Enable check-in</Button></div>
        <p className="muted-copy">The backend verifies administrator permission and fails if the required setting is missing.</p>
      </Panel>}
      {settingsData.data && <Panel title="Priority verification policy"><p>{settingsData.data.find((item) => item.setting_name === 'queueease_priority_proof_policy')?.setting_value || 'No hospital-approved proof policy is configured.'}</p><Badge tone="orange">Policy configuration remains blocked pending hospital confirmation</Badge></Panel>}
      <Panel title="Administrator profile"><form className="booking-fields-demo" onSubmit={(event) => { event.preventDefault(); runAction(async () => { const saved = await adapters.administrator.updateProfile(actor.id, profileForm); setAccountName(saved.full_name) }, 'Profile updated.') }}>
        <Field label="Full name"><input required minLength="2" maxLength="120" value={profileForm.fullName} onChange={(event) => setProfileForm({ ...profileForm, fullName: event.target.value })} /></Field>
        <Field label="Contact number"><input maxLength="30" value={profileForm.contactNumber} onChange={(event) => setProfileForm({ ...profileForm, contactNumber: event.target.value })} /></Field><Button disabled={busy}>Save profile</Button>
      </form></Panel>
      <Panel title="Change password"><form className="booking-fields-demo" onSubmit={(event) => { event.preventDefault(); runAction(async () => { const { error } = await adapters.administrator.updatePassword(passwordForm.password); if (error) throw error; setPasswordForm({ password: '', confirm: '' }) }, 'Password updated.') }}>
        <Field label="New password"><input type="password" required minLength="8" maxLength="72" autoComplete="new-password" value={passwordForm.password} onChange={(event) => setPasswordForm({ ...passwordForm, password: event.target.value })} /></Field>
        <Field label="Confirm password"><input type="password" required minLength="8" maxLength="72" autoComplete="new-password" value={passwordForm.confirm} onChange={(event) => setPasswordForm({ ...passwordForm, confirm: event.target.value })} /></Field>
        {passwordForm.confirm && passwordForm.password !== passwordForm.confirm && <p className="form-error" role="alert">Passwords do not match.</p>}
        <Button disabled={busy || !isValidPasswordConfirmation(passwordForm)}>Update password</Button>
      </form></Panel>
    </div>}
    {page === 'announcements' && <div className="page-stack">
      <SectionHeading eyebrow="PATIENT NOTIFICATIONS" title="Publish announcement" text="This existing operation sends an in-app announcement to active patient accounts." />
      <Panel title="New announcement"><form className="booking-fields-demo" onSubmit={(event) => {
        event.preventDefault()
        confirm({ title: 'Publish this announcement?', message: 'This will send an in-app announcement to active patient accounts.', confirmLabel: 'Publish announcement', tone: 'warning', action: () => runAction(() => adapters.administrator.publishAnnouncement(announcement.title.trim(), announcement.message.trim()), 'Announcement published.', async () => { await Promise.all([activityData.reload(), portalData.reload()]) }).then((ok) => { if (ok) setAnnouncement({ title: '', message: '' }); return ok }) })
      }}>
        <Field label="Title"><input required maxLength="120" value={announcement.title} onChange={(event) => setAnnouncement({ ...announcement, title: event.target.value })} /></Field>
        <Field label="Message"><textarea required maxLength="3000" rows="4" value={announcement.message} onChange={(event) => setAnnouncement({ ...announcement, message: event.target.value })} /></Field>
        <Button disabled={busy || !hasRequiredText(announcement.title, announcement.message)}>Publish announcement</Button>
      </form></Panel>
    </div>}
    {page === 'activity' && <div className="page-stack">
      <SectionHeading eyebrow="AUDIT TRAIL" title="Activity history" text="Read-only history of recorded administrator and staff actions. Times are shown in Asia/Manila." action={<Button size="small" variant="outline" disabled={activityData.loading} onClick={activityData.reload}>Refresh</Button>} />
      {activityData.error && <ErrorPanel error={activityData.error} retry={activityData.reload} />}{activityData.loading && <p role="status">Loading activity...</p>}
      {!activityData.loading && !activityData.error && activityData.data?.length > 0 && <Panel title="Recent activity" subtitle={`${activityRows.length} matching record${activityRows.length === 1 ? '' : 's'} from the latest ${activityData.data.length} available entries.`}>
        <div className="activity-filters">
          <Field label="Search activity"><input type="search" value={activitySearch} onChange={(event) => { setActivitySearch(event.target.value); setActivityPage(0) }} placeholder="Action, actor ID, record ID, or details" /></Field>
          <Field label="Action type"><select value={activityAction} onChange={(event) => { setActivityAction(event.target.value); setActivityPage(0) }}><option value="all">All actions</option>{activityActions.map((action) => <option key={action} value={action}>{activityActionLabel(action)}</option>)}</select></Field>
          <Field label="Activity date (Manila)"><input type="date" value={activityDate} onChange={(event) => { setActivityDate(event.target.value); setActivityPage(0) }} /></Field>
          {(activitySearch || activityAction !== 'all' || activityDate) && <Button type="button" variant="outline" size="small" onClick={() => { setActivitySearch(''); setActivityAction('all'); setActivityDate(''); setActivityPage(0) }}>Clear filters</Button>}
        </div>
        {visibleActivityRows.length ? <Table headers={['Date and time (Manila)', 'Actor', 'Activity', 'Record', 'Recorded details']} rows={visibleActivityRows.map((item) => [formatActivityDate(item.created_at), activityActorLabel(item.actor_type, item.actor_id), activityActionLabel(item.action), [item.entity_type, item.entity_id].filter((value) => value !== null && value !== undefined && value !== '').join(' · ') || 'Not recorded', summarizeActivityDetails(item.details)])} /> : <Empty title="No matching activity" text="Try another action, date, or search term." />}
        {activityPageCount > 1 && <nav className="activity-pagination" aria-label="Activity pages"><span>Page {activityPage + 1} of {activityPageCount}</span><div><Button type="button" variant="outline" size="small" disabled={activityPage === 0} onClick={() => setActivityPage((value) => Math.max(0, value - 1))}>Previous</Button><Button type="button" variant="outline" size="small" disabled={activityPage + 1 >= activityPageCount} onClick={() => setActivityPage((value) => Math.min(activityPageCount - 1, value + 1))}>Next</Button></div></nav>}
      </Panel>}
      {!activityData.loading && !activityData.error && !activityData.data?.length && <Empty title="No activity recorded" text="Successful administrative and queue actions will appear here." />}
    </div>}
    {['departments','services','schedules','staff'].includes(page) && <AdminConfiguration key={page} page={page} portal={portal} loading={portalData.loading} error={portalData.error} reload={portalData.reload} act={(fn, msg, refresh) => runAction(fn, msg, refresh)} busy={busy} />}
    {!['appointments','dashboard','queue','reports','departments','services','schedules','staff','settings','announcements','activity'].includes(page) && <BlockedSection page={page} />}
  </PortalLayout>
}
function AdminConfiguration({ page, portal, loading, error, reload, act, busy }) {
  const { confirm } = useFeedback()
  const staffAccountsData = useLiveData(() => page === 'staff' ? adapters.administrator.staffAccounts() : Promise.resolve([]), page)
  const emptyDepartment = {id:'',code:'',name:'',prefix:'',description:'',active:true}
  const emptyService = {id:'',departmentId:'',code:'',name:'',description:'',active:true,bookable:true}
  const emptySchedule = {id:'',departmentId:'',serviceId:'',date:'',timeSlot:'09:00',capacity:1,enabled:true}
  const emptyStaff = {userId:'',departmentId:'',canCheckIn:false,canVerifyPriority:false,canManageQueue:false,active:true}
  const [department,setDepartment]=useState(emptyDepartment)
  const [service,setService]=useState(emptyService)
  const [schedule,setSchedule]=useState(emptySchedule)
  const [staff,setStaff]=useState(emptyStaff)
  const [editingAssignment,setEditingAssignment]=useState(false)
  const emptyInvite={fullName:'',email:'',contactNumber:'',departmentId:'',canCheckIn:false,canVerifyPriority:false,canManageQueue:false}
  const [invite,setInvite]=useState(emptyInvite)
  const [month,setMonth]=useState('')
  const staffAccounts=staffAccountsData.data||[]
  const list=page==='departments'?portal.departments||[]:page==='services'?portal.services||[]:page==='schedules'?portal.schedules||[]:staffAccounts
  async function staffAction(action, success) {
    const result = await act(action, success, async () => {
      const results=await Promise.all([reload(),staffAccountsData.reload()])
      return results.every(Boolean)
    })
    if (!result) {
      await Promise.all([reload(),staffAccountsData.reload()])
      return false
    }
    return true
  }
  async function saveWithDeactivationConfirmation({ title, message, confirmLabel, isDeactivation, action, success }) {
    const perform = () => act(action, success)
    if (!isDeactivation) return perform()
    return confirm({ title, message, confirmLabel, action: perform })
  }
  const refreshAll=async()=>{await Promise.all([reload(),page==='staff'?staffAccountsData.reload():Promise.resolve(true)])}
  return <div className="page-stack"><SectionHeading eyebrow="ADMINISTRATION" title={page==='staff'?'Staff & assignments':page[0].toUpperCase()+page.slice(1)} text="Changes are checked again by administrator-only database operations." action={<Button variant="outline" onClick={refreshAll}>Refresh</Button>} />{loading&&<p role="status">Loading configuration...</p>}{error&&<ErrorPanel error={error} retry={reload}/>}<Panel title={page==='departments'?(department.id?'Edit department':'Add department'):page==='services'?(service.id?'Edit service':'Add service'):page==='schedules'?(schedule.id?'Edit schedule':'Add schedule'): 'Staff accounts and department assignments'}>
    {page==='departments'&&<form className="booking-fields-demo" onSubmit={async e=>{e.preventDefault();if(await saveWithDeactivationConfirmation({title:'Deactivate department?',message:'Patients will no longer be able to book services in this department. Existing history will remain available.',confirmLabel:'Deactivate department',isDeactivation:Boolean(department.id)&&!department.active,action:()=>adapters.administrator.upsertDepartment({...department,id:department.id||null}),success:'Department saved.'}))setDepartment(emptyDepartment)}}><Field label="Department code"><input required value={department.code} onChange={e=>setDepartment({...department,code:e.target.value})}/></Field><Field label="Name"><input required value={department.name} onChange={e=>setDepartment({...department,name:e.target.value})}/></Field><Field label="Queue prefix"><input required value={department.prefix} onChange={e=>setDepartment({...department,prefix:e.target.value})}/></Field><Field label="Description"><input value={department.description} onChange={e=>setDepartment({...department,description:e.target.value})}/></Field><Field label="Active"><input type="checkbox" checked={department.active} onChange={e=>setDepartment({...department,active:e.target.checked})}/></Field><div className="form-actions"><Button disabled={busy}>{department.id?'Update department':'Add department'}</Button>{department.id&&<Button type="button" variant="outline" disabled={busy} onClick={()=>setDepartment(emptyDepartment)}>Cancel edit</Button>}</div></form>}
    {page==='services'&&<form className="booking-fields-demo" onSubmit={async e=>{e.preventDefault();if(await saveWithDeactivationConfirmation({title:'Deactivate service?',message:'Patients will no longer be able to book this service. Existing appointment history will remain available.',confirmLabel:'Deactivate service',isDeactivation:Boolean(service.id)&&!service.active,action:()=>adapters.administrator.upsertService({...service,id:service.id||null}),success:'Service saved.'}))setService(emptyService)}}><Field label="Department"><select required value={service.departmentId} onChange={e=>setService({...service,departmentId:e.target.value})}><option value="">Select</option>{(portal.departments||[]).map(d=><option key={d.id} value={d.id}>{d.name}</option>)}</select></Field><Field label="Code"><input required value={service.code} onChange={e=>setService({...service,code:e.target.value})}/></Field><Field label="Name"><input required value={service.name} onChange={e=>setService({...service,name:e.target.value})}/></Field><Field label="Description"><input value={service.description} onChange={e=>setService({...service,description:e.target.value})}/></Field><Field label="Active"><input type="checkbox" checked={service.active} onChange={e=>setService({...service,active:e.target.checked})}/></Field><Field label="Bookable"><input type="checkbox" checked={service.bookable} onChange={e=>setService({...service,bookable:e.target.checked})}/></Field><div className="form-actions"><Button disabled={busy}>{service.id?'Update service':'Add service'}</Button>{service.id&&<Button type="button" variant="outline" disabled={busy} onClick={()=>setService(emptyService)}>Cancel edit</Button>}</div></form>}
    {page==='schedules'&&<><form className="booking-fields-demo" onSubmit={async e=>{e.preventDefault();if(await saveWithDeactivationConfirmation({title:'Disable this schedule?',message:'This schedule will no longer accept bookings. Existing appointments will remain unchanged.',confirmLabel:'Disable schedule',isDeactivation:Boolean(schedule.id)&&!schedule.enabled,action:()=>adapters.administrator.saveSchedule({...schedule,id:schedule.id||null,departmentId:Number(schedule.departmentId),serviceId:Number(schedule.serviceId),capacity:Number(schedule.capacity)}),success:'Schedule saved as unpublished.'}))setSchedule(emptySchedule)}}><Field label="Department"><select required value={schedule.departmentId} onChange={e=>setSchedule({...schedule,departmentId:e.target.value,serviceId:''})}><option value="">Select</option>{(portal.departments||[]).map(d=><option key={d.id} value={d.id}>{d.name}</option>)}</select></Field><Field label="Service"><select required value={schedule.serviceId} onChange={e=>setSchedule({...schedule,serviceId:e.target.value})}><option value="">Select</option>{(portal.services||[]).filter(s=>String(s.department_id)===String(schedule.departmentId)).map(s=><option key={s.id} value={s.id}>{s.name}</option>)}</select></Field><Field label="Date"><input required type="date" value={schedule.date} onChange={e=>setSchedule({...schedule,date:e.target.value})}/></Field><Field label="Time slot"><input required value={schedule.timeSlot} onChange={e=>setSchedule({...schedule,timeSlot:e.target.value})}/></Field><Field label="Capacity"><input required type="number" min="1" max="500" value={schedule.capacity} onChange={e=>setSchedule({...schedule,capacity:e.target.value})}/></Field><Field label="Enabled"><input type="checkbox" checked={schedule.enabled} onChange={e=>setSchedule({...schedule,enabled:e.target.checked})}/></Field><div className="form-actions"><Button disabled={busy}>{schedule.id?'Update schedule':'Add schedule'}</Button>{schedule.id&&<Button type="button" variant="outline" disabled={busy} onClick={()=>setSchedule(emptySchedule)}>Cancel edit</Button>}</div></form><form className="action-row" onSubmit={e=>{e.preventDefault();confirm({title:'Publish booking period?',message:'Patients will be able to request appointments during this period according to published schedules and available capacity.',confirmLabel:'Publish and open',tone:'warning',action:()=>act(()=>adapters.administrator.setBookingPeriod(month,true,true),'Booking period published and opened.')})}}><Field label="Booking month"><input required type="month" value={month} onChange={e=>setMonth(e.target.value)}/></Field><Button disabled={busy||!month}>Publish and open period</Button><Button type="button" variant="outline" disabled={busy||!month} onClick={()=>confirm({title:'Close booking period?',message:'Patients will no longer be able to book appointments in this period.',confirmLabel:'Close booking period',action:()=>act(()=>adapters.administrator.setBookingPeriod(month,true,false),'Booking period closed.')})}>Close period</Button></form></>}
    {page==='staff'&&<><form className="booking-fields-demo" onSubmit={async (event)=>{event.preventDefault();const completed=await staffAction(async()=>{const invitationId=await adapters.administrator.stageStaffInvitation(invite);return adapters.administrator.inviteStaff({invitationId})},'Staff invitation sent. The staff member must accept the email and set a password before signing in.');if(completed)setInvite(emptyInvite)}}>
    <Field label="Staff full name"><input required minLength="2" maxLength="120" autoComplete="name" value={invite.fullName} onChange={event=>setInvite({...invite,fullName:event.target.value})}/></Field>
    <Field label="Staff email"><input required type="email" maxLength="190" autoComplete="email" value={invite.email} onChange={event=>setInvite({...invite,email:event.target.value})}/></Field>
    <Field label="Contact number"><input required minLength="7" maxLength="30" autoComplete="tel" value={invite.contactNumber} onChange={event=>setInvite({...invite,contactNumber:event.target.value})}/></Field>
    <Field label="Department assignment"><select required value={invite.departmentId} onChange={event=>setInvite({...invite,departmentId:event.target.value})}><option value="">Select active department</option>{(portal.departments||[]).filter(department=>department.active).map(department=><option key={department.id} value={department.id}>{department.name}</option>)}</select></Field>
    <div className="staff-permission-options"><strong>Department permissions</strong><p>Choose only the actions this staff member should be allowed to perform. Permissions default to off.</p>{[['canCheckIn','Check in appointments and walk-ins'],['canManageQueue','Manage and advance the queue'],['canVerifyPriority','Verify priority']].map(([key,label])=><Field key={key} label={label}><input type="checkbox" checked={invite[key]} onChange={event=>setInvite({...invite,[key]:event.target.checked})}/></Field>)}</div>
    <p className="field-hint">Staff position is not stored by the current account schema.</p><Button disabled={busy||!invite.departmentId}>{busy?'Sending invitation...':'Add staff and send invitation'}</Button>
  </form>
  <form className="booking-fields-demo" onSubmit={async event=>{event.preventDefault();if(await confirm({title:editingAssignment?'Update department permissions?':'Assign staff to department?',message:'Apply these department permissions to the selected staff account?',confirmLabel:editingAssignment?'Update assignment':'Save assignment',tone:'warning',action:()=>staffAction(()=>adapters.administrator.assignStaff({...staff,userId:staff.userId,departmentId:Number(staff.departmentId)}),'Department permissions saved.')})){setStaff(emptyStaff);setEditingAssignment(false)}}}>
    <Field label="Active staff account"><select required value={staff.userId} onChange={event=>setStaff({...staff,userId:event.target.value})}><option value="">Select staff</option>{staffAccounts.filter(account=>account.role==='staff'&&account.is_active).map(account=><option key={account.id} value={account.id}>{account.full_name} - {account.email}</option>)}</select></Field>
    <Field label="Department"><select required value={staff.departmentId} onChange={event=>setStaff({...staff,departmentId:event.target.value})}><option value="">Select department</option>{(portal.departments||[]).map(department=><option key={department.id} value={department.id}>{department.name}</option>)}</select></Field>
    {[['canCheckIn','Check in'],['canManageQueue','Manage queue'],['canVerifyPriority','Verify priority'],['active','Active assignment']].map(([key,label])=><Field key={key} label={label}><input type="checkbox" checked={staff[key]} onChange={event=>setStaff({...staff,[key]:event.target.checked})}/></Field>)}
    <div className="form-actions"><Button disabled={busy||!staff.userId||!staff.departmentId}>{editingAssignment?'Update assignment':'Save assignment'}</Button>{editingAssignment&&<Button type="button" variant="outline" disabled={busy} onClick={()=>{setStaff(emptyStaff);setEditingAssignment(false)}}>Cancel edit</Button>}</div>
  </form></>}
  </Panel>
  {page==='schedules'&&<Panel title="Booking periods"><Table headers={['Month','Published','Open']} rows={(portal.booking_periods||[]).map(p=>[p.period_month,p.published?'Yes':'No',p.open?'Yes':'No'])}/></Panel>}
  {page==='staff'&&<>
    {staffAccountsData.loading&&<p role="status">Loading staff accounts...</p>}{staffAccountsData.error&&<ErrorPanel error={staffAccountsData.error} retry={staffAccountsData.reload}/>}
    <Panel title="Staff accounts"><Table headers={['Name','Email','Status','Department','Actions']} rows={staffAccounts.map((row) => {
      const role = row.account_type || (row.role === 'staff' ? 'staff' : 'invitation')
      const statusLabel = row.account_status || (row.invitation_status === 'invited' ? 'Invitation sent; setup pending' : row.is_active ? 'Active' : 'Inactive')
      const actions = role === 'invitation' ? <div className="table-actions">
      <button type="button" className="text-link" disabled={busy} onClick={() => staffAction(() => adapters.administrator.inviteStaff({ invitationId: row.id }), 'Invitation status updated. The staff member gets access only after confirming email and setting a password.')}>{row.invitation_status === 'sending' ? 'Check / retry send' : row.invitation_status === 'invited' ? 'Check acceptance / retry setup' : 'Send invitation'}</button>
        {row.invitation_status === 'pending' && <button type="button" className="text-link danger-link" disabled={busy} onClick={() => confirm({ title: 'Cancel unsent invitation?', message: 'Cancel this staged staff request? The account list and any existing patient account will remain unchanged.', confirmLabel: 'Cancel invitation', action: () => staffAction(() => adapters.administrator.cancelStaffInvitation(row.id), 'Unsent staff invitation cancelled.') })}>Cancel request</button>}
      </div> : <div className="table-actions"><button type="button" className={row.is_active ? 'text-link danger-link' : 'text-link'} disabled={busy} onClick={() => row.is_active ? confirm({ title: 'Deactivate staff account?', message: 'This account will lose access to department operations. Assignment history will remain preserved and inactive.', confirmLabel: 'Deactivate account', action: () => staffAction(() => adapters.administrator.setStaffAccountActive(row.id, false), 'Staff account deactivated.') }) : staffAction(() => adapters.administrator.setStaffAccountActive(row.id, true), 'Staff account reactivated. Department assignments remain inactive until restored separately.')}>{row.is_active ? 'Deactivate account' : 'Reactivate account'}</button></div>
      return [row.full_name,row.email,statusLabel,row.department_name || (role === 'staff' ? 'See department assignments' : '—'),actions]
    })} />
      {!staffAccountsData.loading && !staffAccounts.length && <Empty title="No staff accounts or pending invitations" text="Add a staff member here. Patient accounts are not part of Staff Management." />}
    </Panel>
    <Panel title="Department assignments"><Table headers={['Staff','Department','Check-in','Queue','Priority','Active','Edit']} rows={(portal.assignments||[]).map(a=>[staffAccounts.find(s=>s.id===a.user_id)?.full_name||a.user_id,a.department_name,a.can_check_in?'Yes':'No',a.can_manage_queue?'Yes':'No',a.can_verify_priority?'Yes':'No',a.active?'Yes':'No',<button type="button" className="text-link" aria-label={`Edit assignment for ${staffAccounts.find(s=>s.id===a.user_id)?.full_name||a.user_id}`} onClick={()=>{setStaff({userId:String(a.user_id),departmentId:String(a.department_id),canCheckIn:a.can_check_in,canVerifyPriority:a.can_verify_priority,canManageQueue:a.can_manage_queue,active:a.active});setEditingAssignment(true)}}>Edit</button>])}/>{editingAssignment&&staff.userId&&<p className="inline-edit-note" role="status">Editing department assignment for {staffAccounts.find(s=>s.id===staff.userId)?.full_name||staff.userId}. Use the form above to save, or cancel the edit.</p>}</Panel>
  </>}
  {page!=='staff'&&<Panel title={page==='departments'?'Departments':page==='services'?'Services':'Department schedules'}>{list.length?<Table headers={page==='departments'?['Code','Department','Prefix','Active','Edit']:page==='services'?['Department','Code','Service','Bookable','Edit']:['Department','Service','Date','Time','Capacity','Schedule','Booking period','Actions']} rows={list.map(row=>page==='departments'?[row.code,row.name,row.prefix,row.active?'Yes':'No',<button className="text-link" onClick={()=>setDepartment({id:row.id,code:row.code,name:row.name,prefix:row.prefix,description:row.description||'',active:row.active})}>Edit</button>]:page==='services'?[row.department_name,row.code,row.name,row.bookable?'Yes':'No',<button className="text-link" onClick={()=>setService({id:row.id,departmentId:String(row.department_id),code:row.code,name:row.name,description:row.description||'',active:row.active,bookable:row.bookable})}>Edit</button>]:[row.department_name,row.service_name,row.date,row.time_slot,row.capacity,row.published?'Published':'Unpublished',row.period_published?(row.period_open?'Open':'Closed'):'Unpublished',<div className="table-actions"><button className="text-link" onClick={()=>setSchedule({id:row.id,departmentId:String(row.department_id),serviceId:String(row.service_id),date:row.date,timeSlot:row.time_slot,capacity:row.capacity,enabled:row.enabled})}>Edit</button><button className="text-link" disabled={busy} onClick={()=>row.published?confirm({title:'Unpublish schedule?',message:'Patients will no longer be able to book this schedule.',confirmLabel:'Unpublish schedule',action:()=>act(()=>adapters.administrator.publishSchedule(row.id,false),'Schedule unpublished.')}):act(()=>adapters.administrator.publishSchedule(row.id,true),'Schedule published.')}>{row.published?'Unpublish':'Publish'}</button></div>])}/>:!loading&&<Empty title="No records" text="No records are currently available."/>}</Panel>}</div>
}

function StaffLivePortal({ actor, page, setPage, onLogout }) {
  const { notify, confirm } = useFeedback()
  const data = useLiveData(() => adapters.staff.portalSnapshot(), actor.id)
  const reloadStaffData = data.reload
  const [busy, setBusy] = useState(false)
  const actionLock = useRef(false)
  const [departmentId, setDepartmentId] = useState('')
  const [appointmentSearch, setAppointmentSearch] = useState('')
  const [appointmentDateFilter, setAppointmentDateFilter] = useState('all')
  const [queueStatusFilter, setQueueStatusFilter] = useState('active')
  const [walkin, setWalkin] = useState({ serviceId:'', fullName:'', contactNumber:'', email:'', requestedPriorityType:'Regular' })
  const [walkinRequestError, setWalkinRequestError] = useState('')
  const [walkinRequestMismatch, setWalkinRequestMismatch] = useState(false)
  const snapshot = data.data || { assignments:[],departments:[],services:[],appointments:[],queues:[] }
  const selected = snapshot.departments.find((d) => String(d.id) === String(departmentId)) || snapshot.departments[0]
  useEffect(() => {
    const refresh = () => { if (document.visibilityState === 'visible' && navigator.onLine !== false) reloadStaffData() }
    const timer = window.setInterval(refresh, 10000)
    window.addEventListener('online', refresh)
    document.addEventListener('visibilitychange', refresh)
    return () => { window.clearInterval(timer); window.removeEventListener('online', refresh); document.removeEventListener('visibilitychange', refresh) }
  }, [reloadStaffData])
  async function act(fn, msg) { const release=acquireActionLock(actionLock); if (!release) return false; setBusy(true); try { const result=await fn(); const baseMessage=typeof msg==='function'?msg(result):msg; const message=baseMessage + (result?.queue_number ? ` ${result.queue_number}` : ''); const refreshed=await data.reload(); notify({type:refreshed?'success':'warning',title:refreshed?'Completed':'Saved, refresh needed',message:message+(refreshed?'':' Updated data could not be loaded; refresh to retry.')}); return true } catch(e) { notify({type:'error',title:'Unable to complete',message:errorText(e)}); return false } finally { release(); setBusy(false) } }
  function confirmQueueAction(title, message, label, operation) { return confirm({ title, message, confirmLabel: label, tone: 'warning', action: operation }) }
  const services = snapshot.services.filter((s) => String(s.department_id) === String(selected?.id) && s.active)
  const appointments = snapshot.appointments.filter((a) => String(a.department_id) === String(selected?.id))
  const today = manilaDateString()
  const confirmedAppointments = appointments.filter((appointment) => {
    if (appointment.status !== 'Confirmed') return false
    const query = appointmentSearch.trim().toLocaleLowerCase()
    if (appointmentDateFilter === 'today' && appointment.appointment_date !== today) return false
    if (appointmentDateFilter === 'upcoming' && appointment.appointment_date < today) return false
    if (!query) return true
    return [appointment.full_name, appointment.purpose, appointment.service_name, appointment.appointment_date, appointment.time_slot]
      .some((value) => String(value || '').toLocaleLowerCase().includes(query))
  })
  const queues = snapshot.queues.filter((q) => String(q.department_id) === String(selected?.id))
  const visibleQueues = queues.filter((queue) => queueStatusFilter === 'all'
    ? true
    : queueStatusFilter === 'active'
      ? ['Waiting', 'Serving', 'Skipped'].includes(queue.status) && queue.service_date === manilaDateString()
      : queue.status === queueStatusFilter)
  async function submitWalkin(event) {
    event.preventDefault()
    setWalkinRequestError('')
    let pending
    try {
      pending = await prepareWalkinRegistrationRequest(actor.id, walkin)
    } catch (error) {
      setWalkinRequestError(errorText(error) || 'Could not preserve this registration for a safe retry.')
      setWalkinRequestMismatch(false)
      return
    }
    if (!pending.matchesPending) {
      setWalkinRequestError('A previous walk-in request is pending with different details. Restore the original details to retry it, or explicitly start a new registration after checking whether the earlier request succeeded.')
      setWalkinRequestMismatch(true)
      return
    }
    setWalkinRequestMismatch(false)
    const completed = await confirm({
      title: 'Register walk-in?',
      message: 'Register this walk-in for the selected service and create a Regular-priority queue entry?',
      confirmLabel: 'Register walk-in',
      tone: 'warning',
      action: async () => {
        const succeeded = await act(
          () => adapters.staff.registerWalkin({ ...walkin, requestId: pending.requestId }),
          'Walk-in registered.',
        )
        if (succeeded) retireWalkinRegistrationRequest(actor.id, pending.requestId)
        return succeeded
      },
    })
    if (completed) setWalkin({ serviceId:'', fullName:'', contactNumber:'', email:'', requestedPriorityType:'Regular' })
  }
  async function startFreshWalkin() {
    return confirm({
      title: 'Start a new walk-in registration?',
      message: 'The previous request may already have created a queue entry. Check the department queue before continuing. Starting a new registration creates a separate request.',
      confirmLabel: 'Start new registration',
      tone: 'warning',
      action: () => {
        startNewWalkinRegistrationRequest(actor.id)
        setWalkinRequestError('')
        setWalkinRequestMismatch(false)
        return true
      },
    })
  }
  return <PortalLayout role="staff" actor={actor} page={page} setPage={setPage} title="Department staff" subtitle="Only assigned department records are available" mode="live" onLogout={onLogout}>
    {data.loading && <p role="status">Loading assigned departments...</p>}{data.error && <ErrorPanel error={data.error} retry={data.reload} />}
    {!data.loading && !data.error && !snapshot.departments.length && <Empty title="No active department assignments" text="Ask an administrator to assign your staff account." />}
    {!!snapshot.departments.length && <div className="page-stack"><SectionHeading eyebrow="ASSIGNED WORKSPACE" title={page === 'checkin' ? 'Appointment check-in' : page === 'history' ? 'Queue activity' : 'Department queue'} text="Department choices come from your active server assignments." />
      <Panel title="Assigned department"><Field label="Department"><select value={selected?.id || ''} onChange={(e)=>{setDepartmentId(e.target.value);setWalkin((current)=>({...current,serviceId:''}))}}>{snapshot.departments.map(d=><option key={d.id} value={d.id}>{d.name}</option>)}</select></Field><p>Permissions: {selected?.can_check_in ? 'Check-in ' : ''}{selected?.can_manage_queue ? 'Queue management ' : ''}{selected?.can_verify_priority ? 'Priority verification' : ''}</p></Panel>
      {(page === 'dashboard' || page === 'queue' || page === 'history') && <Panel title="Department queue" subtitle="Verified Senior/PWD are served ahead of Regular; FIFO is used within each priority group." action={<Button disabled={busy || !selected?.can_manage_queue} onClick={()=>confirmQueueAction('Call next patient?','The next eligible queue entry will move into serving status.','Call next',()=>act(()=>adapters.staff.callNext(selected.id),'Next patient called.'))}>Call next</Button>}><div className="booking-fields-demo"><Field label="Queue status"><select value={queueStatusFilter} onChange={(event)=>setQueueStatusFilter(event.target.value)}><option value="active">Active today</option><option value="all">All dates and statuses</option>{['Waiting','Serving','Completed','Skipped','No-show'].map((status)=><option key={status} value={status}>{status}</option>)}</select></Field></div>{visibleQueues.length ? <Table headers={['Number','Patient','Service','Priority','Status','Actions']} rows={visibleQueues.map(q=>[q.queue_number,q.patient_name,q.service_name,q.priority,<Badge status={q.status}/>,<div className="table-actions">{q.status==='Serving' && <><button className="text-link success-link" disabled={busy||!selected?.can_manage_queue} onClick={()=>confirmQueueAction('Complete this queue visit?','Mark this patient visit as completed?','Complete visit',()=>act(()=>adapters.staff.updateQueueStatus(q.id,'Completed'),'Patient completed.'))}>Complete</button><button className="text-link" disabled={busy||!selected?.can_manage_queue} onClick={()=>confirmQueueAction('Skip this queue entry?','This entry will be skipped in the active queue.','Skip patient',()=>act(()=>adapters.staff.updateQueueStatus(q.id,'Skipped'),'Patient skipped.'))}>Skip</button><button className="text-link" disabled={busy||!selected?.can_manage_queue} onClick={()=>confirmQueueAction('Mark as no-show?','This queue entry will be marked no-show.','Mark no-show',()=>act(()=>adapters.staff.updateQueueStatus(q.id,'No-show'),'Marked no-show.'))}>No-show</button></>}{q.status==='Waiting' && <button className="text-link" disabled={busy||!selected?.can_manage_queue} onClick={()=>confirmQueueAction('Mark as no-show?','This queue entry will be marked no-show.','Mark no-show',()=>act(()=>adapters.staff.updateQueueStatus(q.id,'No-show'),'Marked no-show.'))}>No-show</button>}{q.status==='Skipped' && <button className="text-link" disabled={busy||!selected?.can_manage_queue} onClick={()=>confirmQueueAction('Return this entry to waiting?','This queue entry will return to the waiting list.','Return to waiting',()=>act(()=>adapters.staff.updateQueueStatus(q.id,'Waiting'),'Returned to waiting.'))}>Return to waiting</button>}</div>])} /> : <Empty title="No queue entries for this filter" text="Change the status filter or check in an eligible appointment." />}</Panel>}
      {(page === 'dashboard' || page === 'checkin') && <Panel title="Confirmed appointments" subtitle="Confirmation does not create a queue number."><div className="booking-fields-demo"><Field label="Search confirmed appointments"><input type="search" value={appointmentSearch} onChange={(event) => setAppointmentSearch(event.target.value)} placeholder="Patient, purpose, service, date, or time" /></Field><Field label="Appointment date"><select value={appointmentDateFilter} onChange={(event)=>setAppointmentDateFilter(event.target.value)}><option value="all">All dates</option><option value="today">Today</option><option value="upcoming">Today and upcoming</option></select></Field></div>{confirmedAppointments.length ? <Table headers={['Patient','Purpose','Date','Time','Service','Queue','Action']} rows={confirmedAppointments.map(a=>{
        const dateStatus=appointmentCheckinDateStatus(a.appointment_date,today)
        let action
        if(a.queue_id) action='Already checked in'
        else if(!selected?.can_check_in) action='Check-in permission required'
        else if(dateStatus==='future') action=<span className="muted-copy">Check-in is available on the scheduled appointment date.</span>
        else if(dateStatus==='past') action=<span className="muted-copy">The scheduled check-in date has passed.</span>
        else if(dateStatus==='invalid') action=<span className="muted-copy">The appointment date is unavailable. Contact an administrator.</span>
        else action=<Button size="small" disabled={busy} onClick={()=>confirmQueueAction('Check in this appointment?','Checking in creates the appointment queue entry for this department.','Check in patient',()=>act(()=>adapters.staff.checkInAppointment(a.id),'Patient checked in.'))}>Check in</Button>
        return [a.full_name,a.purpose,a.appointment_date,a.time_slot,a.service_name,a.queue_id ? 'Already checked in' : 'Not checked in',action]
      })} /> : <Empty title={appointmentSearch || appointmentDateFilter!=='all' ? 'No matching confirmed appointments' : 'No confirmed appointments'} text="Try changing the search or date filter." />}</Panel>}
      {(page === 'dashboard' || page === 'checkin') && <Panel title="Register walk-in" subtitle="Select a requested category. Until an approved hospital policy is configured, every walk-in enters as Regular priority."><form className="booking-fields-demo walkin-registration-form" onSubmit={submitWalkin}>
        <Field label="Service"><select required value={walkin.serviceId} onChange={e=>{setWalkin({...walkin,serviceId:e.target.value});setWalkinRequestError('')}}><option value="">Select service</option>{services.map(s=><option key={s.id} value={s.id}>{s.name}</option>)}</select></Field>
        <Field label="Priority type"><select value={walkin.requestedPriorityType} onChange={e=>{setWalkin({...walkin,requestedPriorityType:e.target.value});setWalkinRequestError('')}}><option value="Regular">Regular</option><option value="Senior">Senior Citizen</option><option value="PWD">PWD</option></select></Field>
        <Field label="Full name"><input required value={walkin.fullName} onChange={e=>setWalkin({...walkin,fullName:e.target.value})}/></Field>
        <Field label="Mobile number"><input value={walkin.contactNumber} onChange={e=>setWalkin({...walkin,contactNumber:e.target.value})}/></Field>
        <Field label="Email"><input type="email" value={walkin.email} onChange={e=>setWalkin({...walkin,email:e.target.value})}/></Field>
        {walkinRequestError && <div className="walkin-priority-notice" role="alert">{walkinRequestError}{walkinRequestMismatch && <div><Button type="button" variant="outline" size="small" onClick={startFreshWalkin}>Start a new registration</Button></div>}</div>}
        {walkin.requestedPriorityType !== 'Regular' && <p className="walkin-priority-notice" role="status">Priority verification is unavailable because the hospital has not configured an approved proof policy. This requested category will be recorded separately; the queue entry will remain Regular priority. No proof requirements are currently configured.</p>}
        <Button disabled={busy||!selected?.can_check_in||!walkin.serviceId}>Register and check in</Button>
      </form></Panel>}
      <Panel title="Priority verification"><p>Disabled until the hospital configures an approved proof policy. Walk-ins remain Regular priority.</p><Badge tone="orange">Policy required</Badge></Panel>
    </div>}
  </PortalLayout>
}

function BlockedSection({ page }) {
  return <div className="page-stack"><SectionHeading eyebrow="NOT AVAILABLE" title="This page is outside the active workflow" text={`“${page}” is not part of the current live QueueEase scope.`} /><Panel><p>Use the patient booking, appointment review, department queue, administration, or public display workflows.</p></Panel></div>
}

function PublicLiveDisplay() {
  const { notify } = useFeedback()
  const snapshot = useLiveData(() => adapters.publicDisplay.snapshot())
  const reloadSnapshot = snapshot.reload
  const [now, setNow] = useState(new Date())
  const [online, setOnline] = useState(() => navigator.onLine !== false)
  useEffect(() => { const timer = setInterval(() => setNow(new Date()), 1000); return () => clearInterval(timer) }, [])
  useEffect(() => { if (snapshot.error) notify({ type: 'error', title: 'Public queue update failed', message: snapshot.error }) }, [snapshot.error, notify])
  useEffect(() => {
    const refresh = () => { if (navigator.onLine !== false && document.visibilityState === 'visible') reloadSnapshot() }
    const wentOnline = () => { setOnline(true); refresh() }
    const wentOffline = () => setOnline(false)
    const timer = setInterval(refresh, 10000)
    window.addEventListener('online', wentOnline)
    window.addEventListener('offline', wentOffline)
    document.addEventListener('visibilitychange', refresh)
    return () => { clearInterval(timer); window.removeEventListener('online', wentOnline); window.removeEventListener('offline', wentOffline); document.removeEventListener('visibilitychange', refresh) }
  }, [reloadSnapshot])
  const rows = snapshot.data || []
  const connectionLabel = !online ? 'OFFLINE · WAITING TO RECONNECT' : snapshot.error ? (snapshot.data ? 'RECONNECTING · LAST UPDATE FAILED' : 'CONNECTION UNAVAILABLE') : snapshot.loading ? (snapshot.data ? 'UPDATING QUEUES' : 'CONNECTING TO QUEUE') : 'LIVE · REFRESHES EVERY 10 SECONDS'
  const connectionClass = !online || snapshot.error ? 'display-connection display-connection-error' : snapshot.loading ? 'display-connection display-connection-pending' : 'display-connection display-connection-live'
  return <main className="public-display"><header className="display-header"><div className="display-brand"><span className="display-brand-mark"><Icon name="cross" /></span><div><strong>QueueEase</strong><small>OUTPATIENT SERVICES - QUEUE DISPLAY</small></div></div><div className="display-clock"><span>{now.toLocaleTimeString('en-PH', { timeZone: 'Asia/Manila', hour: '2-digit', minute: '2-digit' })}</span><small>{now.toLocaleDateString('en-PH', { timeZone: 'Asia/Manila', weekday: 'long', month: 'long', day: 'numeric' })}</small></div><a className="display-exit" href={window.location.pathname}>Exit display</a></header>
    <div className="display-title-row"><div><span className={connectionClass} role="status"><i /> {connectionLabel}</span><h1>Please proceed when your number is called</h1></div><span className="display-demo">PUBLIC DATA ONLY</span></div>
    {snapshot.error && <div className="display-error" role="alert">Queue updates could not be loaded: {snapshot.error} <button onClick={reloadSnapshot} disabled={!online || snapshot.loading}>Retry</button></div>}
    {!snapshot.data && snapshot.loading && <p role="status">Connecting to the public queue snapshot...</p>}
    <div className="display-departments">{rows.map((department) => { const services = department.services || []; const groups = services.length ? services : [{ serviceId: 'department', serviceName: department.departmentName, currentlyServing: department.currentlyServing, waitingNumbers: department.waitingNumbers }]; const waitingCount = groups.reduce((sum, service) => sum + service.waitingNumbers.length, 0); return <section className={`display-department dept-color-${departmentColorKey(department.departmentId)}`} key={department.departmentId}><header><span className="display-dept-icon"><Icon name="building" /></span><h2>{department.departmentName}</h2><span className="display-waiting-count">{waitingCount} waiting</span></header>{groups.map((service) => <article className="display-service-queue" key={service.serviceId}><strong>{service.serviceName}</strong><span>NOW SERVING</span><b aria-live="polite">{service.currentlyServing || '- - -'}</b><small>{service.waitingNumbers.length ? `Next: ${service.waitingNumbers.slice(0, 3).join(', ')}` : 'No one waiting'}</small></article>)}</section> })}</div>
    {!snapshot.loading && !snapshot.error && !rows.length && <p className="display-privacy">No public queue records are available.</p>}
    <span className="display-privacy">Queue numbers only are displayed. Patient names and private information are excluded.</span>
  </main>
}
function ErrorPanel({ error, retry }) { return <Panel title="Unable to load data"><p role="alert">{error}</p><Button variant="outline" onClick={retry}>Retry</Button></Panel> }
function LiveStat({ label, value }) { return <article className="stat-card"><span className="stat-icon stat-blue"><Icon name="info" /></span><div><small>{label}</small><strong>{value}</strong></div></article> }
