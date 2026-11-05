#!/usr/bin/env bash
# Restore previously saved slot KV caches after a llama-server restart.
# Usage: ./cache-restore.sh
set -euo pipefail
PORT=34161
DIR="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)/models/.cache/slots"
for f in "$DIR"/slot*.bin; do
  [ -e "$f" ] || { echo 'no saved caches found'; exit 0; }
  name=$(basename "$f")
  slot_id=${name#slot}; slot_id=${slot_id%.bin}
  curl -s -X POST "http://localhost:$PORT/slots/$slot_id?action=restore" \
    -H 'Content-Type: application/json' -d "{\"filename\":\"$name\"}"
  echo
done
