// Appels à l'API Python du backoffice.
// L'en-tête X-SenIci est exigé par l'API sur toute requête qui modifie quelque
// chose : un autre site ne peut pas l'ajouter (protection CSRF).

export class ApiError extends Error {
  constructor(message, status) {
    super(message)
    this.status = status
  }
}

async function request(method, url, body) {
  const headers = { 'X-SenIci': '1', Accept: 'application/json' }
  if (body !== undefined) headers['Content-Type'] = 'application/json'
  let res
  try {
    res = await fetch(url, {
      method,
      headers,
      credentials: 'same-origin',
      body: body === undefined ? undefined : JSON.stringify(body),
    })
  } catch {
    throw new ApiError('Serveur injoignable.', 0)
  }
  const data = await res.json().catch(() => ({}))
  if (!res.ok) throw new ApiError(data.error || `Erreur ${res.status}`, res.status)
  return data
}

export const api = {
  me: () => request('GET', '/api/auth/me'),
  login: (username, password) => request('POST', '/api/auth/login', { username, password }),
  logout: () => request('POST', '/api/auth/logout'),
  releases: () => request('GET', '/api/admin/releases'),
  makeCurrent: (id) => request('POST', `/api/admin/releases/${id}/current`),
  remove: (id) => request('DELETE', `/api/admin/releases/${id}`),

  /** Envoi d'un .apk / .exe avec progression (fetch ne la fournit pas). */
  upload(form, onProgress) {
    return new Promise((resolve, reject) => {
      const xhr = new XMLHttpRequest()
      xhr.open('POST', '/api/admin/releases')
      xhr.setRequestHeader('X-SenIci', '1')
      xhr.setRequestHeader('Accept', 'application/json')
      xhr.upload.onprogress = (e) => e.lengthComputable && onProgress(e.loaded / e.total)
      xhr.onload = () => {
        let data = {}
        try { data = JSON.parse(xhr.responseText) } catch { /* réponse non JSON */ }
        if (xhr.status >= 200 && xhr.status < 300) resolve(data)
        else reject(new ApiError(data.error || (xhr.status === 413 ? 'Fichier trop volumineux.' : `Erreur ${xhr.status}`), xhr.status))
      }
      xhr.onerror = () => reject(new ApiError('Connexion interrompue.', 0))
      xhr.send(form)
    })
  },
}
