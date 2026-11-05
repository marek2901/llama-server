#!/usr/bin/env bash
# Stop llama-server stack after saving KV caches. Use instead of podman-compose down.
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"
echo "saving caches..."
./cache-save.sh
echo "stopping stack..."
podman-compose down
