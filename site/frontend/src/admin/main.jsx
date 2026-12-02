import { StrictMode, useCallback, useEffect, useState } from 'react'
import { createRoot } from 'react-dom/client'
import { api } from './api.js'
import Dashboard from './Dashboard.jsx'
import Login from './Login.jsx'
import './admin.css'

function App() {
  const [auth, setAuth] = useState(null) // null = vérification en cours

  useEffect(() => {
    api.me().then(setAuth).catch(() => setAuth({ authenticated: false }))
  }, [])

  const expired = useCallback(() => setAuth({ authenticated: false }), [])
  const logout = useCallback(async () => {
    await api.logout().catch(() => {})
    setAuth({ authenticated: false })
  }, [])

  if (auth === null) return null
  if (!auth.authenticated) return <Login onLogged={setAuth} />
  return <Dashboard user={auth.user} onLogout={logout} onExpired={expired} />
}

createRoot(document.getElementById('root')).render(
  <StrictMode>
    <App />
  </StrictMode>,
)
