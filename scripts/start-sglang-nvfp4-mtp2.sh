#!/usr/bin/env bash
# Qwen4-35B-A3B NVFP4 + MTP-2 on SGLang PR 55182, DGX Spark GB10 (sm_121).
# Rust frontend via SGLANG_RUST_SERVER=1; Python scheduler underneath.
# Based on the SGLang Qwen4 cookbook, section 2.2 (NVFP4 on DGX Spark).
set -euo pipefail

VENV="${VENV:-$HOME/venvs/sglang}"
MODEL="${MODEL:-$HOME/models/qwen4-nvfp4}"
PORT="${PORT:-30000}"
CTX="${CTX:-1048576}"
MEM_FRACTION="${MEM_FRACTION:-0.72}"
STEPS="${STEPS:-1}"
DRAFTS="${DRAFTS:-2}"
KV_DTYPE="${KV_DTYPE:-fp8_e4m3}"
PLE_MODE="${PLE_MODE:-resident}"
PLE_DIR="${PLE_DIR:-$HOME/models/qwen4-ple}"
MULTIMODAL="${MULTIMODAL:-0}"

export SGLANG_RUST_SERVER=1
export TORCH_CUDA_ARCH_LIST="12.1"
export PYTORCH_CUDA_ALLOC_CONF="expandable_segments:True"
export CUDA_DEVICE_MAX_CONNECTIONS=1

[ -x "$VENV/bin/python" ] || { echo "missing venv: $VENV"; exit 1; }
[ -f "$MODEL/config.json" ] || { echo "missing model: $MODEL"; exit 1; }

# The Rust tokenizer prefers tokenizer.json. The native Qwen4 tokenizer is a
# tiktoken file, which the Rust loader rejects for model_type qwen4_moe; the
# checkpoint ships a HuggingFace tokenizer under tokenizer-compat/.
if [ -f "$MODEL/tokenizer-compat/tokenizer.json" ] && [ ! -e "$MODEL/tokenizer.json" ]; then
    ln -s tokenizer-compat/tokenizer.json "$MODEL/tokenizer.json"
    echo "linked $MODEL/tokenizer.json -> tokenizer-compat/tokenizer.json"
fi

if ss -ltn "sport = :$PORT" 2>/dev/null | grep -q LISTEN; then
    echo "port $PORT already in use"
    exit 1
fi

if [ "$PLE_MODE" = "file" ]; then
    mkdir -p "$PLE_DIR"
    PLE_ARGS=(--ple-offload-embedding --ple-offload-backend file --ple-offload-dir "$PLE_DIR")
    PLE_NOTE="file-backed at $PLE_DIR"
else
    PLE_ARGS=(--no-ple-offload-embedding)
    PLE_NOTE="resident in unified memory (official NVFP4 recipe)"
fi

echo "model: $MODEL"
echo "ple:   $PLE_NOTE"
if [ "$MULTIMODAL" = "1" ]; then
    MM_ARGS=()
else
    MM_ARGS=(--disable-multimodal)
fi
echo "port:  $PORT, ctx $CTX, MTP $STEPS/$DRAFTS, mem $MEM_FRACTION, kv $KV_DTYPE"

exec "$VENV/bin/python" -m sglang.launch_server \
    --model-path "$MODEL" \
    --trust-remote-code \
    --tp-size 1 \
    "${MM_ARGS[@]}" \
    --mem-fraction-static "$MEM_FRACTION" \
    --context-length "$CTX" \
    --kv-cache-dtype "$KV_DTYPE" \
    "${PLE_ARGS[@]}" \
    --qsa-indexer-dtype fp8_e4m3 \
    --linear-attn-prefill-backend flashinfer \
    --linear-attn-decode-backend flashinfer \
    --mamba-ssm-dtype bfloat16 \
    --speculative-algorithm NEXTN \
    --speculative-num-steps "$STEPS" \
    --speculative-eagle-topk 1 \
    --speculative-num-draft-tokens "$DRAFTS" \
    --reasoning-parser qwen4 \
    --tool-call-parser qwen4 \
    --host 0.0.0.0 \
    --port "$PORT" \
    --log-level info
