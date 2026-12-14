#!/usr/bin/env bash
# Spark: Swift-Qwen4-35B-A3B Q8_0 split + Heretic LoRA + DFlash2.
#
# Restarts the server on port 8000 with the same engine, context, slots and
# DFlash2 settings as start-best-swift.sh, and adds --lora. After the server
# reports ready, the script verifies that the adapter is actually attached.
#
# The adapter edits 44 tensors in layers 18-39 (attn_output, ssm_out,
# ffn_down_shexp), all Q8_0 in the Swift Q8_0 file and all routed through
# build_lora_mm in the f3174e6b5 tree.
#
# Usage:   ~/qwen4-fp8-llamacpp/start-best-swift-lora.sh
# Revert:  ~/qwen4-fp8-llamacpp/start-best-swift.sh
set -Eeuo pipefail

PORT="${PORT:-8000}"
LORA="${LORA:-$HOME/models/heretic/lora/Swift-Qwen4-35B-A3B-Uncensored-Heretic-LoRA.gguf}"

if [ ! -f "$LORA" ]; then
    echo "LoRA not found: $LORA" >&2
    echo "Download it with:" >&2
    echo "  hf download OS-Software/Swift-Qwen4-35B-A3B-Uncensored-Heretic-GGUF \\" >&2
    echo "      --include 'lora/*' --local-dir $HOME/models/heretic" >&2
    exit 1
fi

export LORA
export MODEL="${MODEL:-$HOME/models/swift-official/Q8_0/Swift-Qwen4-35B-A3B-Q8_0-00001-of-00002.gguf}"
export MMPROJ="${MMPROJ:-$HOME/models/swift-official/mmproj-BF16.gguf}"
export MODEL_ID="${MODEL_ID:-Swift-Qwen4-35B-A3B-Heretic}"
export LOG="${LOG:-$HOME/qwen4-opt-20261213/best/swift-heretic-server.log}"

echo "restarting the server with the Heretic adapter"
echo "  model: $MODEL"
echo "  lora:  $LORA"
echo "  log:   $LOG"

# start-best.sh stops any running llama-server, starts the new one and waits
# for /health, so this call returns only when the model is serving.
"$HOME/qwen4-fp8-llamacpp/start-best.sh"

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
echo "=== model ==="
curl -s "http://127.0.0.1:$PORT/v1/models" | python3 -c 'import json,sys; d=json.load(sys.stdin); print(d["models"][0]["name"])'

echo
echo "ready. To prove the adapter is in the math, toggle the scale and send"
echo "the same prompt at 0.0 and 1.0; the outputs must differ:"
echo "  curl -s -X POST http://127.0.0.1:$PORT/lora-adapters -H 'Content-Type: application/json' -d '[{\"id\":0,\"scale\":0.0}]'"
echo "  curl -s -X POST http://127.0.0.1:$PORT/lora-adapters -H 'Content-Type: application/json' -d '[{\"id\":0,\"scale\":1.0}]'"
echo
echo "revert with: $HOME/qwen4-fp8-llamacpp/start-best-swift.sh"
