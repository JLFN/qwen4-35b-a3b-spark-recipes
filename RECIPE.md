# Engineering recipe: Qwen4-35B-A3B Q8_0 on a DGX Spark

This is the detailed record for the llama.cpp path. It supersedes the earlier
SGLang notes, which were removed.

## Host and toolchain

- DGX Spark, GB10, 121 GB unified, sm_121, Ubuntu 24.04 aarch64.
- Driver 580.196.07, CUDA 13.0.88, gcc 13.3.0, cmake 3.28.3.
- llama.cpp built at PR 33695, commit a659fb2, build 12995, Release.

## Artifacts

- Target: Qwen4-35B-A3B FP8 converted to Q8_0 GGUF, 77 GB.
- Drafter: RadixArk Qwen4-35B-A3B-Dflash2 converted to Q8_0 GGUF, 431 MB,
  81 tensors, architecture dflash, target_layers 20/24/28/32/36, tokenizer
  pre qwen4, no output.weight, so it borrows the target output projection.
- Alternative: the same drafter with BF16 selector codebooks, 550 MB, and a
  fully BF16 drafter, 765 MB, both slower in practice.
- MTP heads: Q8_0, 2.0 GB, and Q4_K output projection, 1.75 GB.

## Build

    cd llama.cpp-pr33695
    export PATH=/usr/local/cuda/bin:$PATH
    cmake -S . -B build \
      -DGGML_CUDA=ON \
      -DCMAKE_CUDA_ARCHITECTURES=121 \
      -DLLAMA_CURL=OFF \
      -DCMAKE_BUILD_TYPE=Release
    cmake --build build -j20 --target llama-server

ggml's CMakeLists rewrites 121 to 121a automatically, so no extra arch flag is
needed. FA_ALL_QUANTS has no effect here because q8_0-by-q8_0 attention is
compiled by default, and FORCE_MMQ is dead code on GB10 because
turing_mma_available returns before the define.

## The attn_mix requirement

Upstream llama.cpp fed the drafter the mean of Qwen4's hyper-connection
streams. The RadixArk checkpoint was trained on attn_mix.cur, the input to
attention, captured at five target layers. PR 33695 captures the right tensor.
Measured at n_max 5, p_min 0.3: 68.2 tok/s at 59.3 percent without the tap,
84.10 at 75.8 percent with it. The server log confirms:

    DFlash target layer input = attn_mix (checkpoint fallback)
    block_size=8, mask_token_id=248077, n_extract=5

## The cumulative draft cutoff

File: common/speculative.cpp, in the DFlash2 draft loop. The per-position
p_min check is kept; in addition, each position's top-1 probability is
multiplied into cum_p and the loop stops when cum_p falls below
Q4_DFLASH_P_CUM_MIN, default 0.30, with 0 disabling it. A rejection anywhere
in the block invalidates the rest, which the per-position check alone does not
model.

Patch: patches/q4-dflash2-cum.patch. It also exists in the public fork at
github.com/JLFN/llama.cpp, branch qwen4-spark-dflash2.

Measured with the cutoff: 96.04 tok/s on code at 82.3 percent acceptance,
against 95.23 at 81.2 percent without. Prose improves from 37.0 at 51.0
percent to 39.17 at 60.9 percent. The cutoff keeps depth 7 on confident code
and shortens prose to about three or four drafts.

## Server flags

    llama-server \
      -m Qwen4-35B-A3B-FP8-Q8_0.gguf \
      --model-draft qwen4-35b-a3b-dflash2-q8.gguf \
      --spec-type draft-dflash2 \
      --spec-draft-n-max 7 --spec-draft-p-min 0.5 \
      -c 1048576 -ctk q8_0 -ctv q8_0 \
      --parallel 3 --kv-unified \
      --batch-size 4096 --ubatch-size 2048 \
      --flash-attn on --lazy-mode on -ot per_layer_token_embd=CPU \
      -ngl 99 -t 20 --host 0.0.0.0 --port 8000

Set Q4_DFLASH_P_CUM_MIN=0.30 in the server environment.

## Measured results

Code prompt, temperature 0, one stream: 96.04 tok/s at n_max 7, p_min 0.5,
cutoff 0.30. The context sweep, generation and prefill tok/s:

- 1823: 85.57 / 549 (cold start)
- 7143: 85.70 / 2140
- 28312: 85.77 / 2133
- 112985: 71.57 / 1975

HumanEval+ with the model card's non-thinking sampling, 164 problems, n=1:
89.6 percent HumanEval, 86.0 percent HumanEval+, 4.69 seconds per problem.
The target-only baseline is 89.6 / 84.8 at 11.20 seconds, so DFlash2 is 2.39x
faster with equal accuracy within sampling noise.

Promessi Sposi, 128 greedy tokens, 34.8K context: 27.6 tok/s decode and 2037
tok/s prefill, against 34.2 / 1903 for MTP-2 Q4 and 31.4 / 1901 for MTP-2 Q8.
DFlash2 leads prefill by 5 to 7 percent but loses prose decode to the shallow
MTP head.

## Known open work

- The target context keeps one output graph slot, and CUDA graphs are keyed by
  shape with a two-hit warmup. Variable verify widths cause graph thrashing on
  prose. The fix is a per-width graph cache and separate draft slots.
- The QSA layers dequantize the full q8_0 KV to F16 whenever the verify width
  exceeds 2, which costs at long context. Passing compacted kv_rows or
  extending the VEC kernel would fix it.
- PLE is about 40 GB and sits on the CPU with lazy mode. Moving both token_embd
  and PLE to the GPU collapses the split but is tight at 1M and three slots.
- The borrowed Q8_0 output head is 540 MB per step; a draft-private Q4_K head
  would save about 1.15 ms per step, roughly 2 percent.

## Reproduce

1. Download the target and the Q8 drafter from
   huggingface.co/Jlfn/Qwen4-35B-A3B-FP8-GGUF.
2. Build llama.cpp at PR 33695 as above.
3. Apply patches/q4-dflash2-cum.patch to common/speculative.cpp.
4. Rebuild, start with the flags above, and set Q4_DFLASH_P_CUM_MIN=0.30.
5. Validate with a code prompt and a short chat request; the server reports
   the attn_mix fallback in its log.

## Caveats

- PR 33695 is open and unmerged; pin the commit.
- q8_0 K/V is an 8-bit context cache, chosen to fit 1M tokens.
- Single-sample HumanEval at temperature 0.7 has sampling variance.
- BF16 drafters are slower; the doubled traffic outweighs the acceptance gain.
