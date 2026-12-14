#!/usr/bin/env bash
# Spark: Swift-Qwen4-35B-A3B Q8_0 split + DFlash2, WITHOUT the Heretic LoRA.
#
# This is the clean model. It restarts the server on port 8000 with the same
# engine, 1M context, three slots and DFlash2 settings as the uncensored
# script, and explicitly clears LORA so an inherited environment variable
# cannot switch it on by accident.
#
# Pair:  start-swift-uncensored.sh  (same model, Heretic adapter at scale 1.0)
set -Eeuo pipefail

unset LORA

PORT="${PORT:-8000}"
# The benchmarked engine is the PR #2 branch at f3174e6b5, not the old pr33695 default.
export BIN="${BIN:-$HOME/llama-pr2-clean/build/bin/llama-server}"
export MODEL="${MODEL:-$HOME/models/swift-official/Q8_0/Swift-Qwen4-35B-A3B-Q8_0-00001-of-00002.gguf}"
export MMPROJ="${MMPROJ:-$HOME/models/swift-official/mmproj-BF16.gguf}"
export MODEL_ID="${MODEL_ID:-Swift-Qwen4-35B-A3B}"
export LOG="${LOG:-$HOME/qwen4-opt-20261213/best/swift-clean-server.log}"

echo "restarting the server without the Heretic adapter"
echo "  model: $MODEL"
echo "  log:   $LOG"

# start-best.sh stops any running llama-server, starts the new one and waits
# for /health, so this call returns only when the model is serving.
"$HOME/qwen4-fp8-llamacpp/start-best.sh"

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
echo "=== model ==="
curl -s "http://127.0.0.1:$PORT/v1/models" | python3 -c 'import json,sys; d=json.load(sys.stdin); print(d["models"][0]["name"])'

echo
echo "ready: clean model on port $PORT"
echo "switch to the uncensored model with: $HOME/qwen4-fp8-llamacpp/start-swift-uncensored.sh"
