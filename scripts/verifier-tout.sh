#!/usr/bin/env bash
# Verification complete du projet. Chaque ligne PASS correspond a une commande
# reellement executee ; en cas d'echec, les dernieres lignes de sortie sont affichees.
# Usage : bash scripts/verifier-tout.sh [--rapide]
#   --rapide : saute les tests unitaires et le build du frontend
cd "$(dirname "$0")/.."
export MSYS_NO_PATHCONV=1

RAPIDE=0
[ "$1" = "--rapide" ] && RAPIDE=1
NS="annuaire"
OK=0
KO=0
LOG=$(mktemp)

verifier() {
  description="$1"
  shift
  if "$@" > "$LOG" 2>&1; then
    echo "PASS   $description"
    OK=$((OK + 1))
  else
    echo "ECHEC  $description"
    KO=$((KO + 1))
    tail -n 6 "$LOG" | sed 's/^/         | /'
  fi
}

# ------------------------------------------------------------- fonctions
tests_api() {
  PY="$(pwd)/api/.venv/Scripts/python.exe"
  [ -x "$PY" ] || PY=python
  (cd api && "$PY" -m pytest -q)
}
tests_frontend() { (cd frontend && npm test); }
build_frontend() { (cd frontend && npm run build); }

image_presente() { docker image inspect "$1" > /dev/null; }

deployment_pret() {
  prets=$(kubectl get deployment "$1" -n "$NS" -o jsonpath='{.status.readyReplicas}')
  echo "$1 : ${prets:-0} Pod(s) prets (minimum attendu : $2)"
  [ "${prets:-0}" -ge "$2" ]
}

pods_non_running() {
  autres=$(kubectl get pods -n "$NS" --no-headers | grep -v " Running " | grep -vc "^$")
  echo "Pods qui ne sont pas Running : $autres"
  [ "$autres" -eq 0 ]
}

configmap_identique() {
  attendu=$(sha256sum data/enseignants.json | cut -d' ' -f1)
  total=0
  for pod in $(kubectl get pods -n "$NS" -l app=api -o name); do
    total=$((total + 1))
    h=$(kubectl exec -n "$NS" "$pod" -- sha256sum /data/enseignants.json | cut -d' ' -f1)
    echo "$pod : $h"
    [ "$h" = "$attendu" ] || { echo "Difference avec data/enseignants.json ($attendu)"; return 1; }
  done
  [ "$total" -ge 1 ]
}

configmap_lecture_seule() {
  ! kubectl exec -n "$NS" deploy/api -- sh -c "echo test > /data/x.txt" 2>&1 | tee /dev/stderr | grep -q . \
    || kubectl exec -n "$NS" deploy/api -- sh -c "echo test > /data/x.txt" 2>&1 | grep -qi "read-only"
}

etat_nagios() {
  docker exec nagios awk -F= -v svc="$1" '
    $1 ~ /host_name$/           { host = $2 }
    $1 ~ /service_description$/ { desc = $2 }
    $1 ~ /current_state$/       { st = $2 }
    /^[ \t]*\}/ { if (host == "annuaire.local" && desc == svc) print st; host = ""; desc = ""; st = "" }
  ' /opt/nagios/var/status.dat | tail -n 1
}

nagios_ok() {
  etat=$(etat_nagios "$1")
  echo "Etat Nagios de $1 : ${etat:-inconnu} (0=OK 1=WARNING 2=CRITICAL 3=UNKNOWN)"
  [ "$etat" = "0" ]
}

nagios_actif() { [ "$(docker inspect -f '{{.State.Running}}' nagios)" = "true" ]; }

# ------------------------------------------------------------------ tests
echo "=== Environnement ==="
verifier "Docker Desktop repond"                   docker info
verifier "Cluster Kubernetes accessible"           kubectl get nodes

if [ "$RAPIDE" -eq 0 ]; then
  echo
  echo "=== Backend et frontend ==="
  verifier "API : tests pytest"                    tests_api
  verifier "Frontend : tests Vitest"               tests_frontend
  verifier "Frontend : build de production"        build_frontend
fi

echo
echo "=== Docker ==="
verifier "Image annuaire-api:1.0.0 presente"       image_presente annuaire-api:1.0.0
verifier "Image annuaire-frontend:1.0.0 presente"  image_presente annuaire-frontend:1.0.0

echo
echo "=== Kubernetes ==="
verifier "Namespace $NS existe"                    kubectl get namespace "$NS"
verifier "Deployment api : au moins 2 Pods prets"  deployment_pret api 2
verifier "Deployment frontend : 1 Pod pret"        deployment_pret frontend 1
verifier "Tous les Pods sont Running"              pods_non_running
verifier "ConfigMap enseignants-data presente"     kubectl get configmap enseignants-data -n "$NS"
verifier "ConfigMap identique dans chaque Pod API" configmap_identique
verifier "Ingress annuaire present"                kubectl get ingress annuaire -n "$NS"

echo
echo "=== Ingress (un seul domaine, deux chemins) ==="
verifier "Routage / et /api (test-ingress.sh)"     bash scripts/test-ingress.sh
verifier "Repartition entre les Pods (60 requetes)" bash scripts/test-load-balancing.sh http://annuaire.local 60

echo
echo "=== Nagios ==="
verifier "Conteneur Nagios en marche"              nagios_actif
verifier "Nagios : Frontend est OK"                nagios_ok Frontend
verifier "Nagios : API est OK"                     nagios_ok API

rm -f "$LOG"
echo
echo "============================================"
echo "Resultat : $OK PASS, $KO ECHEC"
[ "$KO" -eq 0 ] && echo "TOUT EST OK" || echo "AU MOINS UN TEST A ECHOUE"
exit "$KO"