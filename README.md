# Annuaire des enseignants

[![CI/CD](https://github.com/soukina-nhaila/annuaire-enseignants/actions/workflows/ci-cd.yml/badge.svg)](https://github.com/soukina-nhaila/annuaire-enseignants/actions/workflows/ci-cd.yml)

Mini-projet **DEVOPS II** — Groupe 12
Faculté Polydisciplinaire de Larache, Université Abdelmalek Essaâdi

## Sommaire

1. [Présentation](#présentation)
2. [Objectifs](#objectifs)
3. [Technologies utilisées](#technologies-utilisées)
4. [Architecture](#architecture)
5. [Structure des dossiers](#structure-des-dossiers)
6. [Prérequis](#prérequis)
7. [Installation et lancement local](#installation-et-lancement-local)
8. [Configuration](#configuration)
9. [Docker](#docker)
10. [Kubernetes](#kubernetes)
11. [ConfigMap](#configmap)
12. [Ingress](#ingress)
13. [Scaling et load balancing](#scaling-et-load-balancing)
14. [CI/CD](#cicd)
15. [Supervision avec Nagios](#supervision-avec-nagios)
16. [Tests](#tests)
17. [Démonstration](#démonstration)
18. [Sécurité](#sécurité)
19. [Licence](#licence)

## Présentation

Application web **en lecture seule** pour consulter l'annuaire des enseignants d'un
département : liste, recherche par nom, filtre par département et fiche détaillée.
Les données sont fictives et proviennent d'un fichier JSON fourni à l'API par une
**ConfigMap Kubernetes**. Aucune base de données n'est utilisée.

## Objectifs

- Développer un frontend et une API indépendants.
- Conteneuriser les deux composants (Docker).
- Déployer sur Kubernetes avec un seul nom de domaine et deux chemins (`/` et `/api`).
- Fournir les données par ConfigMap, monter le fichier en lecture seule.
- Passer l'API de deux à trois réplicas et démontrer la répartition des requêtes.
- Automatiser les tests, la construction et la publication des images (GitHub Actions).
- Superviser le frontend et l'API avec Nagios et obtenir une alerte réelle.

## Technologies utilisées

| Domaine | Outils |
|---|---|
| Frontend | React, Vite, JavaScript, HTML5, CSS3, Fetch API, Vitest |
| Backend | Python, Flask, Gunicorn, pytest |
| Conteneurs | Docker, Docker Compose, nginx (service du frontend) |
| Orchestration | Kubernetes (Docker Desktop, cluster kind), NGINX Ingress Controller (F5) |
| CI/CD | Git, GitHub, GitHub Actions, GitHub Container Registry (GHCR) |
| Supervision | Nagios Core |

Les versions exactes sont dans `frontend/package.json`, `api/requirements.txt` et les Dockerfiles.

## Architecture

```
                         http://annuaire.local
                                  │
                      ┌───────────▼───────────┐
                      │ NGINX Ingress         │  namespace nginx-ingress
                      │ Controller            │
                      └──────┬─────────┬──────┘
                       "/"   │         │  "/api"
                ┌────────────▼──┐   ┌──▼──────────────┐
                │ Service       │   │ Service         │   namespace annuaire
                │ frontend :80  │   │ api :5000       │
                └──────┬────────┘   └───────┬─────────┘
                       │                    │
                ┌──────▼──────┐   ┌─────────▼─────────┐
                │ Pod frontend│   │ Pods api (2 → 3)  │◄── ConfigMap
                │ nginx+React │   │ Flask + Gunicorn  │    enseignants-data
                └─────────────┘   └───────────────────┘    (/data/enseignants.json)

  Nagios (conteneur Docker) ──► Ingress : vérifie "/" et "/api/health"
```

## Structure des dossiers

```
annuaire-enseignants/
├── api/                    API Flask (app.py, tests, Dockerfile)
├── frontend/               Application React + Vite (src, tests, Dockerfile, nginx.conf)
├── data/enseignants.json   Données fictives (source de la ConfigMap)
├── kubernetes/             Manifestes : namespace, configmap, deployments, services, ingress
├── nagios/                 Docker Compose et configuration Nagios
├── scripts/                Scripts de déploiement, de test et de vérification
├── docs/                   Scénario de démonstration
├── .github/workflows/      Pipeline GitHub Actions (ci-cd.yml)
├── docker-compose.yml      Lancement local frontend + API
├── .gitattributes
├── LICENSE
└── README.md
```

Différence avec la structure initialement proposée : pas de `nagios/Dockerfile` ni de
`nagios/plugins/` (l'image Nagios fournit déjà `check_http` ; sa configuration est montée
par `docker compose`), et un dossier `scripts/` regroupe les outils.

## Prérequis

Windows 11, Git et Git Bash, Python 3.12 ou plus récent, Node.js, npm, Docker Desktop
(avec Docker Compose), `kubectl`, Kubernetes activé dans Docker Desktop.

Vérification (Git Bash) :

```bash
git --version && python --version && node --version && npm --version
docker --version && docker compose version && kubectl version --client
kubectl get nodes
```

## Installation et lancement local

**API** (terminal 1) :

```bash
cd api
python -m venv .venv
source .venv/Scripts/activate
python -m pip install -r requirements-dev.txt
python app.py
```

L'API écoute sur `http://localhost:5000`.

**Frontend** (terminal 2) :

```bash
cd frontend
npm ci
npm run dev
```

Le frontend écoute sur `http://localhost:5173` et redirige `/api` vers l'API (proxy Vite).

## Configuration

| Variable | Rôle | Valeur par défaut |
|---|---|---|
| `ENSEIGNANTS_FILE` | Chemin du fichier JSON lu par l'API | `data/enseignants.json` (local), `/data/enseignants.json` (conteneur) |
| `HOSTNAME` | Nom du Pod renvoyé dans chaque réponse | Défini par Kubernetes |
| `PORT` | Port de l'API en lancement local | `5000` |
| `VITE_PROXY_TARGET` | Cible du proxy Vite en développement | `http://127.0.0.1:5000` |
| `NAGIOSADMIN_PASS` | Mot de passe de l'interface Nagios | Fichier `nagios/.env` (ignoré par Git) |

### Routes de l'API

| Route | Description |
|---|---|
| `GET /api/health` | Disponibilité de l'API |
| `GET /api/enseignants` | Liste (filtres facultatifs `?nom=` et `?departement=`) |
| `GET /api/enseignants/<id>` | Détails d'un enseignant (404 s'il n'existe pas) |

Chaque réponse contient `"pod"` : le nom du Pod qui l'a traitée.

## Docker

```bash
docker build -t annuaire-api:1.0.0 ./api
docker build -t annuaire-frontend:1.0.0 ./frontend
docker images | grep annuaire
```

Avec Docker Compose (frontend sur `http://localhost:8080`, API sur `http://localhost:5000`) :

```bash
docker compose up -d --build
docker compose ps
docker compose logs api --tail 20
docker compose down
```

Le fichier JSON n'est **pas** dans l'image de l'API : il est monté dans `/data`.

## Kubernetes

Le cluster Docker Desktop est de type **kind** : les images construites localement doivent
être chargées dans le nœud (`scripts/charger-images-k8s.sh`), ou récupérées depuis GHCR
(`scripts/deployer-k8s.sh`).

Première installation :

```bash
bash scripts/charger-images-k8s.sh
bash scripts/installer-ingress.sh              # NGINX Ingress Controller
kubectl apply -f kubernetes/namespace.yaml
bash scripts/generer-configmap.sh
kubectl apply -f kubernetes/configmap.yaml
kubectl apply -f kubernetes/api-deployment.yaml -f kubernetes/api-service.yaml
kubectl apply -f kubernetes/frontend-deployment.yaml -f kubernetes/frontend-service.yaml
kubectl apply -f kubernetes/ingress.yaml
```

Commandes utiles :

```bash
kubectl get pods -n annuaire -o wide
kubectl get deployments,services,ingress,configmaps -n annuaire
kubectl get events -n annuaire --sort-by=.lastTimestamp
kubectl logs deployment/api -n annuaire
kubectl rollout restart deployment/api -n annuaire
kubectl delete namespace annuaire        # supprime toutes les ressources du projet
```

## ConfigMap

`data/enseignants.json` est transformé en ConfigMap `enseignants-data` puis monté en
**lecture seule** dans `/data` de chaque Pod API. Flask lit le fichier à chaque requête.

Vérifier le contenu dans un Pod :

```bash
MSYS_NO_PATHCONV=1 kubectl exec -n annuaire deploy/api -- head -c 300 /data/enseignants.json
```

Mettre à jour les données :

```bash
bash scripts/generer-configmap.sh
kubectl apply -f kubernetes/configmap.yaml
kubectl rollout restart deployment/api -n annuaire
kubectl rollout status deployment/api -n annuaire
```

## Ingress

Un seul domaine, deux chemins, **sans suppression du préfixe `/api`** :

| URL | Destination |
|---|---|
| `http://annuaire.local/` | Frontend |
| `http://annuaire.local/api` | API |
| `http://annuaire.local/api/enseignants` | Liste des enseignants |
| `http://annuaire.local/api/enseignants/1` | Détails d'un enseignant |

Ajouter dans `C:\Windows\System32\drivers\etc\hosts` (éditeur lancé en administrateur) :

```
127.0.0.1 annuaire.local
```

Le contrôleur est exposé sur le port 80 de la machine par Docker Desktop. Test :

```bash
bash scripts/test-ingress.sh
```

> Le contrôleur `kubernetes/ingress-nginx` est archivé depuis mars 2026 : le projet utilise
> **NGINX Ingress Controller de F5** (dépôt `nginx/kubernetes-ingress`).

## Scaling et load balancing

```bash
kubectl scale deployment api --replicas=2 -n annuaire
kubectl scale deployment api --replicas=3 -n annuaire
kubectl get pods -n annuaire -l app=api -o wide
bash scripts/test-load-balancing.sh http://annuaire.local 90
```

Le script envoie des requêtes à `/api/health`, compte les Pods qui répondent, et n'affiche
`OK` que si **tous** les Pods prêts ont répondu. La répartition n'est pas forcément
parfaitement égale : nombre limité de requêtes, plusieurs processus nginx, répartition des
connexions par `kube-proxy` côté Service.

## CI/CD

Workflow : `.github/workflows/ci-cd.yml` (GitHub Actions, runners hébergés par GitHub).

| Job | Rôle |
|---|---|
| Tests de l'API | `pytest` |
| Tests et build du frontend | `npm test` puis `npm run build` |
| Déploiement Kubernetes (kind éphémère) | Crée un cluster, déploie les manifestes, teste l'Ingress, passe l'API à 3 réplicas et vérifie la répartition |
| Image Docker | Construit les deux images et les publie sur GHCR (hors Pull Request) |

Tags publiés : nom de la branche, `sha-<commit>`, version (`v1.0.0` donne `1.0.0`), `latest` sur `main`.

**Déploiement sur le cluster local.** Le cluster de Docker Desktop n'est pas joignable par
GitHub et aucun runner auto-hébergé n'est utilisé (risque pour la machine). Le déploiement
local se fait donc par un script qui **télécharge** les images publiées :

```bash
git pull
bash scripts/deployer-k8s.sh "sha-$(git rev-parse HEAD)"
```

Aucun mot de passe n'est stocké dans le dépôt : le workflow utilise le `GITHUB_TOKEN`
fourni automatiquement, et le mot de passe Nagios est dans un fichier ignoré par Git.

## Supervision avec Nagios

Nagios Core (image `jasonrivers/nagios`, conteneur Docker) surveille `http://annuaire.local/`
et `http://annuaire.local/api/health` (HTTP 200 obligatoire). Le conteneur ne connaît pas
`annuaire.local` : il se connecte à `host.docker.internal:80` en envoyant l'en-tête
`Host: annuaire.local`.

```bash
read -s -p "Mot de passe Nagios : " MDP; echo
printf 'NAGIOSADMIN_PASS=%s\n' "$MDP" > nagios/.env; unset MDP
docker compose -f nagios/docker-compose.yml up -d
```

Interface : `http://localhost:8081/nagios/` (utilisateur `nagiosadmin`).

Panne réelle puis retour :

```bash
kubectl scale deployment api --replicas=0 -n annuaire     # API : CRITICAL
kubectl scale deployment api --replicas=2 -n annuaire     # API : OK
bash scripts/nagios-etat.sh                               # alertes et notifications
```

Les notifications sont écrites dans `alertes-annuaire.log` et dans `nagios.log`
(pas de serveur de messagerie).

## Tests

| Niveau | Commande |
|---|---|
| API (pytest) | `cd api && python -m pytest -v` |
| Frontend (Vitest) | `cd frontend && npm test` |
| API en HTTP réel | `bash scripts/test-api.sh http://annuaire.local` |
| Ingress | `bash scripts/test-ingress.sh` |
| Load balancing | `bash scripts/test-load-balancing.sh http://annuaire.local 60` |
| Vérification complète | `bash scripts/verifier-tout.sh` (option `--rapide`) |

## Démonstration

Le déroulé complet (commandes, résultats attendus, explications) est dans
[`docs/scenario-demo.md`](docs/scenario-demo.md).

## Sécurité

- Pas de secret dans le dépôt ni dans les images.
- Conteneur de l'API exécuté sans privilèges (utilisateur non root).
- Fichier de données monté en lecture seule.
- Pas de runner GitHub auto-hébergé sur la machine personnelle.
- Données entièrement fictives.

## Licence

MIT, voir [`LICENSE`](LICENSE).