import { useState } from 'react'

const paths = {
  ticket: <><path d="M3 8V5h18v3a3 3 0 0 0 0 6v5H3v-5a3 3 0 0 0 0-6Z"/><path d="M13 5v2m0 4v2m0 4v2"/></>,
  calendar: <><rect x="3" y="5" width="18" height="16" rx="2"/><path d="M16 3v4M8 3v4M3 11h18"/></>,
  clock: <><circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/></>,
  check: <path d="m5 12 4 4L19 6"/>,
  arrow: <><path d="M5 12h14"/><path d="m13 6 6 6-6 6"/></>,
  chevron: <path d="m9 18 6-6-6-6"/>,
  eye: <><path d="M2 12s3.6-7 10-7 10 7 10 7-3.6 7-10 7S2 12 2 12Z"/><circle cx="12" cy="12" r="3"/></>,
  eyeOff: <><path d="m3 3 18 18"/><path d="M10.6 10.6a2 2 0 0 0 2.8 2.8"/><path d="M9.9 5.2A10.7 10.7 0 0 1 12 5c6.4 0 10 7 10 7a14.6 14.6 0 0 1-3.1 3.8M6.2 6.2C3.5 8 2 12 2 12s3.6 7 10 7a10.7 10.7 0 0 0 3.2-.5"/></>,
  bell: <><path d="M18 8a6 6 0 0 0-12 0c0 7-3 7-3 9h18c0-2-3-2-3-9"/><path d="M10 21h4"/></>,
  shield: <><path d="M12 22s8-4 8-11V5l-8-3-8 3v6c0 7 8 11 8 11Z"/><path d="m9 12 2 2 4-4"/></>,
  users: <><path d="M16 21v-2a4 4 0 0 0-4-4H8a4 4 0 0 0-4 4v2"/><circle cx="10" cy="7" r="4"/><path d="M20 21v-2a4 4 0 0 0-3-3.87M16 3.13a4 4 0 0 1 0 7.75"/></>,
  volume: <><path d="M11 5 6 9H3v6h3l5 4V5Z"/><path d="M15.5 8.5a5 5 0 0 1 0 7m3-10a9 9 0 0 1 0 13"/></>,
  skip: <><path d="M5 5v14l11-7L5 5Z"/><path d="M19 5v14"/></>,
  close: <path d="m18 6-12 12M6 6l12 12"/>,
  search: <><circle cx="11" cy="11" r="7"/><path d="m20 20-4-4"/></>,
  plus: <><path d="M12 5v14M5 12h14"/></>,
  building: <><rect x="4" y="3" width="16" height="18" rx="2"/><path d="M9 21v-4h6v4M9 7h.01M15 7h.01M9 11h.01M15 11h.01M9 14h.01M15 14h.01"/></>,
  info: <><circle cx="12" cy="12" r="10"/><path d="M12 16v-4m0-4h.01"/></>,
  home: <><path d="m3 10 9-7 9 7"/><path d="M5 9v12h14V9M9 21v-7h6v7"/></>,
  list: <><path d="M8 6h13M8 12h13M8 18h13"/><path d="M3 6h.01M3 12h.01M3 18h.01"/></>,
  settings: <><circle cx="12" cy="12" r="3"/><path d="m19.4 15 .1.1 1.4 1.1-1.4 2.4-1.7-.6a8 8 0 0 1-1.5.9l-.3 1.8h-2.8l-.3-1.8a8 8 0 0 1-1.5-.9l-1.7.6-1.4-2.4 1.4-1.1a7 7 0 0 1 0-1.8L6.3 12l1.4-2.4 1.7.6a8 8 0 0 1 1.5-.9l.3-1.8H14l.3 1.8a8 8 0 0 1 1.5.9l1.7-.6 1.4 2.4-1.4 1.1a7 7 0 0 1-.1 1.9Z" transform="translate(-1 -1)"/></>,
  logout: <><path d="M10 17l5-5-5-5M15 12H3"/><path d="M12 3h6a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2h-6"/></>,
  cross: <><path d="M10 3h4v7h7v4h-7v7h-4v-7H3v-4h7V3Z"/></>,
}

export function Icon({ name, size = 18 }) { return <svg className="ui-icon" width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">{paths[name] || paths.info}</svg> }

export function Button({ children, variant = 'primary', size, full = false, ...props }) { return <button className={`button button-${variant} ${size ? `button-${size}` : ''} ${full ? 'button-full' : ''}`} {...props}>{children}</button> }

export function Field({ label, children, hint }) { return <label className="field-label">{label}{children}{hint && <small className="field-hint">{hint}</small>}</label> }

export function Badge({ children, status, tone }) {
  const normalized = (status || '').toLowerCase().replaceAll(' ', '-')
  const kind = tone || ({ pending: 'orange', confirmed: 'blue', rejected: 'rose', cancelled: 'neutral', completed: 'green', waiting: 'blue', serving: 'teal', skipped: 'orange', 'no-show': 'rose', 'checked-in': 'green' }[normalized] || 'neutral')
  return <span className={`badge badge-${kind}`}>{children ?? status}</span>
}

export function Panel({ title, subtitle, action, children, className = '' }) { return <section className={`panel ${className}`}><header className="panel-heading">{title && <div><h2>{title}</h2>{subtitle && <p>{subtitle}</p>}</div>}{action}</header>{children}</section> }

export function Empty({ icon = 'info', title, text, action }) { return <div className="empty-state"><span className="empty-icon"><Icon name={icon} size={22} /></span>{title && <strong>{title}</strong>}{text && <p>{text}</p>}{action}</div> }

export function Stat({ label, value, icon, tone = 'blue' }) { return <article className="stat-card"><span className={`stat-icon stat-${tone}`}><Icon name={icon} /></span><div><small>{label}</small><strong>{value}</strong></div></article> }

export function SectionHeading({ eyebrow, title, text, action }) { return <header className="section-heading-row"><div>{eyebrow && <span className="mini-label">{eyebrow}</span>}<h1>{title}</h1>{text && <p>{text}</p>}</div>{action}</header> }

export function Table({ headers, rows }) { return <div className="table-scroll"><table className="data-table"><thead><tr>{headers.map((head) => <th key={head}>{head}</th>)}</tr></thead><tbody>{rows.map((row, index) => <tr key={index}>{row.map((cell, cellIndex) => <td key={cellIndex}>{cell}</td>)}</tr>)}</tbody></table></div> }

export function Modal({ open, title, children, onClose }) {
  if (!open) return null
  return <div className="modal-overlay" onMouseDown={(e) => e.target === e.currentTarget && onClose()}><section className="modal-card" role="dialog" aria-modal="true" aria-labelledby="modal-title"><header><h2 id="modal-title">{title}</h2><button className="icon-button" aria-label="Close dialog" onClick={onClose}><Icon name="close" /></button></header>{children}</section></div>
}

export function Toast({ message, onClose }) {
  if (!message) return null
  return <div className="toast-message" role="status"><Icon name="info" />{message}<button className="icon-button" onClick={onClose} aria-label="Dismiss message"><Icon name="close" size={16} /></button></div>
}

const patientNav = [['dashboard', 'Overview', 'home'], ['book', 'Book appointment', 'plus'], ['appointments', 'My appointments', 'calendar'], ['queue', 'My queue', 'ticket'], ['notifications', 'Notifications', 'bell'], ['profile', 'My profile', 'users']]
const staffNav = [['dashboard', 'Overview', 'home'], ['queue', 'Queue management', 'ticket'], ['checkin', 'Appointment check-in', 'calendar'], ['history', 'Queue activity', 'list']]
const adminNav = [['dashboard', 'Overview', 'home'], ['queue', 'Queue monitor', 'volume'], ['appointments', 'Appointments', 'calendar'], ['departments', 'Departments', 'building'], ['services', 'Services', 'list'], ['staff', 'Staff & assignments', 'users'], ['schedules', 'Schedules', 'clock'], ['reports', 'Reports', 'list'], ['announcements', 'Announcements', 'bell'], ['activity', 'Activity history', 'list'], ['settings', 'Settings & account', 'settings']]

export function PortalLayout({ role, actor, page, setPage, title, subtitle, children, onReset, mode = 'demo', onLogout }) {
  const [mobileOpen, setMobileOpen] = useState(false)
  const nav = role === 'patient' ? patientNav : role === 'staff' ? staffNav : adminNav
  const label = role === 'patient' ? 'PATIENT PORTAL' : role === 'staff' ? 'DEPARTMENT STAFF' : 'ADMINISTRATION'
  return <div className="portal-shell"><aside className={`portal-sidebar ${mobileOpen ? 'open' : ''}`}><a className="brand portal-brand" href="#dashboard" onClick={(e) => { e.preventDefault(); setPage('dashboard') }}><span className="brand-mark"><Icon name="ticket" /></span><span>queue<span className="brand-accent">ease</span></span></a><span className="sidebar-label">{label}</span><nav>{nav.map(([key, text, icon]) => <button key={key} className={`nav-link ${page === key ? 'active' : ''}`} onClick={() => { setPage(key); setMobileOpen(false) }}><Icon name={icon} />{text}{key === 'queue' && role === 'staff' && <span className="nav-live" />}</button>)}</nav><div className="sidebar-foot">{mode === 'demo' ? <><div className="demo-label"><span><Icon name="info" size={16} /></span><div><strong>Demo mode</strong><small>Browser-only sample data</small></div></div><button className="reset-button" onClick={() => window.confirm('Reset all shared demo data to its original sample state?') && onReset()}>Reset demo data</button></> : <div className="demo-label"><span><Icon name="shield" size={16} /></span><div><strong>Live connection</strong><small>Supabase session active</small></div></div>}<div className="profile-row"><span className="avatar">{actor.name.split(' ').map((p) => p[0]).slice(0, 2).join('').toUpperCase()}</span><div><strong>{actor.name}</strong><small>{role === 'patient' ? 'Patient account' : role === 'staff' ? 'Assigned staff account' : 'Hospital administrator'}</small></div><button className="icon-button logout-button" title={mode === 'demo' ? 'Switch demo account' : 'Sign out'} aria-label={mode === 'demo' ? 'Switch demo account' : 'Sign out'} onClick={mode === 'demo' ? () => window.location.reload() : onLogout}><Icon name="logout" size={17} /></button></div></div></aside>{mobileOpen && <button className="mobile-scrim" onClick={() => setMobileOpen(false)} aria-label="Close navigation" />}<main className="portal-main"><header className="portal-topbar"><button className="mobile-menu" onClick={() => setMobileOpen(!mobileOpen)} aria-label="Open navigation"><span /><span /><span /></button><div className="topbar-title"><strong>{title}</strong><small>{subtitle}</small></div><div className="topbar-actions"><Badge tone={mode === 'demo' ? 'blue' : 'green'}>{mode === 'demo' ? 'DEMO' : 'LIVE'}</Badge><button className="display-shortcut" onClick={() => { window.history.replaceState(null, '', `${window.location.pathname}#/display`); window.dispatchEvent(new HashChangeEvent('hashchange')) }}><Icon name="volume" /> Public display</button><span className="avatar top-avatar">{actor.name.split(' ').map((p) => p[0]).slice(0, 2).join('').toUpperCase()}</span></div></header><div className="portal-content">{children}</div><footer className="portal-footer">{mode === 'demo' ? <><span>QueueEase  -  Frontend workflow demo</span><span>Sample records only  -  No hospital system connected</span></> : <><span>QueueEase  -  Connected Supabase session</span><span>Displayed data is restricted by database permissions</span></>}</footer></main></div>
}
