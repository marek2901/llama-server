#!/usr/bin/env bash
# Start llama-server stack and restore saved KV caches.
# Use instead of: podman-compose up -d
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"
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
echo " timeout waiting for health check" >&2
exit 1
