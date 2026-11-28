# Scénario de démonstration

Durée visée : 12 à 15 minutes. Terminal : **Git Bash** (dans IntelliJ IDEA ou seul).
Navigateur : Chrome. Zoom du navigateur : 100 %.

## Avant la démonstration

**La veille**

```bash
cd ~/Desktop/annuaire-enseignants
bash scripts/verifier-tout.sh
```

Résultat attendu : `0 ECHEC` et `TOUT EST OK`.

**30 minutes avant**

1. Démarrer Docker Desktop (Kubernetes activé) et attendre qu'il soit stable.
2. `kubectl get nodes` : le nœud est `Ready`.
3. `kubectl get pods -n annuaire` : 2 Pods `api` et 1 Pod `frontend` `Running`.
   Sinon : `kubectl scale deployment api --replicas=2 -n annuaire`.
4. `docker ps` : le conteneur `nagios` est `Up`.
5. `ping -n 1 annuaire.local` répond `127.0.0.1`.
6. `bash scripts/verifier-tout.sh --rapide` : `TOUT EST OK`.
7. Ouvrir les onglets : `http://annuaire.local`, `http://localhost:8081/nagios/` (connecté),
   la page Actions du dépôt GitHub, la page Packages GitHub.
8. Ouvrir 3 terminaux Git Bash dans le dossier du projet.

**Plan B** (si l'application ne répond plus) :

```bash
bash scripts/deployer-k8s.sh latest
```

(Les images viennent de GHCR : connexion Internet nécessaire.) Dernier recours : les captures d'écran.

---

## Déroulé

### 1. Présenter l'architecture
- **Où :** README (schéma) ou diapositive.
- **À dire :** « Deux composants indépendants : un frontend React et une API Flask. Les données viennent d'un fichier JSON fourni par une ConfigMap Kubernetes, sans base de données. Un seul domaine, annuaire.local, avec deux chemins gérés par un Ingress. »

### 2. Ouvrir le frontend
- **Où :** navigateur, `http://annuaire.local`.
- **Attendu :** la page d'accueil s'affiche.
- **À dire :** « C'est le frontend servi par Kubernetes, par le domaine unique. »

### 3. Afficher la liste des enseignants
- **Où :** menu Enseignants.
- **Attendu :** les cartes avec nom, département, spécialité.
- **À dire :** « Les données viennent de l'API, qui lit le fichier JSON de la ConfigMap. »

### 4. Rechercher par nom
- **Où :** champ de recherche, saisir `karim`.
- **Attendu :** seuls les enseignants correspondants restent.
- **À dire :** « La recherche ignore les majuscules et les accents. Deux enseignants peuvent avoir le même nom : on les distingue par le département, le bureau et le courriel. »

### 5. Rechercher par département
- **Où :** menu Département ou boutons de département.
- **Attendu :** la liste est filtrée.

### 6. Consulter une fiche détaillée
- **Où :** bouton « Voir le profil ».
- **Attendu :** nom, département, spécialité, bureau, courriel (pas d'identifiant visible).
- **À dire :** « Cette fiche vient de l'appel `GET /api/enseignants/<id>`. »

### 7. Tester l'API directement
- **Où :** Git Bash.
- **Commande :**
  ```bash
  curl http://annuaire.local/api/health
  curl http://annuaire.local/api/enseignants/1
  curl -i http://annuaire.local/api/enseignants/999
  ```
- **Attendu :** JSON avec `"pod"`; la dernière commande renvoie `404`.
- **À dire :** « Chaque réponse contient le nom du Pod qui l'a traitée, c'est ce qui prouvera la répartition de charge. Un enseignant inexistant renvoie 404. »

### 8. Montrer la ConfigMap
- **Où :** Git Bash.
- **Commande :**
  ```bash
  kubectl get configmap enseignants-data -n annuaire
  MSYS_NO_PATHCONV=1 kubectl exec -n annuaire deploy/api -- head -c 300 /data/enseignants.json
  ```
- **Attendu :** la ConfigMap existe et le fichier est lisible dans le Pod.
- **À dire :** « Le fichier n'est pas dans l'image : il est monté en lecture seule depuis la ConfigMap. Tous les Pods lisent le même fichier. »

### 9. Montrer les images Docker
- **Commande :** `docker images | grep annuaire`
- **Attendu :** `annuaire-api` et `annuaire-frontend`.
- **À dire :** « Deux images indépendantes, publiées aussi sur GHCR. »

### 10. Montrer les Pods Kubernetes
- **Commande :** `kubectl get pods -n annuaire -o wide`
- **Attendu :** 2 Pods `api` et 1 Pod `frontend`, tous `Running` et `1/1`.

### 11. Accéder au frontend par le domaine unique
- **Où :** navigateur, `http://annuaire.local/`.
- **À dire :** « Le chemin `/` est dirigé vers le service frontend. »

### 12. Accéder à l'API par `/api`
- **Commande :**
  ```bash
  curl http://annuaire.local/api
  curl http://annuaire.local/api/enseignants/1
  ```
- **À dire :** « Le chemin `/api` est dirigé vers le service api, sans suppression du préfixe : l'API expose directement `/api/...`. »

### 13. Montrer deux réplicas
- **Commande :**
  ```bash
  kubectl get deployment api -n annuaire
  bash scripts/test-load-balancing.sh http://annuaire.local 30
  ```
- **Attendu :** `api 2/2`, et deux noms de Pods dans la répartition.

### 14. Passer à trois réplicas
- **Commande :** `kubectl scale deployment api --replicas=3 -n annuaire`
- **À dire :** « Kubernetes crée un troisième Pod. Il ne reçoit du trafic que lorsque sa sonde de disponibilité réussit. »

### 15. Montrer les trois Pods
- **Commande :**
  ```bash
  kubectl rollout status deployment/api -n annuaire
  kubectl get pods -n annuaire -l app=api -o wide
  ```
- **Attendu :** 3 Pods `Running` et `1/1`.

### 16. Envoyer plusieurs requêtes et montrer les Pods
- **Commande :** `bash scripts/test-load-balancing.sh http://annuaire.local 90`
- **Attendu :** trois noms de Pods, et `RESULTAT : OK, les 3 Pods prets ont tous repondu`.
- **À dire :** « Le Service regroupe les Pods disponibles et l'Ingress répartit les requêtes entre eux. La répartition n'est pas parfaitement égale : nombre limité de requêtes, plusieurs processus nginx. Le script ne déclare OK que si les trois Pods ont réellement répondu. »

### 17. Montrer le pipeline GitHub Actions
- **Où :** navigateur, onglet Actions puis onglet Packages.
- **Attendu :** exécutions vertes : tests API, tests frontend, déploiement dans un cluster kind éphémère, images Docker. Images publiées avec les tags `main`, `sha-...`, `latest`.
- **À dire :** « Le pipeline teste, construit, publie les images sur GHCR, puis déploie les manifestes dans un cluster éphémère pour vérifier l'Ingress et le passage à trois réplicas. Le cluster local n'étant pas joignable par GitHub, je n'ai pas utilisé de runner sur ma machine, par sécurité : le déploiement local télécharge les images publiées avec un script. »

### 18. Montrer Nagios avec les deux contrôles OK
- **Où :** navigateur, `http://localhost:8081/nagios/` puis Services.
- **Attendu :** `Frontend` et `API` en vert.
- **À dire :** « Nagios vérifie `/` et `/api/health` toutes les minutes, avec une réponse HTTP 200 attendue. »

### 19. Rendre l'API indisponible
- **Commande :**
  ```bash
  kubectl scale deployment api --replicas=0 -n annuaire
  curl -i http://annuaire.local/api/health
  ```
- **Attendu :** `502 Bad Gateway`. Dans Nagios (attendre au plus une minute, ou « Re-schedule the next check ») : `API` passe en **CRITICAL**, `Frontend` reste OK.
  ```bash
  bash scripts/nagios-etat.sh
  ```
  Attendu : une alerte et une notification `CRITICAL`.
- **À dire :** « Ce n'est pas une simulation : les Pods de l'API sont réellement arrêtés. Nagios détecte l'indisponibilité et envoie une notification, enregistrée dans les journaux. »

### 20. Restaurer l'API
- **Commande :**
  ```bash
  kubectl scale deployment api --replicas=2 -n annuaire
  kubectl rollout status deployment/api -n annuaire
  ```
- **Attendu :** `API` redevient **OK** dans Nagios (au plus une minute), et `bash scripts/nagios-etat.sh` montre la notification `RECOVERY`.
- **À dire :** « Dès que l'API répond à nouveau, Nagios revient à OK et notifie le retour à la normale. »

---

## Questions possibles

- **Pourquoi un Service et un Ingress ?** Le Service donne une adresse stable et regroupe les Pods prêts. L'Ingress expose le cluster sur un seul domaine et distribue selon le chemin.
- **Pourquoi la répartition n'est pas égale ?** Voir l'étape 16.
- **Pourquoi pas de runner GitHub sur le PC ?** Il exécuterait du code du dépôt sur la machine personnelle.
- **Pourquoi pas ingress-nginx ?** Il est archivé depuis mars 2026 ; NGINX Ingress Controller de F5 est maintenu.
- **Où sont les données ?** Dans `data/enseignants.json`, transformé en ConfigMap, monté en lecture seule.