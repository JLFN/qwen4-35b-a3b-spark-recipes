# Swift Q8 + DFlash2: best measured setup

Measured 2026-12-13 on the NVIDIA DGX Spark (GB10), with the engine from
`llama.cpp-pr33695` plus the per-width graph cache and scheduler plan cache.

This is the fastest configuration measured on this machine so far. It uses the
official Swift-Qwen4-35B-A3B Q8_0 split as the target and the same Q8 DFlash2
drafter as the FP8 recipe.

## Files

Engine binary (patched tree):

    ~/llama.cpp-pr33695/build/bin/llama-server

Target (both shards, loaded from shard 1):

    ~/models/swift-official/Q8_0/Swift-Qwen4-35B-A3B-Q8_0-00001-of-00002.gguf
    ~/models/swift-official/Q8_0/Swift-Qwen4-35B-A3B-Q8_0-00002-of-00002.gguf

Drafter (same checkpoint as the FP8 recipe, SHA-256 prefix `09b547f9`):

    ~/models/qwen4-dflash2/qwen4-35b-a3b-dflash2-llamacpp.gguf

Vision projector (CPU, optional):

    ~/models/swift-official/mmproj-BF16.gguf

Scripts:

    ~/qwen4-fp8-llamacpp/start-best.sh            shared launcher
    ~/qwen4-fp8-llamacpp/start-best-swift.sh      Swift wrapper
    ~/qwen4-fp8-llamacpp/start-swift-clean.sh     Swift, no adapter
    ~/qwen4-fp8-llamacpp/start-swift-uncensored.sh Swift + Heretic LoRA
    ~/qwen4-fp8-llamacpp/speedtest-best.sh        probe + bench_ref

## Start

    ~/qwen4-fp8-llamacpp/start-best-swift.sh

The wrapper sets the Swift model, projector, model id and log, then execs the
shared launcher. The launcher stops an existing `llama-server`, starts the
configuration and waits for `/health`.

## Clean and uncensored

Two symmetric scripts, both restarting port 8000 and both self-checking:

    ~/qwen4-fp8-llamacpp/start-swift-clean.sh       no adapter, model id Swift-Qwen4-35B-A3B
    ~/qwen4-fp8-llamacpp/start-swift-uncensored.sh  Heretic LoRA, id Swift-Qwen4-35B-A3B-Heretic

The clean script clears `LORA` before starting, so an inherited environment
variable cannot switch the adapter on. The uncensored script verifies through
`/lora-adapters` that the adapter is attached and exits non-zero if it is not.
The adapter is applied at runtime and edits 44 Q8_0 tensors in layers 18-39
(attn_output, ssm_out, ffn_down_shexp), all present in the Swift Q8_0 shard.
Measured cost on the Spark: short code 134.67 down to 128.29 tok/s with
acceptance 91.23 down to 87.39 percent, and Promessi 34.8K 52.10 down to
41.42 tok/s, because the DFlash2 drafter does not carry the adapter.

Effective command:

    llama-server \
      -m swift-official/Q8_0/Swift-Qwen4-35B-A3B-Q8_0-00001-of-00002.gguf \
      -ngl 99 \
      -c 1048576 -ctk q8_0 -ctv q8_0 \
      --parallel 3 --kv-unified \
      --batch-size 4096 --ubatch-size 2048 \
      --cache-ram 8192 \
      --flash-attn on \
      --lazy-mode on -ot per_layer_token_embd=CPU \
      --spec-type draft-dflash2 \
      --spec-draft-n-max 7 \
      --spec-draft-p-min 0.5 \
      --model-draft qwen4-dflash2/qwen4-35b-a3b-dflash2-llamacpp.gguf \
      -t 20 \
      --host 0.0.0.0 --port 8000 --alias Swift-Qwen4-35B-A3B \
      --no-reasoning-preserve --jinja --metrics \
      --mmproj swift-official/mmproj-BF16.gguf --no-mmproj-offload

`Q4_DFLASH_P_CUM_MIN=0.30`, the compiled default, is set explicitly. The PLE
warm switch `Q4_PLE_WARM` is unset; the cold/warm A/B showed no gain.

## Speed test

    ~/qwen4-fp8-llamacpp/speedtest-best.sh

It runs `probe.py` (short code, short prose, 34.8K Promessi) and
`bench_ref.py` (400-token code and prose), then prints the medians.

## Measured results

probe.py, 128-token decode, temperature 0:

    code         130.97 tok/s   accept 88.03%   mean 5.12   prefill 292 tok/s
    prose         54.41 tok/s   accept 56.82%   mean 1.64   prefill 295 tok/s
    promessi_32k  44.81 tok/s   accept 54.41%   mean 1.41   prefill 2052 tok/s

bench_ref.py, 400-token decode:

    code         120.80 tok/s   accept 77.4%   5.26 tok/step
    prose         57.09 tok/s   accept 56.8%   1.72 tok/step

Artifacts on the Spark:

    ~/qwen4-opt-20261213/best-swift/20261213-192550/

For comparison, the same engine and drafter on the FP8 Q8_0 target measured
98.14 code and 42.58 prose on probe.py, and 98.67 code and 40.50 prose on
bench_ref. The Swift target is substantially faster on this machine.

## Correctness status

The engine's graph-cache and plan-cache work was verified byte-for-byte on the
FP8 target: parity on short code, short prose and 34.8K Promessi, plus an
eager-mode (`GGML_CUDA_DISABLE_GRAPHS=1`) 34.8K comparison with 469 of 469
identical tokens, and `test-backend-ops` passed 3944 of 3944.

The Swift Q8 run above measured throughput and acceptance; a separate
byte-for-byte output comparison for the Swift target was not part of that run.
The scheduler change is target-independent, but if this recipe is published,
run one greedy output comparison against an unpatched build first.

## Engine patch

The working diff is backed up at:

    /data/Qwen4/backups/qwen4-engine-20261213/q4engine/qwen4-engine-20261213.patch

against `llama.cpp-pr33695` HEAD `a659fb2e6`. It touches 19 files: the
scheduler plan capture and reuse in `ggml-backend`, the per-width CUDA graph
cache in `ggml-cuda`, the hybrid-index k-pool scratch, the qwen4exp PLE
prefetch and row cache, and the DFlash2 graph input changes.

## Notes

- The same DFlash2 drafter is used for both the FP8 and Swift targets. The
  Swift target accepts 88 percent of drafted tokens on code, which is why the
  decode rate is higher.
- `Q4_PLE_WARM=1` is implemented but off by default. On this host it changed
  nothing: `MADV_WILLNEED` returned asynchronously, buff/cache stayed at about
  45.6 GiB, and cold versus warm decode was within noise.
- The Unsloth UD-IQ4_XS test on the RTX 4070 is a separate setup and is not
  part of this recipe.

## PR #2 follow-up

The PR #2 tree (upstream PR 33695 plus JLFN PR #2,
https://github.com/JLFN/llama.cpp/pull/2) with the scheduler and
graph-cache work was measured against the tree above. With the fused K/V
row-list path disabled it is the fastest configuration measured on this
machine:

| build | short code | short prose | 34.8K Promessi |
| --- | --- | --- | --- |
| PR #2 + agy, row lists on | 124.66 / 80.31 | 55.29 / 53.12 | 49.91 / 59.46 |
| PR #2 + agy, LLAMA_KV_ROWS_DISABLE=1 | 134.98 / 91.23 | 57.35 / 56.12 | 53.72 / 69.62 |

Decode tok/s and acceptance percent. The row-list path changes the draft
probabilities and even the greedy continuation; the dense mask path is both
faster and the reference fallback here. The launcher exports
`LLAMA_KV_ROWS_DISABLE=1` by default. See PR2-ACCEPTANCE-FINDING.md for the
ablation, the repeat run and the per-stream hnorm patch.

