import { useEffect, useState } from 'react'
import { Browser, Monitor, Phone } from './Devices.jsx'
import { AndroidIcon, WindowsIcon } from './icons.jsx'

const PLATFORMS = {
  windows: { label: 'Windows', Icon: WindowsIcon, kind: 'Installateur .exe',
    note: "Windows 10 et 11, 64 bits. Le serveur démarre tout seul avec l'application." },
  android: { label: 'Android', Icon: AndroidIcon, kind: 'Application .apk',
    note: "Android 7 et plus. À l'installation, autorisez « Installer des applications inconnues »." },
}

const STEPS = [
  ['Ouvrez SenIci sur le PC', "Un QR code s'affiche."],
  ['Scannez-le avec le téléphone', 'Les deux appareils sont reliés, sur le même WiFi.'],
  ['Envoyez dans les deux sens', 'Plusieurs fichiers à la fois, sans limite de taille.'],
]

const PERKS = [
  ['Zéro donnée mobile', "Le transfert passe par le WiFi local, ou le point d'accès d'un téléphone."],
  ['Privé', 'Vos fichiers ne quittent jamais votre réseau. Aucun compte, aucun cloud.'],
  ['Rapide', 'La vitesse de votre WiFi, sans limite de taille de fichier.'],
  ['Entre téléphones', 'Un téléphone partage, les autres scannent : idéal en classe.'],
]

function fmtSize(b) {
  return b >= 1048576 ? `${(b / 1048576).toFixed(1).replace('.', ',')} Mo` : `${Math.round(b / 1024)} Ko`
}

/** Version proposée de chaque plateforme (gérée dans le backoffice). */
function useReleases() {
  const [releases, setReleases] = useState(undefined) // undefined = chargement
  useEffect(() => {
    fetch('/api/releases')
      .then((r) => (r.ok ? r.json() : {}))
      .then(setReleases)
      .catch(() => setReleases({}))
  }, [])
  return releases
}

function DownloadButton({ platform, releases, ghost = false, children }) {
  const off = releases !== undefined && !releases?.[platform]
  const { Icon } = PLATFORMS[platform]
  return (
    <a
      className={`btn${ghost ? ' btn-ghost' : ''}${off ? ' is-off' : ''}`}
      href={off ? undefined : `/download/${platform}`}
      aria-disabled={off || undefined}
    >
      <Icon />
      {children}
    </a>
  )
}

export default function App() {
  const releases = useReleases()

  return (
    <>
      <header className="top">
        <div className="wrap top-in">
          <a className="brand" href="/"><img src="/img/logo.png" alt="" width="30" height="30" />SenIci</a>
          <a className="btn btn-sm" href="#telecharger">Télécharger</a>
        </div>
      </header>

      <main>
        <section className="hero wrap">
          <div className="hero-text">
            <p className="kicker">Transfert de fichiers sans fil</p>
            <h1>Du PC au téléphone.<br />Sans câble. Sans internet.</h1>
            <p className="lead">
              SenIci envoie vos photos, documents et vidéos entre votre ordinateur et vos téléphones par le WiFi
              local. Rien ne passe par le cloud, rien ne consomme vos données mobiles.
            </p>
            <div className="cta">
              <DownloadButton platform="windows" releases={releases}>Windows</DownloadButton>
              <DownloadButton platform="android" releases={releases} ghost>Android</DownloadButton>
            </div>
            <p className="fine">Gratuit · Windows 10 et 11 · Android 7 et plus</p>
          </div>
          <div className="hero-devices" aria-hidden="true">
            <Monitor src="/img/app-pc.webp" alt="" />
            <Phone src="/img/app-mobile.webp" alt="" className="phone-hero" />
          </div>
        </section>

        <section className="steps wrap" aria-labelledby="t-steps">
          <h2 id="t-steps">Trois gestes, c'est tout.</h2>
          <ol>
            {STEPS.map(([title, text], i) => (
              <li key={title}>
                <span>{i + 1}</span>
                <div><b>{title}</b><p>{text}</p></div>
              </li>
            ))}
          </ol>
        </section>

        <section className="show wrap">
          <article className="show-row">
            <div className="show-text">
              <p className="kicker">Sur le PC</p>
              <h2>Glissez, c'est envoyé.</h2>
              <p>
                Déposez vos fichiers ou dossiers dans l'application Windows : ils arrivent sur le téléphone. Tout ce
                qui a été échangé reste au même endroit, prêt à être ouvert ou téléchargé.
              </p>
            </div>
            <Monitor
              src="/img/app-pc-fichiers.webp"
              alt="Application SenIci pour Windows : liste des fichiers échangés entre le PC et le téléphone"
              lazy
            />
          </article>

          <article className="show-row reverse">
            <div className="show-text">
              <p className="kicker">Dans le navigateur</p>
              <h2>Pas d'application ? Pas de problème.</h2>
              <p>
                Le QR code ouvre aussi une page web sur n'importe quel téléphone : on récupère les fichiers du PC et
                on envoie les siens, sans rien installer.
              </p>
            </div>
            <Browser
              src="/img/app-web.webp"
              alt="Page web SenIci : fichiers partagés par le PC et envoi vers le PC"
              url="192.168.1.24:8443/app"
            />
          </article>

          <article className="show-row">
            <div className="show-text">
              <p className="kicker">Sur Android</p>
              <h2>Tout votre téléphone, à portée.</h2>
              <p>
                Reçus, envoyés, aperçu des documents, accès à la mémoire et à la carte SD. Et entre téléphones : un
                seul QR code suffit pour partager un cours avec toute une classe.
              </p>
            </div>
            <Phone src="/img/app-mobile.webp" alt="Application SenIci pour Android connectée au PC" lazy />
          </article>
        </section>

        <section className="perks wrap" aria-label="Points forts">
          {PERKS.map(([title, text]) => (
            <div key={title}><b>{title}</b><p>{text}</p></div>
          ))}
        </section>

        <section className="dl wrap" id="telecharger" aria-labelledby="t-dl">
          <h2 id="t-dl">Télécharger SenIci</h2>
          <div className="dl-grid">
            {Object.entries(PLATFORMS).map(([key, p]) => {
              const rel = releases?.[key]
              const info = releases === undefined
                ? p.kind
                : rel ? `Version ${rel.version} · ${fmtSize(rel.size)}` : 'Bientôt disponible'
              return (
                <div className="dl-card" key={key}>
                  <div className="dl-head">
                    <p.Icon />
                    <div><b>{p.label}</b><span>{info}</span></div>
                  </div>
                  <DownloadButton platform={key} releases={releases}>Télécharger pour {p.label}</DownloadButton>
                  <p className="fine">{p.note}</p>
                </div>
              )
            })}
          </div>
        </section>
      </main>

      <footer className="foot wrap">
        <span>SenIci · transfert local, sans cloud</span>
        <span>© {new Date().getFullYear()}</span>
      </footer>
    </>
  )
}
