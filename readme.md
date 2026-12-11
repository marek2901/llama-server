# 🦙 llama-server

**Run a 36 GB 35B MoE model at ~24 tok/s on a 6 GB GPU** — by splitting attention onto the GPU and streaming the MoE bulk from pinned host RAM, with MTP speculative decoding doing the heavy lifting.

## ⚡ TL;DR

| Metric | Result |
|---|---|
| 🚀 Generation | **~24 tok/s** with MTP speculative decoding |
| 🎯 Draft acceptance | **0.60** (~3 in 5 draft tokens land for free) |
| ⏩ Prefill | **~430 tok/s** on 4k prompts (`-ub 512`) |
| 💾 Prompt cache | Slot checkpoints restored from disk at boot |
| 💬 Turnaround | **~1–3 s to first token** on cache-hit turns |
| 🧠 Context | **131,072 tokens**, unified across 5 parallel slots |

## 🧩 How it fits in 6 GB

The 36 GB model doesn't need to fit in VRAM:

- **On GPU:** all attention + GDN hybrid layers + output layer — the hot path stays resident at ~96% GPU utilization.
- **In host RAM:** all 41 MoE layers + the ~11 GB `ple_key`/`ple_value` engram tables, streamed by 8 threads while the GPU keeps working.
- **The draft model is free:** Qwen4's MTP head ships in the main GGUF and runs on the GPU as a built-in speculative decoder. No second model file.

The MTP draft context reserves its own ~545 MiB compute buffer, which is why there's zero VRAM left for GPU MoE layers — hence `--n-cpu-moe 41`.

## 🛠️ Stack

- **llama.cpp** `server-cuda` (Nov 2026), `--spec-type draft-mtp`, unified KV pool, q4_0 KV cache
- **Qwen4-35B-A3B** UD-Q4_K_XL (36 GB, two-file split incl. engram tables), hybrid GDN architecture
- **podman-compose** with two services:
  - `llama-server` on `http://localhost:34161`
  - `open-webui` on `http://localhost:34101` (pre-wired to the server's OpenAI API)
- Slot checkpointing + CUDA JIT cache volume; restart-safe, zero OOM kills under stress.

## 🚀 Quick start

```bash
./start.sh         # bring the stack up + restore cached conversations
./restart.sh       # save caches → recreate → restore
./shutdown.sh      # stop the stack (caches saved first)
./update-images.sh # pull fresh images and recreate
```

Don't use bare `podman-compose up/down/restart` — the wrapper scripts handle KV-cache save/restore so conversations survive restarts.

First startup warms the CUDA JIT cache, so be patient. After that, the server is healthy within seconds:

```bash
curl http://localhost:34161/health
```

## ⚙️ Key config knobs

These are the values that took a week to get right — change them at your peril:

| Flag | Value | Why |
|---|---|---|
| `--n-cpu-moe 41` | all MoE layers on CPU | MTP draft buffer eats the VRAM; MoE streams from RAM |
| `-ub 512` | max micro-batch | +33% prefill vs 320 for +120 MiB. **768/1024 OOM at MTP draft init** |
| `-tb 16` | thread batch | ⚠️ wrong at the wrong moment = 175 tok/s prefill collapses to 7 |
| `--cache-type-k/v q4_0` | quantized KV | fits 131k context in budget |
| `--kv-unified` | unified pool | server matches conversation prefixes across slots; two big conversations stay resident, no re-prefill on context switches |

## 🕳️ Gotchas (the war stories)

- **MTP grows recurrent state silently.** Enabling MTP with `-np 5` grew the GDN recurrent-state cache 314 MiB → 1884 MiB, *after* every megabyte was budgeted. On hybrid models, spec-decoding rent is paid in F32 recurrent-state rows.
- **Load-time VRAM fit is a myth.** Configs ran fine at load then died mid-decode of a second user ("resource allocation failed"). Stress-test with 5 concurrent slots before trusting a config.
- **Warm the JIT cache before benchmarking.** Same config measured 3× faster once JIT was warm. Every number in this readme is measured, warm.
- **The nextn layer loads itself.** MTP mode loads an ~856 MiB draft layer onto the GPU regardless of what you ask. We stopped fighting it and made it the actual draft model.

## 📁 Layout

```
compose.yml        # llama-server + open-webui, all tuning lives here
start.sh           # up + restore caches
restart.sh         # save → down → up → restore
shutdown.sh        # save caches + down
cache-save.sh      # snapshot occupied slot KV caches to models/.cache/slots
cache-restore.sh   # restore them after boot
update-images.sh   # pull + force-recreate
models/            # GGUF files + slot cache checkpoints
```

*One RTX 2060. Six gigabytes. Don't tell it what it can't fit.* 🖥️🔥