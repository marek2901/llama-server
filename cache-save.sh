#!/usr/bin/env bash
# Save all occupied llama-server slot KV caches to disk.
# Run before planned restarts: ./cache-save.sh
set -euo pipefail
PORT=34161
python3 - <<'EOF'
import json, urllib.request
slots = json.load(urllib.request.urlopen('http://localhost:34161/slots'))
occupied = [s for s in slots if s.get('n_prompt_tokens', 0) > 0 or s.get('id_task', -1) >= 0]
if not occupied:
    print('no occupied slots, nothing to save')
for s in occupied:
    body = json.dumps({'filename': f"slot{s['id']}.bin"}).encode()
    req = urllib.request.Request(f"http://localhost:34161/slots/{s['id']}?action=save",
                                 body, {'Content-Type': 'application/json'})
    r = json.load(urllib.request.urlopen(req))
    print(f"slot {r['id_slot']}: saved {r['n_saved']} tokens in {r['timings']['save_ms']:.0f}ms")
EOF
