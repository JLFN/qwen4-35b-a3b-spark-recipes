#!/usr/bin/env bash
# Qwen4-35B-A3B FP8 Q8_0 + DFlash2 on the DGX Spark GB10.
#
# This is the exact configuration behind the card: the PR #2 engine at
# f3174e6b5, 1M context, q8_0 K/V, three unified slots, the DFlash2 Q8
# drafter, the dense QSA path and the PLE table on the CPU.
#
# Expected on the published file: short code 95.8 tok/s at 83.1 percent,
# short prose 40.7 at 56.1, Promessi 34.8K 27.6 at 37.7, 1M prefill 809.7
# tok/s with a 1225 s time to first token.
set -Eeuo pipefail

BIN="${BIN:-$HOME/llama-pr2-clean/build/bin/llama-server}"
MODEL="${MODEL:-$HOME/models/Qwen4-35B-A3B-FP8-Q8_0.gguf}"
DRAFT="${DRAFT:-$HOME/models/qwen4-dflash2/qwen4-35b-a3b-dflash2-llamacpp.gguf}"
MMPROJ="${MMPROJ:-$HOME/models/qwen4-recipe/mmproj-F16.gguf}"
PORT="${PORT:-8000}"
CTX="${CTX:-1048576}"
THREADS="${THREADS:-20}"
MODEL_ID="${MODEL_ID:-Qwen4-35B-A3B}"
LOG="${LOG:-$HOME/qwen4-opt-20261213/best/fp8-server.log}"

export Q4_DFLASH_P_CUM_MIN="${Q4_DFLASH_P_CUM_MIN:-0.30}"
export LLAMA_KV_ROWS_DISABLE="${LLAMA_KV_ROWS_DISABLE:-1}"

if pgrep -x llama-server >/dev/null; then
    pkill -x llama-server || true
    for _ in $(seq 1 60); do pgrep -x llama-server >/dev/null || break; sleep 0.5; done
fi

mkdir -p "$(dirname "$LOG")"
setsid nohup "$BIN" \
    -m "$MODEL" -ngl 99 \
    -c "$CTX" -ctk q8_0 -ctv q8_0 \
    --parallel 3 --kv-unified \
    --batch-size 4096 --ubatch-size 2048 --cache-ram 8192 \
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

for _ in $(seq 1 180); do
    if curl -sf -m 2 "http://127.0.0.1:$PORT/health" >/dev/null; then
        echo "ready: port $PORT, log $LOG"
        exit 0
    fi
    sleep 1
done
echo "server did not become ready in 180s" >&2
tail -20 "$LOG" >&2
exit 1
