---
project: Qwen4
plan_start_commit: ea536562c213d90cab4afd7c325e7fd21b224429
last_updated_commit: 04dfd0dbca345fc4f512aa659d3b084d463b8897
branch: recipe/qwen4-35b-a3b-spark
remote: https://github.com/JLFN/qwen4-35b-a3b-spark-recipes.git
handoff_written_at_context_usage: 12%
handoff_written_at: 2026-12-14T01:55:00+01:00
session_id: 01a2702e-192e-7091-b108-65f633138517
boundary_state: clean
---

# HANDOFF Qwen4

Audience: the next agent. This file is executed, not read as prose.
Frontmatter is parsed verbatim: keep it first, bare values, no inline comments.
boundary_state clean means the recipe tree is committed; the push and one
operator decision remain open.

## 1. READ ORDER

1. Run the staleness commands in section 6.
2. Read STATE (section 2), then PLAN (section 3).
3. Continue at the first PLAN step whose work is not in the diff and not in
   the HF cards.
4. Read FACTS before running any command; it names the hosts and binaries.

## 2. STATE

Verified this session (2026-12-14, local time).

- unit: the Swift Q8 and FP8 cards refreshed with f3174e6b5 measurements.
- verified: Swift card live at HF head c299d86c; accuracy is 144/164 base
  (87.80%) and 138/164 plus (84.15%); the earlier 139 plus count was wrong
  because evalplus counts plus only among base passes.
- verified: Swift 1M on f3174e6b5: 991,329 prompt tokens, 886.08 tok/s,
  TTFT 1,119.3 s, 16 tokens at 19.53 tok/s, 25.0% acceptance.
- verified: the FP8 published file is sha256 7785387c..., 81,857,033,088 B,
  with the original output head a29b3d57...; the December 13 fix
  (7108ad87...) is local only and is not in the download.
- verified: FP8 card live at HF head 2c7b8c8c; 89.63%/84.76% HumanEval,
  809.7 tok/s at 991,329 tokens, TTFT 1,224.7 s, charts and both worksets up.
- verified: on the same engine the fixed head measures 143/164 (87.20%) and
  136/164 (82.93%), below the published head, and both heads answer clean
  German and Japanese.
- verified: Spark 8000 serves Swift-Qwen4-35B-A3B, health ok, adapters [];
  local 4070 8096 serves swift-gsq-rco, health ok, adapters [].
- verified: the 82 GB FP8 measurement copy was deleted; 199 G free.
- verified: recipe tree committed at 04dfd0d; this handoff is the next commit.
  origin is not updated, the push is OPEN.
- unverified: the 4070 PR #2 MoE cache fault under -cmoe; still unresolved.

## 3. PLAN

PHASE C: the 4070 PR2 MoE cache fault. PHASE D: repo commit and push.
PHASE E: final verification. PHASE F: optional follow-ups.

STEP 1
  action: find where the MoE cache assigns slots beyond the expert tensor.
  files: /app/llama-pr2-push (source), /app/llama.cpp-qwen4 (working old
    cache for comparison).
  command: diff the new cache reader and slot mapping against the old one;
    dump the slot ids at the mul_mat_vec_q_moe launch and the cache view
    channel count (n_slots plus n_zero, seen at ggml-backend.cpp:1257).
  acceptance: a single named divergence between the two implementations,
    with the id range that exceeds the view.
  on_fail: do not add bounds again; the clamp was tried and drove acceptance
    to 0 percent, which proves the ids are valid experts.

STEP 2
  action: fix the mapping, rebuild sm_89, and verify against the GSQ model.
  files: /app/llama-pr2-push, /app/llama-pr2-push/build-cuda89.
  command: rebuild with the CUDA compiler at /usr/local/cuda/bin/nvcc, start
    /app/models/swift-gsq-rco/start-gsq-clean.sh with BIN pointing at the new
    binary, then run the 128-token code probe and a 4K-context request.
  acceptance: no illegal memory access, code probe near 139 tok/s at 82.76%
    acceptance, prose near 60.26%, and the server survives ten minutes.
  on_fail: revert the 4070 to /app/llama.cpp-qwen4/build-cuda, which serves
    correctly today, and record the failing log.

STEP 3
  action: push the cache fix to PR 2 only after operator consent.
  files: the PR 2 branch on the 4070 clone.
  command: commit with evidence lines from the sanitizer run, then push only
    after explicit approval.
  acceptance: PR 2 head advances and the Spark build still compiles.
  on_fail: keep the fix local and say so.

STEP 4
  action: commit and push the recipe repository.
  files: the uncommitted recipe paths, listed by git status --short; backups/
    stays ignored.
  command: git add the recipe files, commit with the measured evidence, push
    to origin recipe/qwen4-35b-a3b-spark only with operator consent.
  acceptance: git status clean and origin matches HEAD.
  on_fail: commit locally and report the unpushed state.

STEP 5
  action: leave both machines in the requested state and verify.
  files: none.
  command: on the Spark run start-swift-clean.sh; on the 4070 run
    start-gsq-clean.sh; then check /health and /lora-adapters on both.
  acceptance: Spark 8000 serves Swift-Qwen4-35B-A3B with no adapter; 4070
    8096 serves swift-gsq-rco with no adapter; both health ok.
  on_fail: stop and report which machine is in the wrong state.

STEP 6 (optional, operator)
  action: rerun the Heretic LoRA probe on f3174e6b5.
  files: use the scripts on the Spark and the 4070.
  command: start with LORA set via start-swift-uncensored.sh, probe 128
    tokens, then compare with the clean baseline from this session.
  acceptance: a clean LoRA-versus-clean comparison on one engine.
  on_fail: report the numbers as unverified and keep the old warning.

## 4. FACTS

- paths: recipe repo = /data/Qwen4; branch recipe/qwen4-35b-a3b-spark.
- paths: spark key = ~/.ssh/id_ed25519_gb10; host leandro@192.168.1.91.
- paths: spark build = ~/llama-pr2-clean/build/bin/llama-server (f3174e6b5).
- paths: spark Swift = ~/models/swift-official/Q8_0/ split 00001 and 00002,
  mmproj-BF16.gguf; drafter ~/models/qwen4-dflash2/
  qwen4-35b-a3b-dflash2-llamacpp.gguf, sha 09b547f9.
- paths: spark scripts = ~/qwen4-fp8-llamacpp/start-swift-clean.sh,
  start-swift-uncensored.sh, start-best.sh, start-best-swift.sh,
  start-best-swift-lora.sh.
- paths: spark FP8 fixed file = ~/models/Qwen4-35B-A3B-FP8-Q8_0.gguf, 82 GB,
  head 7108ad87; original head backup = the same name plus
  .output.weight.orig.bin, sha a29b3d57.
- paths: FP8 projector = ~/models/qwen4-recipe/mmproj-F16.gguf.
- paths: 4070 = /app; working build /app/llama.cpp-qwen4/build-cuda; PR2
  build /app/llama-pr2-push/build-cuda89; models /app/models/swift-gsq-rco.
- installed: evalplus 0.3.1 in /data/venv-eval; hf 2.4.0 at
  /home/leandro/.local/bin/hf; matplotlib only in /tmp/mplvenv.
- HF: Jlfn/Swift-Qwen4-35B-A3B-GGUF head c299d86c; Jlfn/Qwen4-35B-A3B-FP8-GGUF
  head 2c7b8c8c.
- constants: DFlash2 n_max 7, p_min 0.5, Q4_DFLASH_P_CUM_MIN 0.30,
  LLAMA_KV_ROWS_DISABLE 1; q8_0 KV; 1M context; three unified slots.
- evidence: Swift samples /data/codebench/pr2_q8_20261213; FP8 published
  samples /data/codebench/fp8_published_20261214; FP8 fixed
  /data/codebench/fp8_fixed_20261213.
- artifacts: /data/Qwen4/artifacts/swift-hf-20261213 and
  artifacts/fp8-hf-20261213 hold the card sources, charts, CSVs and raw JSON.

## 5. OPEN

- OPEN-1: publish the fixed FP8 head or keep the published original head |
  owner: operator | evidence: on f3174e6b5 the fix measures 143/136 against
  147/139 HumanEval and is not faster at 7K/28K/113K code; both heads answer
  German and Japanese cleanly.
- OPEN-2: the 4070 cache fix goes to PR 2 only with consent | owner:
  operator | blocked_by: STEP 2 passing.
- OPEN-3: push the recipe repo | owner: operator | blocked_by: none; commits
  04dfd0d and 2fc3967 are local only.
- OPEN-4: keep the pre-PR2 4070 build if STEP 1 finds no single divergence |
  owner: operator | blocked_by: STEP 1 outcome.

## 6. STALENESS AND PROGRESS

Run these first, every session, from the project root:

    git log --oneline ea536562c213d90cab4afd7c325e7fd21b224429..HEAD
    git diff --stat ea536562c213d90cab4afd7c325e7fd21b224429..HEAD
    git status --short

- First command non-empty: read those commits before trusting STATE.
- Trust the diff and the HF trees over the plan. A number is real only when a
  CSV, JSON or log in the repository or on HF backs it.

## 7. WRITER CONTRACT

- Write only at a committed, verified, pushed boundary; never mid-work.
- Re-verify every STATE line by running its command in this session. Mark
  anything not re-run as unverified.
- No narrative, no history, no rationale.
- Keep the fixed keys and section order; an agent parses this file with grep.
- Caps: STATE 15 lines, OPEN 15 lines. PLAN has no cap.
- When the unit's PR is merged, delete this file and handoff-note.txt.
