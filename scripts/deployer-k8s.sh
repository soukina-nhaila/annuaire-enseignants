#!/usr/bin/env bash
# Déploie sur le cluster Kubernetes local les images publiées sur GHCR.
# Usage : bash scripts/deployer-k8s.sh <tag_image> [prefixe_registre]
# Exemple : bash scripts/deployer-k8s.sh "sha-$(git rev-parse HEAD)"
set -e

TAG="${1:?Tag d'image requis, ex. sha-<commit>}"
PREFIXE="${2:-ghcr.io/soukina-nhaila}"
NS="annuaire"

cd "$(dirname "$0")/.."

attendre() {
  if ! kubectl rollout status "deployment/$1" -n "$NS" --timeout=180s; then
    echo "ECHEC du deploiement de $1. Etat du namespace :"
    kubectl get pods -n "$NS"
    kubectl get events -n "$NS" --sort-by=.lastTimestamp | tail -15
    exit 1
  fi
}

echo "Cluster : $(kubectl config use-context docker-desktop)"
echo "Images  : $PREFIXE/annuaire-api:$TAG et $PREFIXE/annuaire-frontend:$TAG"

kubectl apply -f kubernetes/namespace.yaml
bash scripts/generer-configmap.sh
kubectl apply -f kubernetes/configmap.yaml
kubectl apply -f kubernetes/api-deployment.yaml -f kubernetes/api-service.yaml
kubectl apply -f kubernetes/frontend-deployment.yaml -f kubernetes/frontend-service.yaml
kubectl apply -f kubernetes/ingress.yaml

kubectl set image deployment/api api="$PREFIXE/annuaire-api:$TAG" -n "$NS"
kubectl set image deployment/frontend frontend="$PREFIXE/annuaire-frontend:$TAG" -n "$NS"

attendre api
attendre frontend

echo "--------------------------------------------"
kubectl get deployments -n "$NS" -o wide
echo "Deploiement termine."