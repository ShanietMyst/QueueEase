import { manilaDateString } from '../lib/businessDate'

const today = manilaDateString()
const addDays = (date, days) => {
  const value = new Date(`${date}T00:00:00Z`)
  value.setUTCDate(value.getUTCDate() + days)
  return value.toISOString().slice(0, 10)
}

export function createInitialDemoState() {
  const departments = [
    { id: 'lab', name: 'Laboratory Services', prefix: 'LAB', color: 'teal', active: true, description: 'TRAINING SAMPLE — fictional specimen collection and diagnostic testing.' },
    { id: 'consult', name: 'General Medicine', prefix: 'GEN', color: 'blue', active: true, description: 'TRAINING SAMPLE — fictional outpatient consultations and follow-up visits.' },
    { id: 'pharmacy', name: 'Pharmacy', prefix: 'PHA', color: 'purple', active: true, description: 'TRAINING SAMPLE — fictional prescription dispensing and counseling.' },
    { id: 'radio', name: 'Radiology and Imaging', prefix: 'RAD', color: 'orange', active: true, description: 'TRAINING SAMPLE — fictional diagnostic imaging services.' },
    { id: 'pediatrics', name: 'Pediatrics', prefix: 'PED', color: 'blue', active: true, description: 'TRAINING SAMPLE — fictional child health outpatient services.' },
    { id: 'obgyn', name: 'Obstetrics and Gynecology', prefix: 'OBG', color: 'purple', active: true, description: 'TRAINING SAMPLE — fictional women’s health outpatient services.' },
    { id: 'dental', name: 'Dental Services', prefix: 'DEN', color: 'teal', active: true, description: 'TRAINING SAMPLE — fictional dental consultations and assessments.' },
    { id: 'ophthalmology', name: 'Ophthalmology', prefix: 'OPH', color: 'orange', active: true, description: 'TRAINING SAMPLE — fictional eye and vision services.' },
    { id: 'surgery', name: 'Minor Surgery', prefix: 'SUR', color: 'rose', active: true, description: 'TRAINING SAMPLE — fictional minor surgery outpatient services.' },
  ]
  const services = [
    { id: 'blood', departmentId: 'lab', name: 'Complete Blood Count', description: 'TRAINING SAMPLE — fictional CBC collection and processing.', duration: 20, active: true, bookable: true },
    { id: 'urine', departmentId: 'lab', name: 'Urinalysis', description: 'TRAINING SAMPLE — fictional urine testing.', duration: 15, active: true, bookable: true },
    { id: 'chemistry', departmentId: 'lab', name: 'Blood Chemistry', description: 'TRAINING SAMPLE — fictional blood chemistry panel.', duration: 25, active: true, bookable: true },
    { id: 'general-consult', departmentId: 'consult', name: 'General Consultation', description: 'TRAINING SAMPLE — fictional general outpatient consultation.', duration: 30, active: true, bookable: true },
    { id: 'follow-up', departmentId: 'consult', name: 'Follow-up Consultation', description: 'TRAINING SAMPLE — fictional follow-up visit.', duration: 20, active: true, bookable: true },
    { id: 'bp-assessment', departmentId: 'consult', name: 'Blood Pressure Assessment', description: 'TRAINING SAMPLE — fictional blood pressure assessment.', duration: 15, active: true, bookable: true },
    { id: 'prescription', departmentId: 'pharmacy', name: 'Prescription Pickup', description: 'TRAINING SAMPLE — fictional prescription pickup.', duration: 10, active: true, bookable: false },
    { id: 'xray', departmentId: 'radio', name: 'X-ray Request', description: 'TRAINING SAMPLE — fictional radiology request.', duration: 25, active: true, bookable: true },
    { id: 'ultrasound', departmentId: 'radio', name: 'Ultrasound Request', description: 'TRAINING SAMPLE — fictional imaging request.', duration: 30, active: true, bookable: true },
    { id: 'pediatric-consult', departmentId: 'pediatrics', name: 'Pediatric Consultation', description: 'TRAINING SAMPLE — fictional pediatric visit.', duration: 30, active: true, bookable: true },
    { id: 'child-follow-up', departmentId: 'pediatrics', name: 'Child Health Follow-up', description: 'TRAINING SAMPLE — fictional child health follow-up.', duration: 20, active: true, bookable: true },
    { id: 'growth-monitoring', departmentId: 'pediatrics', name: 'Growth Monitoring', description: 'TRAINING SAMPLE — fictional growth monitoring visit.', duration: 20, active: true, bookable: true },
    { id: 'prenatal', departmentId: 'obgyn', name: 'Prenatal Consultation', description: 'TRAINING SAMPLE — fictional prenatal outpatient visit.', duration: 30, active: true, bookable: true },
    { id: 'womens-health', departmentId: 'obgyn', name: 'Women’s Health Consultation', description: 'TRAINING SAMPLE — fictional women’s health visit.', duration: 30, active: true, bookable: true },
    { id: 'ob-follow-up', departmentId: 'obgyn', name: 'OB Follow-up', description: 'TRAINING SAMPLE — fictional OB follow-up.', duration: 20, active: true, bookable: true },
    { id: 'dental-consult', departmentId: 'dental', name: 'Dental Consultation', description: 'TRAINING SAMPLE — fictional dental consultation.', duration: 25, active: true, bookable: true },
    { id: 'oral-exam', departmentId: 'dental', name: 'Oral Examination', description: 'TRAINING SAMPLE — fictional oral examination.', duration: 20, active: true, bookable: true },
    { id: 'tooth-assessment', departmentId: 'dental', name: 'Tooth Extraction Assessment', description: 'TRAINING SAMPLE — fictional dental assessment.', duration: 20, active: true, bookable: true },
    { id: 'eye-exam', departmentId: 'ophthalmology', name: 'Eye Examination', description: 'TRAINING SAMPLE — fictional eye examination.', duration: 25, active: true, bookable: true },
    { id: 'vision-assessment', departmentId: 'ophthalmology', name: 'Vision Assessment', description: 'TRAINING SAMPLE — fictional vision assessment.', duration: 20, active: true, bookable: true },
    { id: 'surgical-consult', departmentId: 'surgery', name: 'Surgical Consultation', description: 'TRAINING SAMPLE — fictional surgical outpatient consultation.', duration: 30, active: true, bookable: true },
    { id: 'wound-assessment', departmentId: 'surgery', name: 'Wound Assessment', description: 'TRAINING SAMPLE — fictional wound assessment.', duration: 20, active: true, bookable: true },
    { id: 'postop-follow-up', departmentId: 'surgery', name: 'Postoperative Follow-up', description: 'TRAINING SAMPLE — fictional postoperative follow-up.', duration: 20, active: true, bookable: true },
  ]
  const staff = [
    { id: 'staff-lab', name: 'Jordan Reyes', email: 'lab.staff@demo.queueease', departmentId: 'lab', active: true },
    { id: 'staff-consult', name: 'Alex Rivera', email: 'consult.staff@demo.queueease', departmentId: 'consult', active: true },
    { id: 'staff-pharmacy', name: 'Sam Cruz', email: 'pharmacy.staff@demo.queueease', departmentId: 'pharmacy', active: true },
    { id: 'staff-radio', name: 'Taylor Lim', email: 'radiology.staff@demo.queueease', departmentId: 'radio', active: true },
    { id: 'staff-pediatrics', name: 'Morgan Yu', email: 'pediatrics.staff@demo.queueease', departmentId: 'pediatrics', active: true },
    { id: 'staff-obgyn', name: 'Rae Villanueva', email: 'obgyn.staff@demo.queueease', departmentId: 'obgyn', active: true },
    { id: 'staff-dental', name: 'Drew Mendoza', email: 'dental.staff@demo.queueease', departmentId: 'dental', active: true },
    { id: 'staff-ophthalmology', name: 'Quinn Bautista', email: 'eye.staff@demo.queueease', departmentId: 'ophthalmology', active: true },
    { id: 'staff-surgery', name: 'Kai Navarro', email: 'surgery.staff@demo.queueease', departmentId: 'surgery', active: true },
  ]
  const appointments = [
    { id: 'apt-1001', patientId: 'patient-demo', patient: 'Maya Santos', email: 'patient@demo.queueease', departmentId: 'lab', serviceId: 'blood', date: today, time: '09:00', purpose: 'Routine blood work', status: 'Confirmed', createdAt: new Date().toISOString() },
    { id: 'apt-1002', patientId: 'patient-2', patient: 'Noah Garcia', email: 'noah@demo.queueease', departmentId: 'consult', serviceId: 'general-consult', date: today, time: '09:30', purpose: 'General consultation', status: 'Confirmed', createdAt: new Date().toISOString() },
    { id: 'apt-1003', patientId: 'patient-3', patient: 'Avery Mendoza', email: 'avery@demo.queueease', departmentId: 'pharmacy', serviceId: 'prescription', date: today, time: '10:00', purpose: 'Prescription pickup', status: 'Confirmed', createdAt: new Date().toISOString() },
    { id: 'apt-1004', patientId: 'patient-4', patient: 'Casey Tan', email: 'casey@demo.queueease', departmentId: 'radio', serviceId: 'xray', date: today, time: '10:30', purpose: 'X-ray', status: 'Confirmed', createdAt: new Date().toISOString() },
    { id: 'apt-1005', patientId: 'patient-demo', patient: 'Maya Santos', email: 'patient@demo.queueease', departmentId: 'consult', serviceId: 'follow-up', date: addDays(today, 2), time: '11:00', purpose: 'Follow-up visit', status: 'Pending', createdAt: new Date().toISOString() },
    { id: 'apt-1006', patientId: 'patient-5', patient: 'Riley Dela Cruz', email: 'riley@demo.queueease', departmentId: 'lab', serviceId: 'urine', date: today, time: '10:15', purpose: 'Urinalysis', status: 'Confirmed', createdAt: new Date().toISOString() },
    { id: 'apt-1007', patientId: 'patient-6', patient: 'Jamie Flores', email: 'jamie@demo.queueease', departmentId: 'consult', serviceId: 'general-consult', date: addDays(today, 3), time: '13:00', purpose: 'General consultation', status: 'Confirmed', createdAt: new Date().toISOString() },
    { id: 'apt-1008', patientId: 'patient-2', patient: 'Noah Garcia', email: 'noah@demo.queueease', departmentId: 'lab', serviceId: 'urine', date: today, time: '11:00', purpose: 'Urinalysis', status: 'Confirmed', createdAt: new Date().toISOString() },
  ]
  const queues = [
    { id: 'q-lab-1', appointmentId: 'apt-1001', patientId: 'patient-demo', patient: 'Maya Santos', departmentId: 'lab', number: 'LAB-001', order: 1, status: 'Serving', createdAt: new Date().toISOString(), calledAt: new Date().toISOString(), history: [{ action: 'Checked in', at: new Date().toISOString() }, { action: 'Called', at: new Date().toISOString() }] },
    { id: 'q-lab-2', appointmentId: 'apt-1006', patientId: 'patient-5', patient: 'Riley Dela Cruz', departmentId: 'lab', number: 'LAB-002', order: 2, status: 'Waiting', createdAt: new Date().toISOString(), history: [{ action: 'Checked in', at: new Date().toISOString() }] },
    { id: 'q-con-1', appointmentId: 'apt-1002', patientId: 'patient-2', patient: 'Noah Garcia', departmentId: 'consult', number: 'CON-001', order: 1, status: 'Waiting', createdAt: new Date().toISOString(), history: [{ action: 'Checked in', at: new Date().toISOString() }] },
    { id: 'q-con-2', patientId: 'walkin-demo', patient: 'Demo walk-in', departmentId: 'consult', number: 'CON-002', order: 2, status: 'Skipped', createdAt: new Date().toISOString(), history: [{ action: 'Checked in', at: new Date().toISOString() }, { action: 'Skipped', at: new Date().toISOString() }] },
    { id: 'q-con-3', patientId: 'patient-6', patient: 'Jamie Flores', departmentId: 'consult', number: 'CON-003', order: 3, status: 'Completed', createdAt: new Date().toISOString(), history: [{ action: 'Checked in', at: new Date().toISOString() }, { action: 'Completed', at: new Date().toISOString() }] },
    { id: 'q-con-4', patientId: 'patient-7', patient: 'Morgan Lee', departmentId: 'consult', number: 'CON-004', order: 4, status: 'No-show', createdAt: new Date().toISOString(), history: [{ action: 'Checked in', at: new Date().toISOString() }, { action: 'Called', at: new Date().toISOString() }, { action: 'Marked no-show', at: new Date().toISOString() }] },
    { id: 'q-pharmacy-1', appointmentId: 'apt-1003', patientId: 'patient-3', patient: 'Avery Mendoza', departmentId: 'pharmacy', number: 'PHA-001', order: 1, status: 'Waiting', createdAt: new Date().toISOString(), history: [{ action: 'Checked in', at: new Date().toISOString() }] },
    { id: 'q-radio-1', appointmentId: 'apt-1004', patientId: 'patient-4', patient: 'Casey Tan', departmentId: 'radio', number: 'RAD-001', order: 1, status: 'Waiting', createdAt: new Date().toISOString(), history: [{ action: 'Checked in', at: new Date().toISOString() }] },
  ]
  const closedMonthDate = (() => {
    const value = new Date(`${today.slice(0, 7)}-01T00:00:00Z`)
    value.setUTCMonth(value.getUTCMonth() + 2)
    return value.toISOString().slice(0, 10)
  })()
  const schedules = [...Array.from({ length: 10 }, (_, offset) => departments.flatMap((department) => [
    { id: `${department.id}-${addDays(today, offset)}-0900`, departmentId: department.id, date: addDays(today, offset), time: '09:00', capacity: department.id === 'lab' && offset === 0 ? 1 : 8, published: offset < 7, enabled: true },
    { id: `${department.id}-${addDays(today, offset)}-1100`, departmentId: department.id, date: addDays(today, offset), time: '11:00', capacity: 8, published: offset < 7, enabled: true },
    { id: `${department.id}-${addDays(today, offset)}-1400`, departmentId: department.id, date: addDays(today, offset), time: '14:00', capacity: 6, published: offset < 7, enabled: offset !== 5 },
  ])).flat(), ...departments.map((department) => ({ id: `${department.id}-${closedMonthDate}-closed`, departmentId: department.id, date: closedMonthDate, time: '09:00', capacity: 8, published: true, enabled: true }))]
  return {
    version: 2,
    seedDate: today,
    departments,
    services,
    staff,
    patients: [
      { id: 'patient-demo', name: 'Maya Santos', email: 'patient@demo.queueease', phone: '+63 917 555 0101' },
      { id: 'patient-2', name: 'Noah Garcia', email: 'noah@demo.queueease', phone: '+63 917 555 0102' },
      { id: 'patient-3', name: 'Avery Mendoza', email: 'avery@demo.queueease', phone: '+63 917 555 0103' },
      { id: 'patient-4', name: 'Casey Tan', email: 'casey@demo.queueease', phone: '+63 917 555 0104' },
      { id: 'patient-5', name: 'Riley Dela Cruz', email: 'riley@demo.queueease', phone: '+63 917 555 0105' },
      { id: 'patient-6', name: 'Jamie Flores', email: 'jamie@demo.queueease', phone: '+63 917 555 0106' },
      { id: 'patient-7', name: 'Morgan Lee', email: 'morgan@demo.queueease', phone: '+63 917 555 0107' },
    ],
    appointments,
    queues,
    schedules,
    bookingPeriods: Array.from({ length: 3 }, (_, i) => {
      const value = new Date(`${today.slice(0, 7)}-01T00:00:00Z`)
      value.setUTCMonth(value.getUTCMonth() + i)
      return { month: value.toISOString().slice(0, 7), published: i < 2, open: i < 2 }
    }),
    notifications: [
      { id: 'note-1', patientId: 'patient-demo', title: 'Appointment confirmed', message: `Your Laboratory visit is confirmed for today at 9:00 AM.`, at: new Date().toISOString(), read: false },
      { id: 'note-2', patientId: 'patient-demo', title: 'Queue update', message: 'You have checked in. Your number is LAB-001.', at: new Date().toISOString(), read: false },
      { id: 'note-3', patientId: 'patient-demo', title: 'Reminder', message: 'Please arrive 15 minutes before your appointment.', at: new Date().toISOString(), read: true },
    ],
    activity: [{ id: 'act-1', actor: 'Demo Staff', action: 'Called LAB-001', at: new Date().toISOString(), departmentId: 'lab' }],
    announcements: [{ id: 'ann-1', title: 'Welcome to QueueEase', message: 'Please keep your queue number visible and listen for your department call.', active: true }],
    settings: { hospitalName: 'QueueEase Demo Hospital', timezone: 'Asia/Manila' },
    sequence: { appointment: 1008 },
  }
}

export const DEMO_ACCOUNTS = [
  { role: 'patient', name: 'Maya Santos', email: 'patient@demo.queueease', id: 'patient-demo' },
  { role: 'staff', name: 'Jordan Reyes', email: 'lab.staff@demo.queueease', id: 'staff-lab', departmentId: 'lab' },
  { role: 'staff', name: 'Alex Rivera', email: 'consult.staff@demo.queueease', id: 'staff-consult', departmentId: 'consult' },
  { role: 'staff', name: 'Sam Cruz', email: 'pharmacy.staff@demo.queueease', id: 'staff-pharmacy', departmentId: 'pharmacy' },
  { role: 'staff', name: 'Taylor Lim', email: 'radiology.staff@demo.queueease', id: 'staff-radio', departmentId: 'radio' },
  { role: 'admin', name: 'QueueEase Administrator', email: 'admin@demo.queueease', id: 'admin-demo' },
]

export const DEMO_STORAGE_KEY = 'queueease.frontend-demo.v2'
