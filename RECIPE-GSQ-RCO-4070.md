# Swift-Qwen4-35B-A3B GSQ-RCO IQ3_S on the RTX 4070 SUPER

Measured 2026-12-13 on the local RTX 4070 SUPER (12 GB, sm_89, CUDA 13.3).

Model: ukisai/Swift-Qwen4-35B-A3B-GSQ-RCO-GGUF, tier IQ3_S, shard 1 only,
plus the optional Q8_0 n-gram table via `--ple`. The 40.96 GB BF16 shard 2 is
not downloaded. Vision uses the shipped BF16 projector.

## Files

    /app/models/swift-gsq-rco/Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_S-00001-of-00002.gguf
    /app/models/swift-gsq-rco/ngram/Qwen4-35B-A3B-ngram-Q8_0.gguf_file
    /app/models/swift-gsq-rco/mmproj-Qwen4-35B-A3B-BF16.gguf
    /app/models/qwen4-fp8/DFLASH/qwen4-35b-a3b-dflash2-q8.gguf

SHA-256, all three match the repository SHA256SUMS:

    b1e11fac9c155611f1815ef5e7c1e5fc375a7864184326e544e711fa6b310de3  IQ3_S shard 1
    537fac733dd303202d4d13e517fd27eb0726b4e6452a45ae6540fa5db067ba0e  n-gram Q8_0
    93d26db1c905ea7fe0635cd85ff7622c477b94dc5d6fbe3f9926a14ad123d69a  mmproj BF16

## Start

    /app/models/swift-gsq-rco/start-gsq-clean.sh       no adapter
    /app/models/swift-gsq-rco/start-gsq-uncensored.sh  Heretic LoRA, scale 1.0

Both stop an existing server, start the configuration detached, wait for
`/health` and then verify through `/lora-adapters` that the adapter state is
what the script promises. The plain `start-gsq-dflash.sh` remains available as
the shared launcher and runs in the foreground.

Effective configuration:

    -m IQ3_S-00001-of-00002.gguf --ple ngram-Q8_0.gguf_file
    -c 32768 -ctk q8_0 -ctv q8_0
    -ngl 99 -cmoe --moe-cache-mib 5056
    --spec-type draft-dflash2 --spec-draft-n-max 7 --spec-draft-p-min 0.5
    --model-draft qwen4-35b-a3b-dflash2-q8.gguf
    -ub 512 -t 10 --parallel 1
    --flash-attn on --lazy-mode on -ot per_layer_token_embd=CPU
    --mmproj mmproj-Qwen4-35B-A3B-BF16.gguf --no-mmproj-offload
    --no-reasoning-preserve --reasoning-effort xhigh --jinja
    Q4_DFLASH_P_CUM_MIN=0.30
    LLAMA_KV_ROWS_DISABLE=1

start-gsq-pr2.sh overrides CTX to 131072 and MOE_CACHE to 6000. Sampling is
not set on the server: the model card's temperature 1.0 and top_p 0.95 come
from the open-grok client config, and top_k 20, min_p 0.05, presence 0 and
repeat 1.0 come from the GGUF template defaults. The card requires reasoning
effort xhigh; the template default is high, so the launcher now passes the
flag explicitly.

The model loads in about 14 seconds and uses 8795 MiB of the 12282 MiB
VRAM, leaving room for a larger context if needed.

## Measured

probe.py protocol, 128 greedy tokens, temperature 0, thinking off:

    code    139.53 tok/s   accept 82.76%   mean 4.00 tokens per step
    prose    77.86 tok/s   accept 60.26%   mean 1.58 tokens per step

Image input works: a 64x64 red PNG answered "red" with 45 prompt tokens.

## Engine caveat

The 4070 runs the pre-PR2 tree at /app/llama.cpp-qwen4/build-cuda. The PR #2
build at /app/llama-pr2-push/build-cuda89 (f3174e6b5) aborts on model load
with an illegal CUDA memory access in quantize_row_q8_1_cuda, called from
ggml_cuda_mul_mat_vec_q during the warm-up batch. It happens with both the
UD-IQ4_XS and the GSQ-RCO IQ3_S model, and disabling CUDA graphs and the
scheduler plan reuse does not avoid it. The same tree runs on the Spark
(sm_121), so the regression is specific to sm_89. Use the pre-PR2 build on
the 4070 until that kernel path is fixed.

## Uncensored variant (Heretic LoRA)

The OS-Software Heretic adapter is the same 44-tensor edit as their merged
model, applied at runtime on top of the IQ3_S weights. It touches only
`attn_output`, `ssm_out` and `ffn_down_shexp` in layers 18 to 39, all of
which exist in the GSQ-RCO file and all of which the 4070 build routes
through `build_lora_mm`, so the delta is applied rather than skipped.

LoRA file (200 MB):

    /app/models/heretic/lora/Swift-Qwen4-35B-A3B-Uncensored-Heretic-LoRA.gguf

Download:

    hf download OS-Software/Swift-Qwen4-35B-A3B-Uncensored-Heretic-GGUF \
        --include 'lora/*' --local-dir /app/models/heretic

Start, same DFlash2 configuration plus `--lora`:

    /app/models/swift-gsq-rco/start-gsq-uncensored.sh

`start-gsq-dflash.sh` now takes an optional LORA variable and appends
`--lora` when it is non-empty, so the uncensored run and the plain run share
one launcher. The alias, port, DFlash2 settings and KV types are unchanged.

Measured with the adapter at scale 1.0:

    code   153.81 tok/s   accept 84.55%   (104 of 123 drafts)
    prose   76.29 tok/s   accept 58.14%
    VRAM    8941 MiB of 12282 MiB

Baseline without the adapter on the same server was 139.53 tok/s at 82.76%
for code and 77.86 tok/s at 60.26% for prose, so the adapter costs about
146 MiB of VRAM and does not hurt acceptance.

The server log does not print an adapter line in this build, so verify the
adapter is live through the HTTP API:

    curl -s http://127.0.0.1:8096/lora-adapters

and functionally by toggling the scale, which changes greedy output:

    curl -s -X POST http://127.0.0.1:8096/lora-adapters \
        -H 'Content-Type: application/json' -d '[{"id":0,"scale":0.0}]'
    curl -s -X POST http://127.0.0.1:8096/lora-adapters \
        -H 'Content-Type: application/json' -d '[{"id":0,"scale":1.0}]'

The published refusal result (207 of 208 down to 3 of 208) belongs to the
merged model; the adapter's own published figure is a KL of 0.0456 and 0.0490
against Swift UD-Q4_K_XL. Expect close to the merged model, and verify on
your own prompts.

Revert to the plain model:

    /app/models/swift-gsq-rco/start-gsq-dflash.sh

Note: the 34.8K Promessi probe returns HTTP 400 on this server because the
context is 32768; raise CTX to run it.
