import { useState } from 'react'
import { api } from './api.js'

export default function Login({ onLogged }) {
  const [username, setUsername] = useState('')
  const [password, setPassword] = useState('')
  const [error, setError] = useState('')
  const [busy, setBusy] = useState(false)

  async function submit(e) {
    e.preventDefault()
    setBusy(true)
    setError('')
    try {
      onLogged(await api.login(username, password))
    } catch (err) {
      setError(err.message)
      setPassword('')
    } finally {
      setBusy(false)
    }
  }

  return (
    <main className="login">
      <form className="card login-card" onSubmit={submit}>
        <Brand />
        {error && <p className="alert alert-error" role="alert">{error}</p>}
        <label>Identifiant
          <input value={username} onChange={(e) => setUsername(e.target.value)} autoComplete="username" required autoFocus />
        </label>
        <label>Mot de passe
          <input type="password" value={password} onChange={(e) => setPassword(e.target.value)} autoComplete="current-password" required />
        </label>
        <button className="btn" type="submit" disabled={busy}>{busy ? 'Connexion…' : 'Se connecter'}</button>
      </form>
    </main>
  )
}

export function Brand() {
  return (
    <div className="brand">
      <img src="/img/logo.png" alt="" width="34" height="34" />
      <div><b>SenIci</b><span>Backoffice</span></div>
    </div>
  )
}
