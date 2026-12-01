# Document de Conception Technique
## Application de Partage de Fichiers PC ↔ Mobile

**Version** : 1.0
**Date** : Juin 2026
**Statut** : Avant-projet / MVP

---

## 1. Objectif du projet

Concevoir une application permettant le transfert de fichiers entre un ordinateur et un téléphone connectés au même réseau local (WiFi), sans dépendre d'un service cloud tiers (type Google Drive, WeTransfer, etc.). L'application doit être simple à utiliser : connexion rapide entre les deux appareils (via QR code ou découverte réseau), puis envoi/réception de fichiers avec suivi de progression.

### 1.1 Périmètre du MVP

- Transfert de fichiers en local (même réseau WiFi), pas de transfert via Internet (4G/5G) dans cette première version.
- Sens de transfert : PC → Téléphone et Téléphone → PC.
- Un seul appareil mobile connecté à la fois (pas de gestion multi-device dans le MVP).
- Pas de chiffrement de bout en bout des fichiers (HTTPS suffit pour le MVP, voir section 7).

### 1.2 Hors périmètre (versions futures)

- Transfert via Internet (hors réseau local) avec serveur relais.
- Partage simultané vers plusieurs appareils.
- Historique persistant des transferts entre sessions.
- Synchronisation de dossiers (type Dropbox).

---

## 2. Exigences fonctionnelles

| ID | Exigence | Priorité |
|----|----------|----------|
| F1 | L'utilisateur peut démarrer un serveur de partage depuis le PC | Indispensable |
| F2 | Le PC affiche un QR code permettant au téléphone de se connecter (IP, port, token) | Indispensable |
| F3 | Le téléphone peut scanner le QR code pour se connecter au PC | Indispensable |
| F4 | L'utilisateur peut envoyer un fichier du PC vers le téléphone | Indispensable |
| F5 | L'utilisateur peut envoyer un fichier du téléphone vers le PC | Indispensable |
| F6 | L'utilisateur peut sélectionner un fichier depuis le sélecteur natif (PC et mobile) | Indispensable |
| F7 | Le téléphone peut recevoir un fichier depuis une autre app via le bouton "Partager" (Android/iOS) | Souhaitable |
| F8 | Une barre de progression est affichée pendant le transfert | Indispensable |
| F9 | La liste des fichiers transférés (envoyés/reçus) est visible pendant la session | Souhaitable |
| F10 | L'utilisateur est informé si le serveur (PC) est injoignable | Indispensable |
| F11 | Le transfert est annulable en cours de route | Optionnel |
| F12 | Le nom de fichier original et l'extension sont conservés à la réception | Indispensable |

---

## 3. Exigences non fonctionnelles

| ID | Exigence | Détail |
|----|----------|--------|
| NF1 | Sécurité de la connexion | HTTPS obligatoire (certificat local), token de pairing à usage limité |
| NF2 | Performance | Transfert de fichiers volumineux (jusqu'à plusieurs Go) sans saturer la mémoire (streaming, pas de chargement complet en RAM) |
| NF3 | Compatibilité réseau | Fonctionne sur réseau WiFi domestique standard (NAT simple, pas de configuration manuelle de routeur exigée) |
| NF4 | Portabilité PC | Fonctionne sur Windows, macOS, Linux sans modification de code |
| NF5 | Portabilité mobile | Fonctionne sur Android et iOS (Flutter) |
| NF6 | Disponibilité hors-ligne (PWA) | L'interface PC s'affiche même si le réseau est temporairement coupé (cache du Service Worker), mais les transferts nécessitent une connexion active |
| NF7 | Simplicité d'installation | Aucune dépendance système lourde à installer manuellement par l'utilisateur final (packaging à prévoir en V2) |

---

## 4. Architecture générale

### 4.1 Vue d'ensemble

```
                         ┌──────────────────────────────┐
                         │        PC (serveur)           │
                         │ ┌────────────────────────────┐│
                         │ │   Backend Node.js/Express   ││
                         │ │  - API REST (upload/down.)  ││
                         │ │  - WebSocket (progression)  ││
                         │ │  - sert dist/ Angular (PWA) ││
                         │ │  - mDNS advertiser           ││
                         │ │  - génération QR + token     ││
                         │ └──────────────┬───────────────┘│
                         │                │                │
                         │   ┌────────────▼────────────┐   │
                         │   │  Frontend Angular (PWA)  │   │
                         │   │  servi en HTTPS local    │   │
                         │   └──────────────────────────┘   │
                         └──────────────┬────────────────────┘
                                        │
                              Réseau WiFi local (HTTPS)
                                        │
                         ┌──────────────▼────────────────┐
                         │     Téléphone (client)         │
                         │  ┌───────────────────────────┐  │
                         │  │   App Flutter (Dart)       │  │
                         │  │  - client HTTP (dio)       │  │
                         │  │  - client WebSocket         │  │
                         │  │  - scanner QR (mobile_scanner)│
                         │  │  - file_picker / share_plus │  │
                         │  └───────────────────────────┘  │
                         └─────────────────────────────────┘
```

### 4.2 Rôle de chaque composant

- **Backend (Python flask)** : point central. Sert l'application Angular compilée, expose l'API REST/WebSocket consommée à la fois par le navigateur (PC) et par Flutter (mobile), gère le stockage temporaire des fichiers, la génération du token de session et l'annonce mDNS.
- **Frontend Angular (PWA)** : interface utilisateur côté PC, consommée via navigateur. Ne contient aucune logique métier critique : tout passe par les appels API au backend.
- **App Flutter (mobile)** : client natif consommant la même API REST/WebSocket. N'embarque pas de serveur dans le MVP (le téléphone est toujours client, jamais serveur).

### 4.3 Pourquoi le PC est serveur et pas le téléphone

- Le PC est généralement plus stable en alimentation et en connectivité réseau qu'un téléphone (pas de mise en veille agressive de l'OS, pas de restrictions de batterie sur les connexions entrantes).
- Android/iOS limitent fortement les serveurs HTTP en arrière-plan (gestion de batterie), ce qui rendrait un téléphone-serveur peu fiable.
- Cette contrainte peut être réévaluée en V2 si le besoin "envoyer même PC éteint" apparaît (nécessiterait un serveur relais cloud, hors périmètre MVP).

---

## 5. Stack technique

| Composant | Technologie | Justification |
|-----------|-------------|----------------|
| Backend | Python flask | Léger, écosystème riche pour HTTP/WebSocket/mDNS, cohérent avec un futur déploiement cross-OS |
| Frontend PC | Angular (PWA) | Maîtrisé par l'équipe, support PWA natif via `@angular/pwa` |
| App mobile | Flutter (Dart) | Maîtrisé par l'équipe, accès natif au partage système, au stockage, à la caméra (QR) |
| Communication | HTTP/REST + WebSocket | REST pour les opérations ponctuelles (upload/download/liste), WebSocket pour le suivi temps réel de la progression |
| Stockage fichiers | Système de fichiers local du PC (dossier dédié) | Pas de base de données nécessaire au MVP ; un fichier JSON ou SQLite léger peut indexer les métadonnées si besoin |
| Sécurité transport | HTTPS (certificat local via mkcert) | Obligatoire pour PWA et bonne pratique générale |
| Découverte réseau | mDNS (Bonjour/Zeroconf) + QR code (fallback) | Évite la saisie manuelle d'IP |

---

## 6. Protocole de communication (API)

### 6.1 Authentification / Pairing

1. Le PC démarre le serveur et génère un **token de session** aléatoire (UUID v4) valable pour une durée limitée (ex. 10 minutes) ou jusqu'à la première connexion réussie.
2. Le PC affiche un QR code encodant : `https://<ip-locale>:<port>/pair?token=<token>`
3. Le téléphone scanne ce QR, envoie le token dans l'en-tête `Authorization` de toutes ses requêtes suivantes.
4. Le serveur valide le token à chaque requête ; au-delà de l'expiration ou en cas de token invalide, retourne `401 Unauthorized`.

### 6.2 Endpoints REST

| Méthode | Route | Description | Auth |
|---------|-------|-------------|------|
| GET | `/api/ping` | Vérifie que le serveur est joignable | Non |
| POST | `/api/pair` | Échange le token QR contre une session validée | Non (token dans le body) |
| POST | `/api/upload` | Upload d'un fichier (multipart/form-data, streaming) | Oui |
| GET | `/api/files` | Liste des fichiers disponibles côté serveur (session courante) | Oui |
| GET | `/api/download/:id` | Téléchargement d'un fichier par son identifiant | Oui |
| DELETE | `/api/files/:id` | Suppression d'un fichier de la session | Oui |

### 6.3 WebSocket — événements temps réel

Canal : `wss://<ip>:<port>/ws?token=<token>`

| Événement | Direction | Payload | Description |
|-----------|-----------|---------|--------------|
| `transfer:progress` | Serveur → Client | `{ fileId, percent }` | Avancement d'un transfert en cours |
| `transfer:complete` | Serveur → Client | `{ fileId, name, size }` | Transfert terminé |
| `transfer:error` | Serveur → Client | `{ fileId, message }` | Échec du transfert |
| `files:updated` | Serveur → Client | `{ files: [...] }` | La liste des fichiers a changé (nouvel envoi détecté) |

### 6.4 Format des fichiers transférés

- Transfert en **streaming** (pas de chargement complet en mémoire), via `multipart/form-data` pour l'upload et flux binaire pour le download.
- Métadonnées associées à chaque fichier : `id` (UUID), `name`, `size`, `mimeType`, `uploadedAt`, `direction` (`pc-to-mobile` / `mobile-to-pc`).

---

## 7. HTTPS et sécurité

### 7.1 Pourquoi HTTPS est obligatoire

- Condition technique pour qu'une PWA Angular soit installable et que le Service Worker fonctionne (sauf en `localhost`).
- Évite l'interception des fichiers en clair sur le réseau WiFi (protection basique contre un tiers sur le même réseau, ex. réseau public).

### 7.2 Génération du certificat local

En développement et pour un usage personnel, on utilise **mkcert** :

```bash
mkcert -install
mkcert 192.168.1.X localhost 127.0.0.1
```

Cela génère un certificat de confiance locale (autorité de certification installée sur la machine), évitant les avertissements de sécurité du navigateur. Le certificat doit être régénéré si l'IP locale du PC change durablement (ex. nouvelle box internet).

> **Limite connue** : un certificat mkcert n'est de confiance que sur la machine où l'autorité a été installée (le PC). Le téléphone verra un avertissement de sécurité au premier accès, sauf si le certificat racine mkcert est aussi installé manuellement sur le téléphone. Pour le MVP, on accepte cet avertissement ponctuel ; une solution plus transparente (certificat signé, ou tunnel local type Tailscale) pourra être étudiée en V2.

### 7.3 Mesures de sécurité complémentaires

- **Token de pairing à durée de vie limitée** (section 6.1), régénéré à chaque démarrage du serveur.
- **Limitation du nombre de tentatives** de pairing pour éviter le brute-force du token.
- **Validation stricte des fichiers reçus** : limite de taille configurable, vérification du type MIME déclaré.
- **Pas d'exposition au-delà du réseau local** : le serveur n'écoute que sur l'interface réseau locale, jamais sur `0.0.0.0` exposé publiquement sans configuration explicite.

---

## 8. Découverte réseau

Deux mécanismes complémentaires :

1. **QR code (mécanisme principal, MVP)** : simple, fiable, ne dépend pas du support mDNS du réseau WiFi (certains réseaux publics/d'entreprise bloquent mDNS).
2. **mDNS / Bonjour (amélioration future)** : le serveur s'annonce sous un nom (`monpc.local`), permettant une reconnexion automatique sans rescanner le QR à chaque session. Package recommandé côté Node : `bonjour-service`. Côté Flutter : `multicast_dns` ou `nsd`.

---

## 9. Structure des projets

### 9.1 Backend (Node.js/TypeScript)

```
backend/
├── src/
│   ├── server.ts              # point d'entrée, config HTTPS
│   ├── routes/
│   │   ├── pair.routes.ts
│   │   ├── upload.routes.ts
│   │   └── files.routes.ts
│   ├── services/
│   │   ├── token.service.ts   # génération/validation token
│   │   ├── qrcode.service.ts
│   │   ├── mdns.service.ts
│   │   └── storage.service.ts # gestion fichiers sur disque
│   ├── websocket/
│   │   └── ws.gateway.ts
│   └── middlewares/
│       └── auth.middleware.ts
├── certs/                     # certificats mkcert (non versionnés)
├── storage/                   # fichiers transférés (non versionné)
└── package.json
```

### 9.2 Frontend Angular (PC)

```
frontend-angular/
├── src/
│   ├── app/
│   │   ├── core/
│   │   │   ├── services/
│   │   │   │   ├── file-transfer.service.ts
│   │   │   │   ├── websocket.service.ts
│   │   │   │   └── pairing.service.ts
│   │   ├── features/
│   │   │   ├── transfer/
│   │   │   │   ├── transfer.component.ts
│   │   │   │   └── transfer.component.html
│   │   │   └── pairing/
│   │   │       └── qr-display.component.ts
│   │   └── shared/
│   ├── manifest.webmanifest
│   └── ngsw-config.json
└── angular.json
```

### 9.3 Application Flutter (mobile)

```
mobile-flutter/
├── lib/
│   ├── main.dart
│   ├── core/
│   │   ├── services/
│   │   │   ├── api_client.dart       # dio + intercepteur token
│   │   │   ├── websocket_service.dart
│   │   │   └── pairing_service.dart
│   ├── features/
│   │   ├── scan/
│   │   │   └── qr_scan_screen.dart
│   │   ├── transfer/
│   │   │   ├── transfer_screen.dart
│   │   │   └── transfer_controller.dart
│   │   └── share_intent/
│   │       └── share_handler.dart    # réception via bouton "Partager"
│   └── shared/
└── pubspec.yaml
```

---

## 10. Gestion des transferts volumineux

- **Streaming obligatoire** côté backend (pas de buffering complet en mémoire) : utilisation de flux Node.js (`fs.createReadStream` / `fs.createWriteStream`) couplés au streaming HTTP.
- **Découpage en chunks** envisageable en V2 pour permettre la reprise après coupure réseau (resumable upload), via une librairie comme `tus` (protocole TUS, standard pour l'upload reprenable).
- **Limite de taille** configurable côté serveur pour éviter de saturer le disque (paramètre `MAX_FILE_SIZE`).

---

## 11. Spécificités PWA (Angular)

- Génération via `ng add @angular/pwa` (manifest + Service Worker automatiques).
- `ngsw-config.json` : seuls les assets statiques (JS/CSS/icônes/`index.html`) sont mis en cache (`assetGroups`) ; les routes API (`/api/*`) ne sont **jamais** mises en cache pour éviter des données obsolètes.
- Détection de la disponibilité du serveur via un ping régulier (`GET /api/ping`) avec affichage d'un état "Serveur injoignable" si échec.

---

## 12. Roadmap proposée

| Phase | Contenu | Durée indicative |
|-------|---------|-------------------|
| Phase 1 — MVP | F1 à F6, F8, F10, F12 ; HTTPS local mkcert ; QR pairing | 2-3 semaines |
| Phase 2 | F7 (réception via "Partager"), F9, F11 ; mDNS | 1-2 semaines |
| Phase 3 | Transfert reprenable (TUS), multi-device, packaging installeur PC | À définir |
| Phase 4 (hors périmètre actuel) | Transfert via Internet (serveur relais), chiffrement bout en bout | À définir |

---

## 13. Risques identifiés

| Risque | Impact | Mitigation |
|--------|--------|------------|
| Certificat mkcert non reconnu sur le téléphone | Avertissement de sécurité à chaque connexion | Documenter la procédure d'installation du certificat racine sur mobile, ou explorer une alternative (Tailscale, Let's Encrypt local) |
| mDNS bloqué sur certains réseaux (WiFi public/entreprise) | Échec de la découverte automatique | QR code comme mécanisme de secours systématique |
| Changement d'IP locale du PC (DHCP) | QR code/certificat obsolètes | Réafficher dynamiquement le QR avec l'IP courante à chaque démarrage du serveur |
| Restrictions OS sur connexions réseau en arrière-plan (mobile) | Transferts interrompus si l'app est minimisée | Limiter le MVP aux transferts initiés app au premier plan ; étudier `flutter_background_service` en V2 |

---

## 14. Glossaire

- **PWA** : Progressive Web App, application web installable avec fonctionnalités proches du natif.
- **mDNS** : Multicast DNS, protocole de découverte de service sans serveur DNS central (ex. `monpc.local`).
- **Service Worker** : script exécuté en arrière-plan par le navigateur, permettant le cache et le fonctionnement hors-ligne d'une PWA.
- **Token de pairing** : identifiant temporaire généré pour autoriser une connexion entre deux appareils.
- **Streaming (transfert)** : transmission de données par flux continu, sans chargement complet en mémoire.
