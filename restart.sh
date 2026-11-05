#!/usr/bin/env bash
# Planned restart: save caches, recreate, restore. Use instead of podman-compose restart.
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"
echo "saving caches..."
./cache-save.sh
echo "restarting..."
podman-compose down
podman-compose up -d
echo -n "waiting for llama-server"
for i in $(seq 1 60); do
  if curl -s http://localhost:34161/health 2>/dev/null | grep -q '"status":"ok"'; then
    echo " ready"
    exec ./cache-restore.sh
  fi
  echo -n "."
  sleep 5
done
echo " timeout" >&2
exit 1
