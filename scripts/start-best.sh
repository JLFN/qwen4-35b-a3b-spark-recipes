#!/usr/bin/env bash
# Best measured Qwen4-35B-A3B-FP8 Q8_0 + DFlash2 setup (2026-12-13).
# Engine: llama.cpp-pr33695 with per-width graph cache and scheduler plan cache.
# Expected (probe.py, 128 tok): 98.1 code, 42.6 prose, 30.3 at 34.8K;
# bench_ref 400 tok: 98.7 code, 40.5 prose. Acceptance unchanged.
set -Eeuo pipefail

BIN="${BIN:-$HOME/llama.cpp-pr33695/build/bin/llama-server}"
MODEL="${MODEL:-$HOME/models/Qwen4-35B-A3B-FP8-Q8_0.gguf}"
DRAFT="${DRAFT:-$HOME/models/qwen4-dflash2/qwen4-35b-a3b-dflash2-llamacpp.gguf}"
MMPROJ="${MMPROJ:-$HOME/models/qwen4-recipe/mmproj-F16.gguf}"
PORT="${PORT:-8000}"
CTX="${CTX:-1048576}"
THREADS="${THREADS:-20}"
MODEL_ID="${MODEL_ID:-Qwen4-35B-A3B}"
LOG="${LOG:-$HOME/qwen4-opt-20261213/best-server.log}"

# Documented DFLASH cumulative cutoff; 0.30 is also the compiled default.
export Q4_DFLASH_P_CUM_MIN="${Q4_DFLASH_P_CUM_MIN:-0.30}"
# The fused K/V row-list path changes draft probabilities and the greedy
# continuation on this model; the dense mask path is faster here. Any value
# disables it, unset to use row lists, setting 0 does not re-enable. See
# PR2-ACCEPTANCE-FINDING.md.
export LLAMA_KV_ROWS_DISABLE="${LLAMA_KV_ROWS_DISABLE:-1}"
unset Q4_PLE_WARM 2>/dev/null || true

if pgrep -x llama-server >/dev/null; then
    pkill -x llama-server || true
    for _ in $(seq 1 60); do pgrep -x llama-server >/dev/null || break; sleep 0.5; done
fi

mkdir -p "$(dirname "$LOG")"
setsid nohup "$BIN" \
    -m "$MODEL" -ngl 99 \
    -c "$CTX" -ctk q8_0 -ctv q8_0 \
    --parallel 3 --kv-unified \
    --batch-size 4096 --ubatch-size 2048 \
    --cache-ram 8192 \
    --flash-attn on \
    --lazy-mode on -ot per_layer_token_embd=CPU \
    --spec-type draft-dflash2 \
    --spec-draft-n-max 7 \
    --spec-draft-p-min 0.5 \
    --model-draft "$DRAFT" \
    -t "$THREADS" \
    --host 0.0.0.0 --port "$PORT" --alias "$MODEL_ID" \
    --no-reasoning-preserve --jinja --metrics \
    --mmproj "$MMPROJ" --no-mmproj-offload \
    > "$LOG" 2>&1 < /dev/null &

for _ in $(seq 1 120); do
    if curl -sf -m 2 "http://127.0.0.1:$PORT/health" >/dev/null; then
        echo "ready: port $PORT, log $LOG"
        exit 0
    fi
    sleep 1
done
echo "server did not become ready in 120s" >&2
tail -20 "$LOG" >&2
exit 1
