import DemoApp from './demo/DemoApp.jsx'
import LiveApp from './demo/LiveApp.jsx'

export default function ActiveApp() {
  return import.meta.env.VITE_QUEUEEASE_DATA_MODE === 'demo' ? <DemoApp /> : <LiveApp />
}
