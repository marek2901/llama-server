# llama-server: the 6 GB Laptop That Runs a 35B MoE Like a Mean Machine

One RTX 2060 (6 GB). One 8-core i7 laptop. One 36 GB Qwen4-35B-A3B hybrid MoE model.
**Though you'd never guess from the numbers it puts up.**

## What we ended up with

| Metric | Result |
|---|---|
| Generation | **~24 tok/s** with MTP speculative decoding (20.5–27.6 tok/s across tasks) |
| Draft acceptance | **0.60**, 2.2 tokens per verify step — on a GPU-draft, CPU-MoE split |
| Prefill | **~430 tok/s** on 4k-token prompts with `-ub 512` (was 323 at `-ub 320`) |
| Prompt cache | 8 slot checkpoints (545 MiB) restored from disk at boot, seconds later |
| Same-conversation turnaround | **~1–3 seconds to first token** on cache-hit turns (0.9–2.8 s measured) |
| Context | 131,072 unified tokens across 5 parallel slots |

## How it flexes its 6 gigabytes

The whole 36 GB model doesn't need to fit in VRAM — and neither does its vast MoE bulk.
**All attention + the GDN hybrid layers + the output layer live on GPU.
All 41 MoE layers live in pinned host RAM**, streamed by 8 threads while the GPU keeps
the hot path — attention, dense compute — fully resident at a crisp 96% utilization of the card.
No MoE layer survives on the GPU anymore: the MTP draft context reserves its own ~545 MiB
compute buffer, and that leaves zero VRAM for anything else. The ~11 GB `ple_key`/`ple_value`
engram tables (the second GGUF split) ride along in host RAM as well.

MTP is where it gets fun: the model **carries its own multi-token-prediction draft layer in
the main GGUF**, and it runs on the GPU — a speculative decoder living rent-free, NextN style.
No second model file, no draft straightjacket. Acceptance rate 0.60 means ~3 in 5 draft tokens
land for free.

Server-side, the context pool knows who's coming back: a **harness-to-OpenWebUI context
switch** used to cost a 50-second re-prefill. Now the server matches conversation prefixes
across slots, keeps two big working conversations resident simultaneously, and evicts nothing.
Headers cache, and cold conversations get snapshotted to disk and restored in seconds.

## The engineering war stories

This config survived a **week of VRAM archaeology** — on paper it should never have booted:

- **The 6× recurrent-state blowup.** Enabling MTP with `n-max 5` silently grew the GDN
  recurrent-state cache from 314 MiB to 1884 MiB — after we had budgeted literally every
  megabyte of a 6 GB card. First lesson: on hybrid models, spec-decoding rent is paid in
  recurrent-state rows, and F32, no discounts.
- **The nextn layer that ghosts.** MTP mode quietly loads an 856 MiB draft layer onto the GPU
  regardless of what you ask. We didn't fight it — we made it pay for itself by moving it
  to the GPU, fully, as the actual draft model.
- **The cuBLAS ambush.** `Load succeeded. Ran fine for a while. Died mid-decode of a second
  user with "the resource allocation failed."` Load-time VRAM fit is a myth. Every config
  went through 5-slot concurrent stress before earning its place in compose.yml.
- **The hypthread trap.** `-tb 16` at the wrong moment turned 175 tok/s of prefill into 7.
  With warm caches the fastest prefill we've measured is `-ub 512` — raising the ubatch
  from 320 to 512 amortizes the full ~28 GB CPU-MoE weight stream across more tokens per
  pass, +33% prefill for +120 MiB VRAM. 768 and 1024 OOM at MTP draft-context creation.
- **The JIT trap**, caught twice — the same config measured 3× faster once we learned to
  warm CUDA JIT caches before touching the stopwatch.

Every number above is measured, not estimated.

## Stack

- **llama.cpp** server-cuda (Nov 2026), draft-MTP speculative decoding, unified KV pool
- **Qwen4-35B-A3B** UD-Q4_K_XL, 36 GB (two-file split incl. engram tables), hybrid GDN
  architecture, all 41 MoE layers + `ple_key`/`ple_value` in host RAM
- **podman-compose**, two services, restart:unless-stopped, slot checkpointing,
  zero container OOM kills through all stress testing.

## Turn it on

```bash
./start.sh      # bring the stack up, restore cached conversations
./restart.sh    # save → down → up → restore
./shutdown.sh   # planned stop
```

*One RTX 2060. Six gigabytes. Don't tell it what it can't fit.*
