#!/usr/bin/env bash
# Start the Swift-Qwen4-35B-A3B Q8_0 target with the DFlash2 Q8 drafter on the
# DGX Spark. Stops a previous llama-server first.
#
# Flags are the measured recipe: q8_0 K/V, 1M context, three unified slots,
# DFlash2 n_max 7, p_min 0.5, cumulative cutoff 0.30, mmproj on the CPU, and
# the dense QSA mask path (LLAMA_KV_ROWS_DISABLE=1).
set -Eeuo pipefail

BIN="${BIN:-$HOME/llama-pr2-clean/build/bin/llama-server}"
MODEL="${MODEL:-$HOME/models/swift-official/Q8_0/Swift-Qwen4-35B-A3B-Q8_0-00001-of-00002.gguf}"
DRAFT="${DRAFT:-$HOME/models/qwen4-dflash2/qwen4-35b-a3b-dflash2-q8.gguf}"
MMPROJ="${MMPROJ:-$HOME/models/swift-official/mmproj-BF16.gguf}"

CTX="${CTX:-1048576}"
PARALLEL="${PARALLEL:-3}"
PORT="${PORT:-8000}"
MODEL_ID="${MODEL_ID:-Swift-Qwen4-35B-A3B}"
LOG="${LOG:-$HOME/swift-dflash-server.log}"

export Q4_DFLASH_P_CUM_MIN="${Q4_DFLASH_P_CUM_MIN:-0.30}"
export LLAMA_KV_ROWS_DISABLE="${LLAMA_KV_ROWS_DISABLE:-1}"

pid=$(pgrep -x llama-server || true)
if [ -n "$pid" ]; then
    echo "stopping llama-server pid $pid"
    kill -TERM $pid
    for _ in $(seq 1 40); do
        pgrep -x llama-server >/dev/null || break
        sleep 0.5
    done
fi

setsid nohup "$BIN" \
    -m "$MODEL" \
    --mmproj "$MMPROJ" --no-mmproj-offload \
    --model-draft "$DRAFT" \
    --spec-type draft-dflash2 \
    --spec-draft-n-max 7 --spec-draft-p-min 0.5 \
    -c "$CTX" -ctk q8_0 -ctv q8_0 \
    --parallel "$PARALLEL" --kv-unified \
    --batch-size 4096 --ubatch-size 2048 --cache-ram 8192 \
    --flash-attn on --lazy-mode on -ot per_layer_token_embd=CPU \
    --no-reasoning-preserve --jinja --metrics \
    -ngl 99 -t 20 \
    --host 0.0.0.0 --port "$PORT" --alias "$MODEL_ID" \
    > "$LOG" 2>&1 < /dev/null &

for _ in $(seq 1 120); do
    if curl -sf -m 2 "http://127.0.0.1:$PORT/health" >/dev/null 2>&1; then
        echo "ready: port $PORT, log $LOG"
        exit 0
    fi
    sleep 1
done

echo "server did not become ready, see $LOG" >&2
tail -20 "$LOG" >&2
exit 1
