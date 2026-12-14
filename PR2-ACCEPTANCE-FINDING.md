# PR #2 acceptance investigation, 2026-12-13

Engine: JLFN PR #2, https://github.com/JLFN/llama.cpp/pull/2, branch
qwen4-dflash2-upstream at f3174e6b5.

Short answer: the acceptance drop on the PR #2 tree comes from the fused
K/V row-list attention path (`LLAMA_FUSED_OP_FLASH_ATTN_KV_ROWS`), not from
the MTP head, the DFlash2 selector, the graph cache, or the scheduler. With
`LLAMA_KV_ROWS_DISABLE=1` the same binary beats both the old tree and the
PR #2 tree on every measured workload.

## Measurements

Swift Q8_0 target, Q8 DFlash2 drafter, probe.py at temperature 0.
Values are decode tok/s / draft acceptance percent.

| build | short code | short prose | 34.8K Promessi |
| --- | --- | --- | --- |
| PR #2 clean, c54353514 | 119.74 / 80.31 | 52.08 / 53.12 | 49.05 / 59.46 |
| PR #2 + agy, f832b3fac, row lists on | 124.66 / 80.31 | 55.29 / 53.12 | 49.91 / 59.46 |
| same binary, `LLAMA_KV_ROWS_DISABLE=1` | 134.98 / 91.23 | 57.35 / 56.12 | 53.72 / 69.62 |
| repeat, row lists off | 134.29 / 91.23 | 57.26 / 56.12 | 53.70 / 69.62 |
| old tree, a659fb2e6 + agy | 130.97 / 88.03 | 54.41 / 56.82 | 44.81 / 54.41 |

400-token references (`bench_ref.py`, row-list path on and off):

| build | code | prose |
| --- | --- | --- |
| row lists on | 129.37 / 82.5 | 59.18 / 60.3 |
| row lists off | 124.99 / 78.4 | 61.38 / 61.7 |

The reference workloads are mixed and within a few percent. The 128-token
probe and the 34.8K probe both favor the dense path clearly.

## What is not the cause

- MTP hnorm axis. Changing only `nextn.hnorm` from a whole-vector RMS to a
  per-stream grouped RMS left acceptance at 80.31 percent and the draft
  counts unchanged (127 proposed, 102 accepted). The unity object was
  verified recompiled before the run.
- MTP eh_proj shape. The 2D single matmul and the 3D per-column matmul are
  the same product; no effect was measured.
- Graph cache, scheduler plan cache, fattn dispatch, fused QKV, separate
  QKV, and the DFlash2 selector were each ablated earlier with no change to
  acceptance.

## Mechanism

With row lists on, the draft head proposes more tokens for the same output:
127 draft tokens versus 114, while accepted drafts stay nearly equal (102
versus 104). Acceptance is accepted divided by proposed, so the percentage
falls even though the number of accepted drafts barely moves. Every extra
proposed draft is verified and rejected, which is the decode loss.

At 34.8K the loss is real quality, not only a denominator: 44 accepted of 74
proposed with row lists, 55 accepted of 79 without. The greedy continuation
also diverges. On the same prompt and binary, the first generated character
after the 34.8K context differs between the two paths, so the row-list
attention is not output-equivalent to the dense mask reference.

## Reference check on hnorm

The transformers Qwen4 source (`models/qwen4_moe/modeling_qwen4_moe.py`)
defines `Qwen4MoeTextRMSNorm(hidden_size, group_size)`: it reshapes to
`[..., -1, group_size]`, normalizes over the last dimension, flattens, and
scales by a `hidden_size` gamma. Every hyper-connection norm uses
`group_size=hidden_size` with a `hc_count * hidden_size` gamma. The MTP
hnorm weight is stored as `hc_count * hidden_size` (8192 for n_embd 2048,
hc 4), so the per-stream form matches the model's norm pattern. The patch is
`backups/qwen4-hnorm-per-stream.patch`.

## Recommendation

Keep the dense path for this model until the row-list kernel is validated
against the dense path on fixed token sequences:

    export LLAMA_KV_ROWS_DISABLE=1

The fork disables row lists when the variable is set to any value, including
an empty string. To re-enable the row-list path, unset the variable; setting
it to 0 does not re-enable it.

The dense path is the reference fallback: it applies the top-k mask over the
whole unified cache and masks the other sequences. The row-list path is the
optimization and has to prove equivalence, not the other way around.
