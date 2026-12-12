# Qwen4-35B-A3B on a DGX Spark with llama.cpp

Recipes and measured results for Qwen4-35B-A3B FP8 converted to Q8_0 GGUF,
running on a single NVIDIA DGX Spark (GB10, 121 GB unified, sm_121). The
default configuration is DFlash2 with the Q8 drafter and a cumulative draft
cutoff; MTP-2 with a Q4 output head is the prose alternative.

## Best configurations

- Coding, and the default: DFlash2 Q8 with the cumulative cutoff at 0.30.
  96.04 tok/s on a code prompt, 4.69 seconds per HumanEval problem,
  89.6 percent HumanEval and 86.0 percent HumanEval+.
- Prose and general use: MTP-2 with the Q4 output head. 42.99 tok/s on a
  short prose prompt, 34.2 tok/s on Promessi Sposi at 34.8K context,
  86.6 percent HumanEval+.
- Target-only baseline: 11.20 seconds per HumanEval problem, so DFlash2 is
  2.39x faster and MTP-2 Q4 is 1.71x faster.

The key finding is the attn_mix tap in PR 33695. Upstream fed the drafter the
mean of Qwen4's hyper-connection streams, while the RadixArk checkpoint was
trained on attn_mix.cur. With the tap, acceptance at n_max 5 rose from 59.3
to 75.8 percent and decode from 68.2 to 84.1 tok/s.

## Measured, code prompt, temperature 0, one stream

| configuration | decode tok/s | acceptance |
| --- | ---: | ---: |
| DFlash2 Q8, n_max 7, p_min 0.5, cutoff 0.30 | 96.04 | 82.3% |
| DFlash2 Q8, n_max 7, p_min 0.5 | 95.23 | 81.2% |
| DFlash2 Q8, n_max 5, p_min 0.3 | 84.10 | 75.8% |
| DFlash2 BF16, n_max 7, p_min 0.5, cutoff 0.30 | 93.49 | 81.9% |
| MTP-2 Q4 | 61.34 | 91.5% |
| upstream build, n_max 5, p_min 0.3 | 68.2 | 59.3% |

## Measured, HumanEval+ (evalplus), 164 problems, n=1

Official non-thinking sampling: temperature 0.7, top_p 0.8, top_k 20,
min_p 0, presence_penalty 1.5, repetition 1.0, thinking off, 512 tokens.

| configuration | HumanEval | HumanEval+ | seconds/problem |
| --- | ---: | ---: | ---: |
| No speculation | 89.6% | 84.8% | 11.20 |
| MTP-2 Q8 | 86.6% | 84.1% | 7.10 |
| MTP-2 Q4 | 89.6% | 86.6% | 6.54 |
| DFlash2 Q8, cutoff 0.30 | 89.6% | 86.0% | 4.69 |

Accuracy is equal within sampling noise. Speculative decoding changes speed,
not the target distribution.

## Measured, Promessi Sposi prose, 128 greedy tokens

Generation and prefill tokens per second at 2.1K, 8.6K and 34.8K context:

| configuration | 2.1k | 8.6k | 34.8k |
| --- | --- | --- | --- |
| MTP-2 Q8 | 41.2 / 588 | 36.2 / 2003 | 31.4 / 1901 |
| MTP-2 Q4 | 41.7 / 1691 | 36.2 / 2003 | 34.2 / 1903 |
| MTP-5 Q8 | 35.4 / 603 | 29.7 / 1997 | 30.5 / 1895 |
| MTP-5 Q4 | 36.0 / 603 | 32.1 / 2001 | 28.8 / 1899 |
| DFlash2 Q8, cutoff 0.30 | 32.3 / 653 | 28.9 / 2152 | 27.6 / 2037 |
| DFlash2 BF16, cutoff 0.30 | 31.5 / 634 | 28.2 / 2143 | 25.0 / 2037 |

DFlash2 has the highest prefill, about 5 to 7 percent above the MTP variants.
MTP-2 Q4 has the best prose decode. Deeper MTP drafts lose because acceptance
falls.

## Repository layout

    scripts/setup-llamacpp-pr33695.sh   build llama.cpp at PR 33695 for sm_121
    scripts/start.sh                    start server; mode options, DFLASH default
    scripts/start-recommended.sh        two-mode wrapper kept for compatibility
    scripts/start-llamacpp-dflash2.sh   standalone DFlash2 launcher
    patches/q4-dflash2-cum.patch        cumulative draft cutoff patch

## Quick start

    ./scripts/setup-llamacpp-pr33695.sh

Then install the launcher and start it:

    install -m755 scripts/start.sh "$HOME/qwen4-fp8-llamacpp/start.sh"
    pkill -TERM -f llama-server
    "$HOME/qwen4-fp8-llamacpp/start.sh"          # DFLASH, the default
    "$HOME/qwen4-fp8-llamacpp/start.sh" prose    # MTP-2 Q4

The server listens on 0.0.0.0:8000, alias Qwen4-35B-A3B, with 1,048,576
context, q8_0 K/V, three unified slots and PLE on the CPU.

## Requirements

- DGX Spark GB10 or another sm_121 Blackwell device with 121 GB unified.
- CUDA 13.0 with nvcc, cmake 3.28 or newer, gcc 13.
- The Q8_0 target GGUF and the Q8 DFlash2 drafter. Both are published at
  huggingface.co/Jlfn/Qwen4-35B-A3B-FP8-GGUF, with the MTP heads under MTP/
  and the DFlash2 drafters under DFLASH/.

## Caveats

- PR 33695 is open and unmerged; the recipe pins its head. Without the
  attn_mix tap acceptance drops by about 17 points.
- HumanEval numbers are one sample per problem at temperature 0.7.
- The context cache is q8_0 K and V to fit 1M tokens; that is an 8-bit cache.
- BF16 drafters are slower than Q8 here; the doubled draft traffic costs more
  than the acceptance gain.

## License

Apache-2.0. The model weights are Apache-2.0 as published by Qwen and
RadixArk. llama.cpp is MIT.
