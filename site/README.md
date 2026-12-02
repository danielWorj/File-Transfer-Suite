# SenIci — site vitrine et backoffice

| Adresse | Rôle | Port sur le VPS |
|---|---|---|
| https://senici.smallapp.org | Site vitrine (React) : présentation + téléchargement de l'APK et de l'.exe | `15` |
| https://senici-back.smallapp.org | Backoffice (React) + API Python : gestion des .apk / .exe | `17` |

## Stack

- `frontend/` — **React 18 + Vite**, deux pages compilées ensemble : `index.html` (site) et `admin/index.html` (backoffice).
- `api/` — **Python 3.13 + Flask** (Gunicorn), base **SQLite**, fichiers dans le volume Docker `senici-data`.
- `proxy/` — **nginx** : compile le front (image multi-étapes), sert le HTTPS sur les deux ports, transmet `/api` et `/download` à l'API.
- `docker-compose.yml` — deux services : `api` et `proxy`.

Le site public n'expose que `/api/releases` et `/download/…` ; le backoffice et le reste de l'API ne répondent que sur le port 17.

## Déploiement (GitHub Actions)

`.github/workflows/deploy-complete.yml`, à chaque push sur `v2` (ou à la main) :

1. compile l'APK et l'installateur Windows (`build.yml`) ;
2. copie `site/` sur le VPS dans `/opt/smallapp`, écrit le `.env`, lance `docker compose up -d --build` ;
3. publie l'APK et l'.exe compilés dans le backoffice (ils deviennent les versions proposées sur le site).

Secrets GitHub :

| Secret | |
|---|---|
| `VPS_HOST`, `VPS_USER`, `VPS_SSH_KEY` | accès SSH (déjà utilisés par `deploy.yml`) |
| `ADMIN_USER`, `ADMIN_PASSWORD` | compte du backoffice (éviter l'apostrophe `'` dans le mot de passe) |
| `SECRET_KEY` *(optionnel)* | clé des sessions ; sinon générée et conservée dans le volume |
| `ORIGIN_CERT`, `ORIGIN_KEY` *(optionnels)* | certificat d'origine Cloudflare (sinon certificat auto-signé) |

Variables GitHub optionnelles : `SENICI_SITE_PORT` (15), `SENICI_BACK_PORT` (17).

## Réglages à faire une fois

**Cloudflare**
1. DNS : enregistrements `A` **senici** et **senici-back** → IP du VPS, proxy activé (nuage orange).
2. *Rules → Origin Rules* : créer deux règles
   - nom d'hôte = `senici.smallapp.org` → **Destination Port : 15**
   - nom d'hôte = `senici-back.smallapp.org` → **Destination Port : 17**
3. *SSL/TLS* : mode **Full** (certificat auto-signé accepté), ou **Full (strict)** si `ORIGIN_CERT` / `ORIGIN_KEY` sont fournis. Pour ne pas toucher aux autres sites du domaine, ce mode peut être fixé seulement pour ces deux noms via *Rules → Configuration Rules*.
4. Les envois passant par Cloudflare sont limités à **100 Mo** (offre gratuite) : au-delà, publier par la CI.

**VPS** : ouvrir les ports 15 et 17 dans le pare-feu (ex. `ufw allow 15/tcp && ufw allow 17/tcp`). Docker et Docker Compose v2 doivent être installés.

## Commandes utiles (sur le VPS, dans /opt/smallapp)

```sh
docker compose ps
docker compose logs -f api
docker compose exec api python manage.py list
docker compose exec api python manage.py publish --platform android --version 1.0.3 --file /incoming/SenIci.apk
```

## Développement local

```sh
cd site
cp .env.example .env            # puis SITE_PORT=8015 et BACK_PORT=8017
docker compose up -d --build    # https://127.0.0.1:8015 (site) et https://127.0.0.1:8017 (backoffice)
cd frontend && npm install && npm run dev   # front avec rechargement à chaud, API via docker
```
