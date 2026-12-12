# Qwen4-35B-A3B on a DGX Spark: DFlash2 and NVFP4 recipes

Reproducible recipes for running Qwen4-35B-A3B on a single NVIDIA DGX Spark
(GB10, 128 GB unified memory, sm_121). Two paths are documented:

- llama.cpp with the RadixArk DFlash2 Q8 draft and PR 33695's attn_mix tap.
  This path is measured: 95.23 tok/s at concurrency 1 on a code prompt,
  81.2 percent draft acceptance.
- SGLang day-zero (PR 55182) with the RadixArk NVFP4 checkpoint, MTP-2, the
  Rust HTTP frontend, full 1M context and an FP8 KV cache. This path is
  documented and build-verified; its benchmark is pending.

The key finding on the llama.cpp path: upstream fed the draft model the mean
of Qwen4's hyper-connection streams, but the RadixArk checkpoint was trained
on attn_mix.cur. PR 33695 captures attn_mix at each target tap. At the same
draft count this moved acceptance from 59.3 to 75.8 percent and decode from
68.2 to 84.1 tok/s.

## Measured results, llama.cpp, Q8_0 target, Q8 DFlash2 draft

Harness: 400-token code prompt, temperature 0, median of three, one stream.

| Build | Drafts | p_min | Decode tok/s | Acceptance |
| --- | ---: | ---: | ---: | ---: |
| upstream master | 5 | 0.30 | 68.2 | 59.3% |
| PR 33695 | 5 | 0.30 | 84.10 | 75.8% |
| PR 33695 | 7 | 0.30 | 93.73 | 70.2% |
| PR 33695 | 7 | 0.50 | 95.23 | 81.2% |
| PR 33695 | 7 | 0.70 | 88.22 | 89.4% |

Best code setting: n_max 7, p_min 0.5. Prose does not improve with DFlash2
(about 37 tok/s).

## Measured results, SGLang NVFP4, MTP-2

Same code prompt, temperature 0, one stream, native 1M context, fp8_e4m3 KV,
prose and code via the Rust frontend.

| Path | Decode tok/s | MTP acceptance |
| --- | ---: | ---: |
| SGLang NVFP4 MTP-2 (1 step, 2 drafts) | 56.06 | 2.0 of 2, 100% |
| llama.cpp Q8 DFlash2, n_max 7, p_min 0.5 | 95.23 | 81.2% |

The NVFP4 target halves expert weight traffic, but on one GB10 the SGLang
step cost is higher than the llama.cpp DFlash2 verify path. The official
MTP 3/1/4 configuration is the next measurement. Vision is verified on the
SGLang path: a 112x112 red PNG returned "red" with 102 prompt tokens through
the Rust frontend and Rust multimodal pipeline.

## Repository layout

    RECIPE.md                              full engineering recipe
    scripts/setup-llamacpp-pr33695.sh      build llama.cpp at PR 33695, sm_121
    scripts/start-llamacpp-dflash2.sh      serve the Q8 target with the Q8 draft
    scripts/setup-sglang-qwen4.sh          build SGLang at PR 55182, Rust 1.100.1
    scripts/start-sglang-nvfp4-mtp2.sh     serve NVFP4 with MTP-2 and 1M FP8 KV

## Quick start, llama.cpp path

    ./scripts/setup-llamacpp-pr33695.sh
    export TARGET=$HOME/models/Qwen4-35B-A3B-FP8-Q8_0.gguf
    export DRAFT=$HOME/models/qwen4-dflash2/qwen4-35b-a3b-dflash2-llamacpp.gguf
    ./scripts/start-llamacpp-dflash2.sh

The draft is RadixArk/Qwen4-35B-A3B-Dflash2 converted to GGUF with the SGLang
converter, arch dflash, 81 tensors, Q8_0 matrices, target_layers
20/24/28/32/36, tokenizer pre qwen4.

## Quick start, SGLang path

    ./scripts/setup-sglang-qwen4.sh
    hf download RadixArk/Qwen4-35B-A3B-NVFP4 \
      --local-dir "$HOME/models/qwen4-nvfp4"
    ./scripts/start-sglang-nvfp4-mtp2.sh

The SGLang launcher sets SGLANG_RUST_SERVER=1, MTP-2 (1 step, 2 draft tokens),
native 1M context, fp8_e4m3 KV, and the cookbook's DGX Spark NVFP4 flags.

## Requirements

- DGX Spark GB10 or another sm_121 Blackwell device.
- CUDA toolkit 13.0 with nvcc, cmake 3.28 or newer, gcc 13.
- Python 3.11 or newer.
- Rust 1.100.1 and cargo for the SGLang source build.
- About 60 GB free for the NVFP4 checkpoint, 82 GB for the Q8_0 GGUF target.

## Status and caveats

- PR 33695 and PR 55182 are open, unmerged pull requests. The recipes pin
  their heads. Keep the pinned commits when reproducing.
- The SGLang 1.0.0 tag cannot load this checkpoint: it defines
  _try_load_qwen4_config but never calls it, so AutoConfig rejects model_type
  qwen4_moe. PR 55182 fixes the call site. Use the PR.
- SGLang has no Q8_0 KV cache. The 8-bit context equivalent is fp8_e4m3.
- DFlash2 helps code generation; prose remains near plain decoding.

## License

Apache-2.0. The models are Apache-2.0 as published by Qwen and RadixArk.
