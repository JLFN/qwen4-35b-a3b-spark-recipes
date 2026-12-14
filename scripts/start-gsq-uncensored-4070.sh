#!/usr/bin/env bash
# 4070: Swift-Qwen4-35B-A3B GSQ-RCO IQ3_S + Heretic LoRA + DFlash2.
#
# Restarts the server on port 8096 with the same configuration as the clean
# script, and adds --lora on the target model. After the server reports
# ready, it verifies that the adapter is actually attached.
#
# The adapter edits 44 tensors in layers 18-39 (attn_output, ssm_out,
# ffn_down_shexp), all present in the GSQ-RCO IQ3_S file and all routed
# through build_lora_mm in the 4070 build.
#
# Pair:  start-gsq-clean.sh  (same model, no adapter)
set -Eeuo pipefail

DIR="${DIR:-/app/models/swift-gsq-rco}"
PORT="${PORT:-8096}"
LORA="${LORA:-/app/models/heretic/lora/Swift-Qwen4-35B-A3B-Uncensored-Heretic-LoRA.gguf}"
LOG="${LOG:-$DIR/server-gsq-uncensored.log}"

if [ ! -f "$LORA" ]; then
    echo "LoRA not found: $LORA" >&2
    echo "Download it with:" >&2
    echo "  hf download OS-Software/Swift-Qwen4-35B-A3B-Uncensored-Heretic-GGUF \\" >&2
    echo "      --include 'lora/*' --local-dir /app/models/heretic" >&2
    exit 1
fi

stop_old() {
    if pgrep -f "build-cuda/bin/llama-server" >/dev/null 2>&1; then
        pkill -f "build-cuda/bin/llama-server" || true
        for _ in $(seq 1 60); do
            pgrep -f "build-cuda/bin/llama-server" >/dev/null 2>&1 || return 0
            sleep 0.5
        done
        echo "old server did not stop" >&2
        exit 1
    fi
}

echo "restarting the server with the Heretic adapter"
echo "  lora: $LORA"
stop_old

setsid nohup env DIR="$DIR" PORT="$PORT" LOG="$LOG" LORA="$LORA" \
    "$DIR/start-gsq-dflash.sh" >/tmp/gsq-uncensored-launch.log 2>&1 < /dev/null &

for _ in $(seq 1 180); do
    if curl -sf -m 2 "http://127.0.0.1:$PORT/health" >/dev/null 2>&1; then
        break
    fi
    sleep 1
done

if ! curl -sf -m 3 "http://127.0.0.1:$PORT/health" >/dev/null 2>&1; then
    echo "server did not become ready" >&2
    tail -20 "$LOG" >&2
    exit 1
fi

echo
echo "=== adapter attached to the server ==="
if ! curl -sf -m 5 "http://127.0.0.1:$PORT/lora-adapters" | grep -q "Uncensored-Heretic-LoRA.gguf"; then
    echo "FAIL: the server is up but the adapter is not listed" >&2
    tail -20 "$LOG" >&2
    exit 1
fi

curl -s "http://127.0.0.1:$PORT/lora-adapters"
echo
echo
echo "ready: uncensored model on port $PORT, log $LOG"
echo "verify it is in the math by toggling the scale; see TEST-LORA-4070.md"
echo "switch back to the clean model with: $DIR/start-gsq-clean.sh"
