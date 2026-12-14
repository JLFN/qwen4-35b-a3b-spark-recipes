#!/usr/bin/env bash
# 4070: Swift-Qwen4-35B-A3B GSQ-RCO IQ3_S + DFlash2, WITHOUT the Heretic LoRA.
#
# Restarts the server on port 8096 with the same configuration as the
# uncensored script, and explicitly clears LORA so an inherited environment
# variable cannot switch it on by accident.
#
# Pair:  start-gsq-uncensored.sh  (same model, Heretic adapter at scale 1.0)
set -Eeuo pipefail

DIR="${DIR:-/app/models/swift-gsq-rco}"
PORT="${PORT:-8096}"
LOG="${LOG:-$DIR/server-gsq-clean.log}"

unset LORA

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

echo "restarting the server without the Heretic adapter"
stop_old

setsid nohup env DIR="$DIR" PORT="$PORT" LOG="$LOG" \
    "$DIR/start-gsq-dflash.sh" >/tmp/gsq-clean-launch.log 2>&1 < /dev/null &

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
echo "=== adapter list (expected empty) ==="
A="$(curl -s -m 5 "http://127.0.0.1:$PORT/lora-adapters")"
echo "$A"
case "$A" in
    *"Uncensored-Heretic"*)
        echo "FAIL: an adapter is still attached" >&2
        exit 1
        ;;
esac

echo
echo "ready: clean model on port $PORT, log $LOG"
echo "switch to the uncensored model with: $DIR/start-gsq-uncensored.sh"
