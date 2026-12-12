#!/usr/bin/env bash
# Qwen4-35B-A3B NVFP4 + MTP-2 on SGLang day-zero (PR 55182), DGX Spark GB10.
# Rust frontend via SGLANG_RUST_SERVER=1; Python scheduler underneath.
# Recipe: SGLang Qwen4 cookbook, section 2.2 (NVFP4 on DGX Spark).
set -euo pipefail

VENV="${VENV:-$HOME/venvs/sglang}"
MODEL="${MODEL:-$HOME/models/qwen4-nvfp4}"
PORT="${PORT:-30000}"
CTX="${CTX:-1048576}"
MEM_FRACTION="${MEM_FRACTION:-0.72}"
STEPS="${STEPS:-1}"
DRAFTS="${DRAFTS:-2}"
SPEC_MODE="${SPEC_MODE:-nextn}"
DRAFT="${DRAFT:-$HOME/models/qwen4-dflash2-src}"
BLOCK="${BLOCK:-8}"
DRAFT_KV="${DRAFT_KV:-fp8_e4m3}"
DISABLE_DECODE_GRAPH="${DISABLE_DECODE_GRAPH:-0}"
KV_DTYPE="${KV_DTYPE:-fp8_e4m3}"
PLE_MODE="${PLE_MODE:-resident}"
PLE_DIR="${PLE_DIR:-$HOME/models/qwen4-ple}"
MULTIMODAL="${MULTIMODAL:-1}"

export SGLANG_RUST_SERVER=1
export TORCH_CUDA_ARCH_LIST="12.1"
export PYTORCH_CUDA_ALLOC_CONF="expandable_segments:True"
export CUDA_DEVICE_MAX_CONNECTIONS=1

[ -x "$VENV/bin/python" ] || { echo "missing venv: $VENV"; exit 1; }
[ -f "$MODEL/config.json" ] || { echo "missing model: $MODEL"; exit 1; }

if ss -ltn "sport = :$PORT" | grep -q LISTEN; then
    echo "port $PORT already in use"
    exit 1
fi

if [ "$PLE_MODE" = "file" ]; then
    mkdir -p "$PLE_DIR"
    PLE_ARGS=(--ple-offload-embedding --ple-offload-backend file --ple-offload-dir "$PLE_DIR")
    PLE_NOTE="file-backed on fast NVMe at $PLE_DIR"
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
if [ "$SPEC_MODE" = "dflash" ]; then
    SPEC_ARGS=(--speculative-algorithm DFLASH
               --speculative-draft-model-path "$DRAFT"
               --speculative-dflash-block-size "$BLOCK"
               --speculative-draft-kv-cache-dtype "$DRAFT_KV")
    SPEC_NOTE="DFLASH block $BLOCK, draft kv $DRAFT_KV"
else
    SPEC_ARGS=(--speculative-algorithm NEXTN
               --speculative-num-steps "$STEPS"
               --speculative-eagle-topk 1
               --speculative-num-draft-tokens "$DRAFTS")
    SPEC_NOTE="NEXTN ${STEPS}/${DRAFTS}"
fi
if [ -f "$MODEL/tokenizer-compat/chat_template.jinja" ]; then
    CHAT_ARGS=(--chat-template "$MODEL/tokenizer-compat/chat_template.jinja")
else
    CHAT_ARGS=()
fi
if [ "$DISABLE_DECODE_GRAPH" = "1" ]; then
    GRAPH_ARGS=(--disable-decode-cuda-graph)
else
    GRAPH_ARGS=()
fi
echo "port:  $PORT, ctx $CTX (native 1M), $SPEC_NOTE, mem $MEM_FRACTION, kv $KV_DTYPE"

exec "$VENV/bin/python" -m sglang.launch_server \
    --model-path "$MODEL" \
    --trust-remote-code \
    --tp-size 1 \
    "${MM_ARGS[@]}" \
    "${CHAT_ARGS[@]}" \
    "${GRAPH_ARGS[@]}" \
    --mem-fraction-static "$MEM_FRACTION" \
    --context-length "$CTX" \
    --kv-cache-dtype "$KV_DTYPE" \
    "${PLE_ARGS[@]}" \
    --qsa-indexer-dtype fp8_e4m3 \
    --linear-attn-prefill-backend flashinfer \
    --linear-attn-decode-backend flashinfer \
    --mamba-ssm-dtype bfloat16 \
    "${SPEC_ARGS[@]}" \
    --reasoning-parser qwen4 \
    --tool-call-parser qwen4 \
    --host 0.0.0.0 \
    --port "$PORT" \
    --log-level info
