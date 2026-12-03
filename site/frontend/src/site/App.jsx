import { useEffect, useState } from 'react'
import { Browser, Monitor, Phone } from './Devices.jsx'
import { AndroidIcon, HotspotIcon, WifiIcon, WindowsIcon } from './icons.jsx'

const PLATFORMS = {
  windows: { label: 'Windows', Icon: WindowsIcon, kind: 'Installateur .exe',
    note: "Windows 10 et 11, 64 bits. Le serveur démarre tout seul avec l'application." },
  android: { label: 'Android', Icon: AndroidIcon, kind: 'Application .apk',
    note: "Android 7 et plus. À l'installation, autorisez « Installer des applications inconnues »." },
}

const STEPS = [
  ['Connectez-les au même WiFi', "Le PC et le téléphone, sur le même réseau (ou sur le point d'accès d'un téléphone)."],
  ['Ouvrez SenIci et scannez', "Le PC affiche un QR code, le téléphone le scanne : ils sont reliés."],
  ['Envoyez dans les deux sens', 'Plusieurs fichiers à la fois, sans limite de taille.'],
]

/** Les deux façons de relier les appareils (rappelées en tête et au téléchargement). */
const NETWORK_CASES = [
  ['PC ↔ téléphone', "Le PC et le téléphone sont connectés au même WiFi : celui de la maison, de l'école ou du bureau."],
  ['Téléphone ↔ téléphones', 'Tous les téléphones sont connectés au même WiFi, ou au point d’accès du téléphone qui partage.'],
]

const GROUP_POINTS = [
  ['Un téléphone partage', "Il ouvre « Partager avec des téléphones » et affiche un QR code."],
  ['Les autres scannent', "Chaque téléphone scanne le même QR code, avec l'application ou simplement l'appareil photo."],
  ['Tout le monde reçoit', 'Chaque fichier envoyé arrive sur tous les téléphones connectés, même ceux qui arrivent en retard.'],
  ['Et ils répondent', 'Les participants peuvent aussi renvoyer des fichiers au téléphone qui partage.'],
]

const PERKS = [
  ['Zéro donnée mobile', "Le transfert passe par le WiFi local, ou le point d'accès d'un téléphone."],
  ['Privé', 'Vos fichiers ne quittent jamais votre réseau. Aucun compte, aucun cloud.'],
  ['Rapide', 'La vitesse de votre WiFi, sans limite de taille de fichier.'],
  ['À plusieurs', 'Un téléphone partage, toute la classe reçoit en même temps.'],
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

/** Schéma : un téléphone qui partage, relié à plusieurs téléphones. */
function GroupDiagram() {
  const guests = [[60, 60], [300, 60], [40, 250], [320, 250], [180, 330]]
  const phone = (x, y, w, h, host) => (
    <g key={`${x}-${y}`}>
      <rect x={x - w / 2} y={y - h / 2} width={w} height={h} rx={w / 6}
        className={host ? 'gd-host' : 'gd-guest'} />
      <rect x={x - w / 2 + 5} y={y - h / 2 + 8} width={w - 10} height={h - 16} rx={3} className="gd-screen" />
    </g>
  )
  return (
    <svg className="group-diagram" viewBox="0 0 360 380" role="img"
      aria-label="Un téléphone au centre envoie les fichiers à cinq téléphones autour de lui">
      {guests.map(([x, y]) => (
        <line key={`l${x}${y}`} x1="180" y1="175" x2={x} y2={y} className="gd-link" />
      ))}
      {guests.map(([x, y]) => phone(x, y, 40, 70, false))}
      {phone(180, 175, 64, 112, true)}
      <text x="180" y="250" className="gd-label">Partage</text>
    </svg>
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

        <section className="net wrap" aria-labelledby="t-net">
          <div className="net-head">
            <WifiIcon />
            <div>
              <h2 id="t-net">Une seule règle : le même WiFi.</h2>
              <p>
                SenIci n'utilise pas internet : les appareils se parlent directement sur le réseau local. Ils doivent
                donc <b>être connectés au même WiFi</b>, sinon ils ne se voient pas.
              </p>
            </div>
          </div>
          <div className="net-grid">
            {NETWORK_CASES.map(([title, text]) => (
              <div key={title}><b>{title}</b><p>{text}</p></div>
            ))}
            <div className="net-alt">
              <HotspotIcon />
              <div>
                <b>Pas de WiFi ?</b>
                <p>
                  Activez le <b>point d'accès</b> d'un téléphone (ou du PC Windows) et connectez l'autre appareil
                  dessus. Aucune donnée mobile n'est consommée par le transfert. L'application vous y guide.
                </p>
              </div>
            </div>
          </div>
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
                Reçus, envoyés, aperçu des documents, accès à la mémoire et à la carte SD, sans passer par le PC.
              </p>
            </div>
            <Phone src="/img/app-mobile.webp" alt="Application SenIci pour Android connectée au PC" lazy />
          </article>
        </section>

        <section className="group wrap" aria-labelledby="t-group">
          <div className="group-text">
            <p className="kicker">Partage à plusieurs</p>
            <h2 id="t-group">Un envoi, toute la classe.</h2>
            <p className="group-lead">
              Un seul téléphone envoie le même fichier à des dizaines de téléphones en même temps : un cours, une
              fiche d'exercices, les photos d'une sortie. Sans internet, sans groupe WhatsApp, sans câble.
            </p>
            <ol className="group-steps">
              {GROUP_POINTS.map(([title, text], i) => (
                <li key={title}>
                  <span>{i + 1}</span>
                  <div><b>{title}</b><p>{text}</p></div>
                </li>
              ))}
            </ol>
            <p className="group-note">
              <HotspotIcon />
              <span>
                En classe sans WiFi : le téléphone qui partage active son <b>point d'accès</b>, les élèves s'y
                connectent, puis scannent le QR code.
              </span>
            </p>
            <p className="fine">Idéal pour : enseignants et formateurs · réunions · familles et associations.</p>
          </div>
          <GroupDiagram />
        </section>

        <section className="perks wrap" aria-label="Points forts">
          {PERKS.map(([title, text]) => (
            <div key={title}><b>{title}</b><p>{text}</p></div>
          ))}
        </section>

        <section className="dl wrap" id="telecharger" aria-labelledby="t-dl">
          <h2 id="t-dl">Télécharger SenIci</h2>
          <p className="dl-reminder">
            <WifiIcon />
            <span>
              Rappel : pour échanger, les appareils doivent être <b>connectés au même WiFi</b> (ou au point d'accès
              de l'un d'eux).
            </span>
          </p>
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
