import { useEffect, useMemo, useState } from 'react'
import { DEMO_ACCOUNTS } from './demoData'
import { useDemoStore, getPublicQueueSnapshot } from './demoStore'
import { Icon, Badge, Button, Field } from './ui'
import { PatientPortal } from './PatientPortal'
import { StaffPortal } from './StaffPortal'
import { AdminPortal } from './AdminPortal'
import './demo.css'


function DemoLogin({ onLogin, onRegister, state }) {
  const [role, setRole] = useState('patient')
  const [selectedAccountId, setSelectedAccountId] = useState(DEMO_ACCOUNTS[0].id)
  const [registering, setRegistering] = useState(false)
  const [registration, setRegistration] = useState({ name: '', email: '', phone: '' })
  const [error, setError] = useState('')
  const accounts = role === 'patient'
    ? state.patients.map((item) => ({ ...item, role: 'patient' }))
    : role === 'staff'
      ? state.staff.filter((item) => item.active).map((item) => ({ ...item, role: 'staff' }))
      : DEMO_ACCOUNTS.filter((item) => item.role === role)
  const accountId = accounts.some((item) => item.id === selectedAccountId) ? selectedAccountId : accounts[0]?.id
  function onRegisterSubmit() {
    try { onRegister(registration); setRegistering(false) }
    catch (registrationError) { setError(registrationError.message) }
  }
  return <main className="login-page">
    <div className="login-top"><a className="brand" href="#"><span className="brand-mark"><Icon name="ticket" /></span><span>queue<span className="brand-accent">ease</span></span></a><Badge tone="blue">FRONTEND DEMO</Badge></div>
    <div className="login-layout"><section className="login-intro"><div className="eyebrow"><span className="eyebrow-dot" /> Hospital outpatient services</div><h1>Appointments and queues,<br /><span>all in one place.</span></h1><p>Explore a connected demo for patients, department teams, and hospital administrators.</p><div className="login-assurance"><span><Icon name="shield" /></span><div><strong>Demo environment</strong><small>Data stays in this browser. No hospital system is connected.</small></div></div></section>
      <section className="login-card"><span className="mini-label">WELCOME TO QUEUEEASE</span><h2>{registering ? 'Create a patient demo profile' : 'Choose a demo account'}</h2><p>{registering ? 'Create a local sample profile to explore the patient experience.' : 'Switch roles to explore connected workflows across the system.'}</p>{registering ? <form className="register-form" onSubmit={(e) => { e.preventDefault(); setError(''); onRegisterSubmit() }}><Field label="Full name"><input required minLength="2" value={registration.name} onChange={(e) => setRegistration({ ...registration, name: e.target.value })} /></Field><Field label="Email address"><input required type="email" value={registration.email} onChange={(e) => setRegistration({ ...registration, email: e.target.value })} /></Field><Field label="Mobile number"><input value={registration.phone} onChange={(e) => setRegistration({ ...registration, phone: e.target.value })} /></Field>{error && <p className="form-error" role="alert">{error}</p>}<p className="demo-note"><Icon name="info" /> Demo profile only. No password or hospital account is created.</p><Button full>Create patient demo profile <Icon name="arrow" /></Button><button type="button" className="display-link" onClick={() => setRegistering(false)}>Back to demo sign in</button></form> : <><div className="role-tabs" role="tablist" aria-label="Demo role">{[['patient', 'Patient'], ['staff', 'Department staff'], ['admin', 'Administrator']].map(([value, label]) => <button key={value} role="tab" aria-selected={role === value} className={role === value ? 'selected' : ''} onClick={() => setRole(value)}>{label}</button>)}</div><label className="field-label" htmlFor="demo-account">Demo account</label><select id="demo-account" value={accountId} onChange={(e) => setSelectedAccountId(e.target.value)}>{accounts.map((account) => <option key={account.id} value={account.id}>{account.name}{account.departmentId ? `  -  ${account.departmentId}` : ''}</option>)}</select><div className="demo-credentials"><Icon name="info" /><span><strong>Demo access</strong><small>{accounts.find((item) => item.id === accountId)?.email}</small><small>No password is used in this browser-only demo.</small></span></div><Button full onClick={() => onLogin(accounts.find((item) => item.id === accountId))}>Continue as {role === 'admin' ? 'administrator' : role} <Icon name="arrow" /></Button>{role === 'patient' && <button className="display-link" onClick={() => setRegistering(true)}>Create a patient demo profile <Icon name="plus" /></button>}<button className="display-link" onClick={() => onLogin({ role: 'public', name: 'Waiting room display', id: 'public-demo' })}>Open the public queue display <Icon name="arrow" /></button></>}</section></div>
    <footer className="login-footer"><span>QUEUEEASE  -  OUTPATIENT FLOW DEMO</span><span>Sample departments and records  -  Frontend only</span></footer>
  </main>
}

function PublicDisplay({ state, setPage }) {
  const [now, setNow] = useState(new Date())
  useEffect(() => { const timer = setInterval(() => setNow(new Date()), 1000); return () => clearInterval(timer) }, [])
  const announcement = state.announcements.find((item) => item.active)
  const publicDepartments = getPublicQueueSnapshot(state)
  return <main className="public-display"><header className="display-header"><div className="display-brand"><span className="display-brand-mark"><Icon name="cross" /></span><div><strong>{state.settings.hospitalName}</strong><small>OUTPATIENT SERVICES  -  QUEUE DISPLAY</small></div></div><div className="display-clock"><span>{now.toLocaleTimeString('en-PH', { timeZone: 'Asia/Manila', hour: '2-digit', minute: '2-digit' })}</span><small>{now.toLocaleDateString('en-PH', { timeZone: 'Asia/Manila', weekday: 'long', month: 'long', day: 'numeric' })}</small></div><button className="display-exit" onClick={() => setPage('login')}>Exit display</button></header><div className="display-title-row"><div><span className="display-live"><i /> LIVE QUEUE</span><h1>Please proceed when your number is called</h1></div><span className="display-demo">SAMPLE DISPLAY</span></div><div className="display-departments">{publicDepartments.map((department) => <section className={`display-department ${department.color}`} key={department.departmentId}><header><span className="display-dept-icon"><Icon name="building" /></span><h2>{department.departmentName}</h2><span className="display-waiting-count">{department.waitingCount} waiting</span></header><span className="display-overline">NOW SERVING</span><strong className="display-number">{department.servingNumber || '- - -'}</strong><small className="display-proceed">{department.servingNumber ? 'Please proceed to the service area' : 'No number currently being called'}</small><div className="display-next"><span>NEXT</span><div>{department.nextNumbers.length ? department.nextNumbers.map((number) => <strong key={number}>{number}</strong>) : <small>-</small>}</div></div></section>)}</div>{announcement && <footer className="display-announcement"><span><Icon name="bell" /> ANNOUNCEMENT</span><p><strong>{announcement.title}</strong>  -  {announcement.message}</p><span className="display-footer-brand">QueueEase</span></footer>}<span className="display-privacy">For your privacy, queue numbers only are displayed.</span></main>
}

export default function DemoApp() {
  const { state, run } = useDemoStore()
  const [actor, setActor] = useState(null)
  const [page, setPageState] = useState('login')
  const setPage = (next) => { if (next === 'login') setActor(null); setPageState(next); if (next === 'display') window.history.replaceState(null, '', `${window.location.pathname}#/display`); else if (window.location.hash) window.history.replaceState(null, '', window.location.pathname) }
  useEffect(() => {
    const syncHash = () => { if (window.location.hash === '#/display') setPageState('display') }
    syncHash()
    window.addEventListener('hashchange', syncHash)
    return () => window.removeEventListener('hashchange', syncHash)
  }, [])
  useEffect(() => { document.title = page === 'display' ? 'QueueEase  -  Public queue display' : 'QueueEase  -  Outpatient services' }, [page])
  const safeRun = useMemo(() => (type, payload, user) => run(type, payload, user), [run])
  if (page === 'display') return <PublicDisplay state={state} setPage={setPage} />
  if (!actor) return <DemoLogin state={state} onLogin={(account) => { setActor(account); setPageState('dashboard') }} onRegister={(values) => { const account = { id: `patient-${Date.now()}`, role: 'patient', name: values.name.trim(), email: values.email.trim().toLowerCase() }; run('REGISTER_PATIENT', { ...values, id: account.id }); setActor(account); setPageState('dashboard') }} />
  if (actor.role === 'public') return <PublicDisplay state={state} setPage={setPage} />
  if (actor.role === 'patient') return <PatientPortal state={state} actor={actor} run={safeRun} page={page} setPage={setPage} />
  if (actor.role === 'staff') return <StaffPortal state={state} actor={actor} run={safeRun} page={page} setPage={setPage} />
  return <AdminPortal state={state} actor={actor} run={safeRun} page={page} setPage={setPage} />
}
