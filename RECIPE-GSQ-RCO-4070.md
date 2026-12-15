# Swift-Qwen4-35B-A3B GSQ-RCO IQ3_S on the RTX 4070 SUPER

Measured 2026-12-14 on the local RTX 4070 SUPER (12 GB, sm_89, CUDA 13.3);
the pre-PR2 baseline in the measured section is from 2026-12-13.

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

    /app/models/swift-gsq-rco/start-gsq-pr2.sh start    production, 131072 ctx
    /app/models/swift-gsq-rco/start-gsq-clean.sh        no adapter, 32768 ctx
    /app/models/swift-gsq-rco/start-gsq-uncensored.sh   Heretic LoRA, scale 1.0

All three stop an existing server, start the configuration detached, wait for
`/health` and then verify through `/lora-adapters` that the adapter state is
what the script promises. The plain `start-gsq-dflash.sh` remains available as
the shared launcher and runs in the foreground.

Effective configuration:

    -m IQ3_S-00001-of-00002.gguf --ple ngram-Q8_0.gguf_file
    -c 131072 -ctk q8_0 -ctv q8_0
    -ngl 99 -cmoe --moe-cache-mib 6000
    --spec-type draft-dflash2 --spec-draft-n-max 7 --spec-draft-p-min 0.5
    --model-draft qwen4-35b-a3b-dflash2-q8.gguf
    -ub 1024 -t 10 --parallel 1
    --flash-attn on --lazy-mode on -ot per_layer_token_embd=CPU
    --mmproj mmproj-Qwen4-35B-A3B-BF16.gguf --no-mmproj-offload
    --no-reasoning-preserve --reasoning-effort xhigh --jinja
    Q4_DFLASH_P_CUM_MIN=0.30
    LLAMA_KV_ROWS_DISABLE=1

That is the start-gsq-pr2.sh configuration, which is what the server runs.
The plain start-gsq-clean.sh launcher keeps the smaller fixture: context
32768, MoE cache 5056 MiB and ubatch 512. Sampling is
not set on the server: the model card's temperature 1.0 and top_p 0.95 come
from the open-grok client config, and top_k 20, min_p 0.05, presence 0 and
repeat 1.0 come from the GGUF template defaults. The card requires reasoning
effort xhigh; the template default is high, so the launcher now passes the
flag explicitly.

With the 131072 context and the 6000 MiB cache the running server holds
11582 MiB of the 12282 MiB VRAM. The 32768-context fixture uses 8795 MiB.

## Measured

probe.py protocol, 128 greedy tokens, temperature 0, thinking off.

Current sm_89 build, /app/llama-pr2-master/build-cuda89 at 1b68152f5, with
context 131072, MoE cache 6000 MiB and ubatch 1024:

    code   202.44 tok/s decode   220.15 tok/s prefill   82.93% accept   4.92 per step
    prose  104.17 tok/s decode   228.82 tok/s prefill   62.35% accept   1.71 per step
    32K    85.02 tok/s decode   2158.57 tok/s prefill   63.64% accept   1.38 per step

The pre-PR2 build at /app/llama.cpp-qwen4/build-cuda with context 32768
measured 139.53 tok/s on code at 82.76 percent and 77.86 on prose at 60.26
percent, so the rebased tree raises code decode by 45 percent.

Image input works: a 64x64 red PNG answered "red" with 45 prompt tokens.

## Engine status

The sm_89 abort recorded in earlier revisions of this page is gone. The PR 2
tree at f3174e6b5 aborted on model load with an illegal CUDA memory access in
quantize_row_q8_1_cuda, called from ggml_cuda_mul_mat_vec_q during the
warm-up batch, with both UD-IQ4_XS and GSQ-RCO IQ3_S. The rebased tree at
1b68152f5 carries the memory fixes and serves this model on sm_89; the
measurements above come from it.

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
