/* SenIci — page web ouverte par le QR code.
 * - Récupère le token dans ?token=, puis le garde pour la session de l'onglet.
 * - Recevoir : fichiers envoyés par le PC, aperçu, téléchargement, « Tout télécharger » (ZIP).
 * - Envoyer : sélection multiple, envoi un par un avec progression.
 * - Temps réel via Socket.IO (namespace /api/ws).
 */
(function () {
  'use strict';

  const $ = (id) => document.getElementById(id);
  const TOKEN_KEY = 'fts_token';

  // ---------- Stockage sûr ----------
  const store = {
    get(k) { try { return sessionStorage.getItem(k); } catch (_) { return null; } },
    set(k, v) { try { sessionStorage.setItem(k, v); } catch (_) {} },
    del(k) { try { sessionStorage.removeItem(k); } catch (_) {} },
  };

  // ---------- État ----------
  let token = null;
  let files = [];
  let socket = null;
  let expired = false;
  const queue = []; // { id, file, status: 'wait'|'run'|'ok'|'err', progress, error }
  let uploading = false;

  // ---------- Utilitaires ----------
  function fmtSize(n) {
    if (!n && n !== 0) return '';
    const u = ['o', 'Ko', 'Mo', 'Go'];
    let i = 0; let s = n;
    while (s >= 1024 && i < u.length - 1) { s /= 1024; i++; }
    return (i === 0 ? s : s.toFixed(s < 10 ? 1 : 0)).toString().replace('.', ',') + ' ' + u[i];
  }
  function fmtAgo(iso) {
    if (!iso) return '';
    const d = new Date(iso); const s = (Date.now() - d.getTime()) / 1000;
    if (s < 60) return "à l'instant";
    if (s < 3600) return 'il y a ' + Math.floor(s / 60) + ' min';
    if (s < 86400) return 'il y a ' + Math.floor(s / 3600) + ' h';
    return d.toLocaleDateString('fr-FR', { day: 'numeric', month: 'short' });
  }
  function ext(name) { const i = name.lastIndexOf('.'); return i > 0 ? name.slice(i + 1).toLowerCase() : ''; }
  function kind(f) {
    const m = (f.mime_type || '').toLowerCase(); const e = ext(f.name);
    if (m.startsWith('image/') || ['jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp', 'heic', 'svg'].includes(e)) return 'image';
    if (m.startsWith('video/') || ['mp4', 'mov', 'webm', 'mkv', 'avi', '3gp'].includes(e)) return 'video';
    if (m.startsWith('audio/') || ['mp3', 'wav', 'm4a', 'aac', 'ogg', 'flac', 'opus'].includes(e)) return 'audio';
    if (m === 'application/pdf' || e === 'pdf') return 'pdf';
    if (e === 'docx') return 'docx';
    if (m.startsWith('text/') || ['txt', 'md', 'csv', 'json', 'log', 'xml', 'html', 'css', 'js', 'py', 'dart', 'yaml', 'yml', 'ini'].includes(e)) return 'text';
    if (['zip', 'rar', '7z', 'tar', 'gz'].includes(e)) return 'zip';
    if (['doc', 'xls', 'xlsx', 'ppt', 'pptx', 'odt', 'ods', 'rtf'].includes(e)) return 'office';
    return 'other';
  }
  const ICON = { image: 'i-image', video: 'i-video', audio: 'i-music', pdf: 'i-doc', docx: 'i-doc', text: 'i-doc', office: 'i-doc', zip: 'i-zip', other: 'i-file' };
  const esc = (s) => String(s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const icon = (id, cls) => `<svg class="i ${cls || ''}"><use href="#${id}"/></svg>`;
  const url = (path, params) => {
    const q = new URLSearchParams(Object.assign({ token }, params || {}));
    return `${path}?${q}`;
  };
  const dlUrl = (f) => url('/api/download/' + encodeURIComponent(f.id));
  const viewUrl = (f) => url('/api/download/' + encodeURIComponent(f.id), { inline: '1' });

  function typeTile(f) {
    const k = kind(f);
    if (k === 'image') return `<span class="ftype"><img loading="lazy" alt="" src="${esc(viewUrl(f))}"></span>`;
    const e = ext(f.name).toUpperCase().slice(0, 4);
    return `<span class="ftype">${icon(ICON[k])}${e ? `<b>${esc(e)}</b>` : ''}</span>`;
  }

  let toastTimer = null;
  function toast(msg, isErr) {
    const t = $('toast'); t.textContent = msg; t.className = 'toast' + (isErr ? ' err' : ''); t.hidden = false;
    clearTimeout(toastTimer); toastTimer = setTimeout(() => { t.hidden = true; }, 3200);
  }

  function deviceName() {
    const ua = navigator.userAgent;
    const m = ua.match(/Android [\d.]+; ([^;)]+?)(?: Build|\))/);
    if (m && m[1] && m[1] !== 'K') return m[1].trim();
    if (/iPhone/.test(ua)) return 'iPhone';
    if (/iPad/.test(ua)) return 'iPad';
    if (/Android/.test(ua)) return 'Téléphone Android';
    return 'Navigateur web';
  }

  // ---------- Accès / session ----------
  function showGate(title, text) {
    $('app').hidden = true; $('gate').hidden = false;
    if (title) $('gate-title').textContent = title;
    if (text) $('gate-text').textContent = text;
  }
  function sessionExpired() {
    if (expired) return; expired = true;
    store.del(TOKEN_KEY);
    if (socket) { socket.close(); socket = null; }
    showGate('Session expirée', "La connexion avec l'ordinateur a été réinitialisée. Scannez à nouveau le QR code affiché sur le PC.");
  }

  async function api(path, opts) {
    const res = await fetch(path, Object.assign({}, opts, {
      headers: Object.assign({ Authorization: 'Bearer ' + token }, (opts && opts.headers) || {}),
    }));
    if (res.status === 401) { sessionExpired(); throw new Error('expired'); }
    if (!res.ok) {
      let d = ''; try { d = (await res.json()).detail; } catch (_) {}
      throw new Error(d || 'Erreur serveur (' + res.status + ')');
    }
    return res.json();
  }

  async function init() {
    const params = new URLSearchParams(location.search);
    const fromUrl = params.get('token');
    if (fromUrl) {
      store.set(TOKEN_KEY, fromUrl);
      history.replaceState(null, '', location.pathname);
    }
    token = fromUrl || store.get(TOKEN_KEY);
    if (!token) { showGate(); return; }

    try {
      const res = await fetch('/api/pair', {
        method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ token }),
      });
      if (res.status === 401) { sessionExpired(); return; }
      if (!res.ok) throw new Error();
      const data = await res.json();
      $('conn-label').textContent = data.host || 'Connecté';
    } catch (_) {
      showGate('Ordinateur injoignable', "Impossible de joindre le PC. Vérifiez que SenIci est ouvert sur l'ordinateur et que ce téléphone est sur le même WiFi.");
      return;
    }

    $('gate').hidden = true; $('app').hidden = false;
    showApkBanner();
    bindUi();
    await refresh();
    connectSocket();
  }

  // Bandeau « Télécharger l'application » : Android uniquement, si l'APK est fourni par le PC.
  async function showApkBanner() {
    if (!/Android/i.test(navigator.userAgent)) return;
    try {
      const r = await fetch('/api/apk');
      if (!r.ok) return;
      const d = await r.json();
      if (!d.available) return;
      $('apk-sub').textContent = `Android · ${fmtSize(d.size)}`;
      $('appbar').hidden = false;
      $('apk-dl').addEventListener('click', () => toast("Téléchargement lancé. Ouvrez le fichier pour installer SenIci."));
    } catch (_) {}
  }

  async function refresh() {
    try { const data = await api('/api/files'); files = data.files || []; render(); } catch (e) {
      if (e.message !== 'expired') toast(e.message, true);
    }
  }

  function connectSocket() {
    if (typeof io !== 'function') return;
    socket = io('/api/ws', { transports: ['websocket', 'polling'], auth: { token, device: deviceName(), kind: 'web' } });
    const conn = $('conn');
    socket.on('connect', () => { conn.className = 'badge ok'; });
    socket.on('disconnect', () => { conn.className = 'badge err'; });
    socket.on('files:updated', (m) => { files = ((m && m.data) || m || {}).files || []; render(); });
    socket.on('transfer:complete', (m) => {
      const f = (m && m.data) || m;
      if (f && f.direction === 'pc-to-mobile') toast('Nouveau fichier : ' + f.name);
    });
    socket.on('session:expired', sessionExpired);
  }

  // ---------- Rendu ----------
  function render() {
    const recv = files.filter((f) => f.direction === 'pc-to-mobile');
    const sent = files.filter((f) => f.direction === 'mobile-to-pc');
    const total = recv.reduce((a, f) => a + (f.size || 0), 0);

    $('recv-count').textContent = recv.length;
    $('recv-total').textContent = recv.length ? `${recv.length} fichier${recv.length > 1 ? 's' : ''} · ${fmtSize(total)}` : '';
    $('recv-empty').hidden = recv.length > 0;
    $('recv-list').innerHTML = recv.map((f) => `
      <div class="file tap" data-id="${esc(f.id)}">
        ${typeTile(f)}
        <div class="fmeta"><div class="fname">${esc(f.name)}</div><div class="fsub">${fmtSize(f.size)} · ${fmtAgo(f.uploaded_at)}</div></div>
        <div class="factions">
          <a class="icon-btn" href="${esc(dlUrl(f))}" download="${esc(f.name)}" aria-label="Télécharger" data-stop>${icon('i-download')}</a>
        </div>
      </div>`).join('');

    // Bouton « Tout télécharger »
    const allHref = url('/api/download-all', { direction: 'pc-to-mobile' });
    const onRecv = $('tab-recv').getAttribute('aria-selected') === 'true';
    $('actionbar').hidden = !(recv.length > 0 && onRecv);
    if (recv.length === 1) {
      $('dl-all').href = dlUrl(recv[0]); $('dl-all').setAttribute('download', recv[0].name);
      $('dl-all-label').textContent = 'Télécharger · ' + fmtSize(total);
    } else {
      $('dl-all').href = allHref; $('dl-all').setAttribute('download', 'FTS_fichiers.zip');
      $('dl-all-label').textContent = `Tout télécharger · ZIP ${fmtSize(total)}`;
    }
    $('dl-all-wide').hidden = recv.length < 2;
    $('dl-all-wide').href = allHref;

    $('sent-card').hidden = sent.length === 0;
    $('sent-total').textContent = sent.length ? `${sent.length} · ${fmtSize(sent.reduce((a, f) => a + f.size, 0))}` : '';
    $('sent-list').innerHTML = sent.map((f) => `
      <div class="file tap" data-id="${esc(f.id)}">
        ${typeTile(f)}
        <div class="fmeta"><div class="fname">${esc(f.name)}</div><div class="fsub ok">${icon('i-check', 'sm')}Envoyé · ${fmtSize(f.size)}</div></div>
      </div>`).join('');

    renderQueue();
  }

  function renderQueue() {
    const active = queue.filter((q) => q.status !== 'ok');
    $('queue-card').hidden = active.length === 0;
    const done = queue.filter((q) => q.status === 'ok').length;
    $('queue-title').textContent = uploading ? `Envoi en cours · ${done + 1} sur ${queue.length}` : 'Envoi';
    const tot = queue.reduce((a, q) => a + q.file.size, 0);
    const sentBytes = queue.reduce((a, q) => a + (q.status === 'ok' ? q.file.size : q.file.size * (q.progress || 0)), 0);
    $('queue-bytes').textContent = `${fmtSize(sentBytes)} / ${fmtSize(tot)}`;
    $('queue').innerHTML = active.map((q) => {
      const f = { name: q.file.name, mime_type: q.file.type, size: q.file.size };
      let sub;
      if (q.status === 'run') sub = `<div class="progress"><i style="width:${Math.round(q.progress * 100)}%"></i></div>`;
      else if (q.status === 'err') sub = `<div class="fsub err">${esc(q.error || "Échec de l'envoi")}</div>`;
      else sub = `<div class="fsub">En attente · ${fmtSize(q.file.size)}</div>`;
      const right = q.status === 'run'
        ? `<span class="pct">${Math.round(q.progress * 100)} %</span>`
        : q.status === 'err'
          ? `<button class="btn btn-secondary btn-sm" data-retry="${q.id}">Réessayer</button>`
          : `<button class="icon-btn" data-cancel="${q.id}" aria-label="Retirer">${icon('i-x')}</button>`;
      return `<div class="file"><span class="ftype">${icon(ICON[kind(f)])}</span><div class="fmeta"><div class="fname">${esc(q.file.name)}</div>${sub}</div>${right}</div>`;
    }).join('');
  }

  // ---------- Envoi ----------
  let qid = 0;
  function enqueue(list) {
    for (const file of list) queue.push({ id: ++qid, file, status: 'wait', progress: 0 });
    renderQueue(); pump();
  }
  // Retire de la file les envois terminés quand plus rien n'est en cours.
  function pruneQueue() {
    if (queue.every((q) => q.status === 'ok')) queue.length = 0;
  }

  function pump() {
    if (uploading) return;
    const next = queue.find((q) => q.status === 'wait');
    if (!next) { pruneQueue(); renderQueue(); return; }
    uploading = true; next.status = 'run'; next.progress = 0; renderQueue();

    const form = new FormData();
    form.append('direction', 'mobile-to-pc');
    form.append('source', deviceName());
    form.append('file', next.file, next.file.name);
    const xhr = new XMLHttpRequest();
    xhr.open('POST', '/api/upload');
    xhr.setRequestHeader('Authorization', 'Bearer ' + token);
    xhr.upload.onprogress = (e) => { if (e.lengthComputable) { next.progress = e.loaded / e.total; renderQueue(); } };
    xhr.onload = () => {
      uploading = false;
      if (xhr.status === 401) { sessionExpired(); return; }
      if (xhr.status >= 200 && xhr.status < 300) { next.status = 'ok'; }
      else { next.status = 'err'; try { next.error = JSON.parse(xhr.responseText).detail; } catch (_) {} }
      pump();
    };
    xhr.onerror = () => { uploading = false; next.status = 'err'; next.error = 'Connexion perdue avec le PC'; pump(); };
    xhr.send(form);
  }

  // ---------- Aperçu ----------
  const CDN = {
    pdf: 'https://cdnjs.cloudflare.com/ajax/libs/pdf.js/3.11.174/pdf.min.js',
    pdfWorker: 'https://cdnjs.cloudflare.com/ajax/libs/pdf.js/3.11.174/pdf.worker.min.js',
    mammoth: 'https://cdnjs.cloudflare.com/ajax/libs/mammoth/1.6.0/mammoth.browser.min.js',
  };
  const loaded = {};
  function loadScript(src) {
    if (!loaded[src]) {
      loaded[src] = new Promise((ok, ko) => {
        const s = document.createElement('script'); s.src = src; s.onload = ok; s.onerror = ko; document.head.appendChild(s);
      });
    }
    return loaded[src];
  }
  const loading = () => '<div class="pv-msg"><div class="spinner"></div>Chargement de l\'aperçu…</div>';
  const noPreview = (msg) => `<div class="pv-msg">${icon('i-file', 'lg')}<b>Aperçu indisponible</b><span class="muted">${esc(msg)}</span></div>`;

  async function openPreview(f) {
    const k = kind(f);
    $('pv-type').innerHTML = icon(ICON[k]);
    $('pv-name').textContent = f.name;
    $('pv-sub').textContent = `${fmtSize(f.size)} · ${fmtAgo(f.uploaded_at)}`;
    $('pv-dl').href = dlUrl(f); $('pv-dl').setAttribute('download', f.name);
    const body = $('pv-body');
    $('sheet').hidden = false; document.body.style.overflow = 'hidden';

    const src = viewUrl(f);
    try {
      if (k === 'image') body.innerHTML = `<img alt="${esc(f.name)}" src="${esc(src)}">`;
      else if (k === 'video') body.innerHTML = `<video controls playsinline preload="metadata" src="${esc(src)}"></video>`;
      else if (k === 'audio') body.innerHTML = `<audio controls preload="metadata" src="${esc(src)}"></audio>`;
      else if (k === 'text') {
        body.innerHTML = loading();
        const r = await fetch(src); let t = await r.text();
        if (t.length > 200000) t = t.slice(0, 200000) + '\n\n… (aperçu tronqué)';
        body.innerHTML = '<pre></pre>'; body.firstChild.textContent = t;
      } else if (k === 'pdf') {
        body.innerHTML = loading();
        await loadScript(CDN.pdf);
        window.pdfjsLib.GlobalWorkerOptions.workerSrc = CDN.pdfWorker;
        const pdf = await window.pdfjsLib.getDocument(src).promise;
        const wrap = document.createElement('div'); wrap.className = 'pages';
        body.innerHTML = ''; body.appendChild(wrap);
        const max = Math.min(pdf.numPages, 30);
        for (let p = 1; p <= max; p++) {
          if ($('sheet').hidden) return;
          const page = await pdf.getPage(p);
          const w = Math.min(body.clientWidth - 24, 900);
          const base = page.getViewport({ scale: 1 });
          const vp = page.getViewport({ scale: (w / base.width) * (window.devicePixelRatio || 1) });
          const c = document.createElement('canvas'); c.width = vp.width; c.height = vp.height; c.style.width = w + 'px';
          wrap.appendChild(c);
          await page.render({ canvasContext: c.getContext('2d'), viewport: vp }).promise;
        }
        if (pdf.numPages > max) wrap.insertAdjacentHTML('beforeend', `<p class="muted">Aperçu limité aux ${max} premières pages.</p>`);
        $('pv-sub').textContent += ` · ${pdf.numPages} page${pdf.numPages > 1 ? 's' : ''}`;
      } else if (k === 'docx') {
        body.innerHTML = loading();
        await loadScript(CDN.mammoth);
        const buf = await (await fetch(src)).arrayBuffer();
        const res = await window.mammoth.convertToHtml({ arrayBuffer: buf });
        body.innerHTML = '<div class="doc"></div>';
        body.firstChild.innerHTML = res.value; // HTML produit par mammoth (pas de script)
        body.firstChild.querySelectorAll('script,iframe,object').forEach((n) => n.remove());
      } else if (k === 'office') {
        body.innerHTML = noPreview('Téléchargez le fichier pour l\'ouvrir avec Word, Excel ou PowerPoint.');
      } else {
        body.innerHTML = noPreview('Ce type de fichier ne peut pas être affiché. Téléchargez-le pour l\'ouvrir.');
      }
    } catch (_) {
      body.innerHTML = noPreview("L'aperçu n'a pas pu être chargé. Téléchargez le fichier pour l'ouvrir.");
    }
  }
  function closePreview() {
    $('sheet').hidden = true; document.body.style.overflow = '';
    $('pv-body').innerHTML = ''; // stoppe vidéo / audio
  }

  // ---------- Événements ----------
  function selectTab(view) {
    $('tab-recv').setAttribute('aria-selected', view === 'recv');
    $('tab-send').setAttribute('aria-selected', view === 'send');
    $('view-recv').classList.toggle('on', view === 'recv');
    $('view-send').classList.toggle('on', view === 'send');
    render();
    window.scrollTo(0, 0);
  }

  function bindUi() {
    document.querySelectorAll('.tabs button').forEach((b) => b.addEventListener('click', () => selectTab(b.dataset.view)));

    const onList = (e) => {
      if (e.target.closest('[data-stop]')) return;
      const row = e.target.closest('.file[data-id]'); if (!row) return;
      const f = files.find((x) => x.id === row.dataset.id); if (f) openPreview(f);
    };
    $('recv-list').addEventListener('click', onList);
    $('sent-list').addEventListener('click', onList);

    $('queue').addEventListener('click', (e) => {
      const c = e.target.closest('[data-cancel]'); const r = e.target.closest('[data-retry]');
      if (c) { const i = queue.findIndex((q) => q.id === +c.dataset.cancel); if (i >= 0 && queue[i].status === 'wait') queue.splice(i, 1); renderQueue(); }
      if (r) { const q = queue.find((x) => x.id === +r.dataset.retry); if (q) { q.status = 'wait'; q.error = ''; pump(); } }
    });

    for (const id of ['pick-media', 'pick-files']) {
      $(id).addEventListener('change', (e) => { enqueue(Array.from(e.target.files || [])); e.target.value = ''; });
    }
    const drop = $('drop');
    drop.addEventListener('dragover', (e) => { e.preventDefault(); drop.classList.add('over'); });
    drop.addEventListener('dragleave', () => drop.classList.remove('over'));
    drop.addEventListener('drop', (e) => { e.preventDefault(); drop.classList.remove('over'); enqueue(Array.from(e.dataTransfer.files || [])); });

    $('pv-close').addEventListener('click', closePreview);
    $('pv-close2').addEventListener('click', closePreview);
    $('sheet').addEventListener('click', (e) => { if (e.target === $('sheet')) closePreview(); });
    document.addEventListener('keydown', (e) => { if (e.key === 'Escape') closePreview(); });

    // Rafraîchit les « il y a x min » et resynchronise au retour sur l'onglet.
    setInterval(render, 60000);
    document.addEventListener('visibilitychange', () => { if (!document.hidden && !expired) refresh(); });
  }

  init();
})();
