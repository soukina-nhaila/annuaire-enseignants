#!/usr/bin/env bash
# Affiche l'etat de la supervision Nagios (sans passer par l'interface web).
# Usage : bash scripts/nagios-etat.sh
export MSYS_NO_PATHCONV=1

echo "=== Verification directe des deux chemins (plugin check_http) ==="
for chemin in / /api/health; do
  docker exec nagios /opt/nagios/libexec/check_http -I host.docker.internal -H annuaire.local -p 80 -u "$chemin" -e "HTTP/1.1 200" -t 10 || true
done

echo
echo "=== Dernieres alertes et notifications (nagios.log) ==="
docker exec nagios grep -E "SERVICE (ALERT|NOTIFICATION)" /opt/nagios/var/nagios.log | tail -n 12

echo
echo "=== Fichier de notifications (alertes-annuaire.log) ==="
docker exec nagios tail -n 10 /opt/nagios/var/alertes-annuaire.log 2>/dev/null || echo "(aucune notification pour le moment)"