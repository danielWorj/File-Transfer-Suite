# Contexte de construction : dossier site/ (voir docker-compose.yml).

# 1. Compilation du front React (site vitrine + backoffice).
FROM node:22-alpine AS front
WORKDIR /front
COPY frontend/package.json frontend/package-lock.json ./
RUN npm ci --no-audit --no-fund
COPY frontend/ ./
RUN npm run build

# 2. nginx : sert la compilation et transmet /api et /download à l'API Python.
FROM nginx:1.27-alpine
RUN apk add --no-cache openssl
# Exécuté avant la génération de la configuration (20-envsubst-on-templates.sh).
COPY --chmod=755 proxy/10-certificat.sh /docker-entrypoint.d/10-certificat.sh
COPY proxy/templates /etc/nginx/templates
COPY --from=front /front/dist /usr/share/nginx/html
