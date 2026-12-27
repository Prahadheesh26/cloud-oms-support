#!/usr/bin/env bash
# Checks the service from inside the cluster; restarts the app if it fails.
URL=http://oms/health
if kubectl exec deploy/oms -- python -c "import urllib.request; urllib.request.urlopen('$URL', timeout=5)"; then
  echo "$(date '+%F %T') OK" | tee -a health.log
else
  echo "$(date '+%F %T') FAILED - restarting" | tee -a health.log
  [ "${1:-}" = "--check-only" ] || kubectl rollout restart deploy/oms
fi
