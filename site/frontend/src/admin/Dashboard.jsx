import { useCallback, useEffect, useRef, useState } from 'react'
import { api } from './api.js'
import { Brand } from './Login.jsx'

const VERSION_PATTERN = '[0-9A-Za-z][0-9A-Za-z.+_\\-]{0,39}'

function fmtSize(n) {
  return n >= 1048576 ? `${(n / 1048576).toFixed(1).replace('.', ',')} Mo` : `${Math.max(1, Math.round(n / 1024))} Ko`
}
function fmtDate(iso) {
  const d = new Date(iso)
  return Number.isNaN(d.getTime()) ? iso : d.toLocaleString('fr-FR', { dateStyle: 'short', timeStyle: 'short' })
}

export default function Dashboard({ user, onLogout, onExpired }) {
  const [data, setData] = useState(null)
  const [notice, setNotice] = useState(null) // { kind: 'ok' | 'error', text }

  const guard = useCallback(async (fn) => {
    try {
      return await fn()
    } catch (err) {
      if (err.status === 401) onExpired()
      else setNotice({ kind: 'error', text: err.message })
      return undefined
    }
  }, [onExpired])

  const load = useCallback(() => guard(async () => setData(await api.releases())), [guard])
  useEffect(() => { load() }, [load])

  async function act(fn) {
    const res = await guard(fn)
    if (res?.message) setNotice({ kind: 'ok', text: res.message })
    await load()
  }

  return (
    <>
      <header className="top">
        <div className="wrap top-in">
          <Brand />
          <div className="top-right">
            <span className="muted small">{user}</span>
            <button className="btn btn-ghost btn-sm" type="button" onClick={onLogout}>Déconnexion</button>
          </div>
        </div>
      </header>

      <main className="wrap">
        {notice && (
          <p className={`alert alert-${notice.kind}`} role="status">
            {notice.text}
            <button type="button" className="alert-close" aria-label="Fermer" onClick={() => setNotice(null)}>×</button>
          </p>
        )}
        {!data ? (
          <p className="muted">Chargement…</p>
        ) : (
          <div className="grid">
            {Object.entries(data.platforms).map(([key, p]) => (
              <PlatformCard
                key={key}
                platform={key}
                info={p}
                releases={data.releases.filter((r) => r.platform === key)}
                onAction={act}
                onError={(text) => setNotice({ kind: 'error', text })}
              />
            ))}
          </div>
        )}
      </main>
    </>
  )
}

function PlatformCard({ platform, info, releases, onAction, onError }) {
  const cur = releases.find((r) => r.current)
  const total = releases.reduce((n, r) => n + r.downloads, 0)
  const [file, setFile] = useState(null)
  const [version, setVersion] = useState('')
  const [makeCurrent, setMakeCurrent] = useState(true)
  const [progress, setProgress] = useState(null)
  const fileInput = useRef(null)

  async function submit(e) {
    e.preventDefault()
    if (!file) return
    if (!file.name.toLowerCase().endsWith(info.ext)) {
      onError(`Pour ${info.label}, choisissez un fichier ${info.ext}.`)
      return
    }
    const form = new FormData()
    form.append('platform', platform)
    form.append('version', version.trim())
    if (makeCurrent) form.append('current', '1')
    form.append('file', file)
    setProgress(0)
    await onAction(() => api.upload(form, setProgress))
    setProgress(null)
    setFile(null)
    setVersion('')
    if (fileInput.current) fileInput.current.value = ''
  }

  return (
    <section className="card" aria-labelledby={`t-${platform}`}>
      <div className="card-head">
        <h2 id={`t-${platform}`}>{info.label} <small>{info.ext}</small></h2>
        <span className="muted">{total} téléchargement{total > 1 ? 's' : ''}</span>
      </div>

      <div className="current">
        {cur ? (
          <>
            <span className="badge badge-ok">Sur le site</span>
            <b>Version {cur.version}</b>
            <span className="muted">{fmtSize(cur.size)} · {fmtDate(cur.date)} · {cur.downloads} téléch.</span>
          </>
        ) : (
          <>
            <span className="badge">Aucune</span>
            <span className="muted">Le bouton {info.label} du site est désactivé.</span>
          </>
        )}
      </div>

      <form className="upload" onSubmit={submit}>
        <label className="file">
          <input ref={fileInput} type="file" accept={info.ext} required onChange={(e) => setFile(e.target.files[0] || null)} />
          <span>{file ? `${file.name} · ${fmtSize(file.size)}` : `Choisir un fichier ${info.ext}`}</span>
        </label>
        <div className="row">
          <label className="grow">Version
            <input value={version} onChange={(e) => setVersion(e.target.value)} placeholder="ex. 1.0.2" required pattern={VERSION_PATTERN} />
          </label>
          <label className="check">
            <input type="checkbox" checked={makeCurrent} onChange={(e) => setMakeCurrent(e.target.checked)} /> Proposer sur le site
          </label>
        </div>
        {progress !== null && (
          <div className="progress" role="progressbar" aria-valuenow={Math.round(progress * 100)} aria-valuemin="0" aria-valuemax="100">
            <div style={{ width: `${progress * 100}%` }} />
          </div>
        )}
        <button className="btn" type="submit" disabled={progress !== null}>
          {progress !== null ? `Envoi… ${Math.round(progress * 100)} %` : 'Envoyer'}
        </button>
      </form>

      {releases.length > 0 && (
        <table>
          <thead>
            <tr><th>Version</th><th>Ajoutée</th><th className="num">Téléch.</th><th /></tr>
          </thead>
          <tbody>
            {releases.map((r) => (
              <tr key={r.id}>
                <td>
                  <b>{r.version}</b>{r.current && <> <span className="badge badge-ok">site</span></>}
                  <div className="muted small">{fmtSize(r.size)} · {r.source}</div>
                </td>
                <td className="small">{fmtDate(r.date)}</td>
                <td className="num">{r.downloads}</td>
                <td className="actions">
                  <div>
                    {!r.current && (
                      <button className="btn btn-ghost btn-sm" type="button" onClick={() => onAction(() => api.makeCurrent(r.id))}>
                        Proposer
                      </button>
                    )}
                    <button
                      className="btn btn-danger btn-sm"
                      type="button"
                      aria-label={`Supprimer ${r.version}`}
                      onClick={() => {
                        const extra = r.current ? ' La version précédente sera proposée sur le site.' : ''
                        if (window.confirm(`Supprimer ${info.label} ${r.version} ?${extra}`)) onAction(() => api.remove(r.id))
                      }}
                    >
                      Supprimer
                    </button>
                  </div>
                </td>
              </tr>
            ))}
          </tbody>
        </table>
      )}
    </section>
  )
}
