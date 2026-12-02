// Cadres d'appareils dessinés en CSS, autour des captures réelles de SenIci.

export function Monitor({ src, alt, lazy = false, className = '' }) {
  return (
    <div className={`monitor ${className}`}>
      <div className="monitor-screen">
        <img src={src} alt={alt} width="1440" height="900" loading={lazy ? 'lazy' : undefined} />
      </div>
      <div className="monitor-neck" />
      <div className="monitor-foot" />
    </div>
  )
}

export function Phone({ src, alt, lazy = false, className = '' }) {
  return (
    <div className={`phone ${className}`}>
      <div className="phone-screen">
        <img src={src} alt={alt} width="540" height="1110" loading={lazy ? 'lazy' : undefined} />
      </div>
    </div>
  )
}

export function Browser({ src, alt, url }) {
  return (
    <div className="browser">
      <div className="browser-bar">
        <i /><i /><i />
        <span>{url}</span>
      </div>
      <img src={src} alt={alt} width="1280" height="620" loading="lazy" />
    </div>
  )
}
