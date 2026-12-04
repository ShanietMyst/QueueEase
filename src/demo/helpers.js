import { manilaDateString } from '../lib/businessDate'
export const today = () => manilaDateString()
export const prettyDate = (value, options = { weekday: 'short', month: 'short', day: 'numeric' }) => new Date(`${value}T12:00:00+08:00`).toLocaleDateString('en-PH', { ...options, timeZone: 'Asia/Manila' })
export const initials = (name = '') => name.split(' ').map((part) => part[0]).slice(0, 2).join('').toUpperCase()