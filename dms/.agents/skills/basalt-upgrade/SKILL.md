---
name: basalt-upgrade
description: Upgrade the local Basalt inference engine at /ssd/data/ai/basalt — pull upstream main, archive the old binaries, rebuild, restart the live service, and benchmark old vs new decode (ts) and prefill (pp) speed. Use when asked to update/upgrade/pull/build/redeploy Basalt, or to A/B benchmark an engine change.
---

# Basalt engine upgrade (pull → archive → build → deploy → A/B benchmark)

Repo: `/ssd/data/ai/basalt` (Linux, RTX 5060 Ti sm_120). Release binaries build
into `bin/` (set by `cmake/platform.cmake`); the live service is the systemd
**user** unit `basalt.service` running `bin/basalt` via `serve/` on :8080.
Remotes: `origin` = personal fork (avarakin), **`upstream` = jesdga95/basalt** —
pull from upstream. Always benchmark before AND after: the server's `timings`
block gives exact prompt/predicted t/s, so runs are directly comparable.

The user's approval-first rules apply: benchmarking is read-only and can run
freely, but pull/build/restart modify the system and need one explicit plan
approval covering the whole sequence (including the restart = deploy step).

## Step 0 — pre-flight (read-only)

```bash
cd /ssd/data/ai/basalt
git status -sb && git describe --tags          # record old tag, e.g. v0.6.2-253-g4892b1de6
git fetch upstream main
git log main..upstream/main --oneline | wc -l  # commits behind
git log upstream/main..main --oneline | wc -l  # must be 0 → clean fast-forward
systemctl --user is-active basalt && curl -s localhost:8080/health   # note model, loaded=true
```

If the behind-count is 0, there is nothing to upgrade — stop and say so.
If the ahead-count is nonzero, local commits diverge: do NOT force anything,
tell the user and ask. Untracked files (`basalt_config*.json`, `models/`) are
untouched by the pull — leave them.

## Step 1 — baseline benchmark (read-only, do NOT skip)

```bash
python3 <skill-dir>/scripts/basalt_perf.py            # ~2 min
```

Record decode ts median [min–max], the 512-token decode, prefill pp at ~4k
tokens, and draft acceptance. First decode run is cold-cache and slower —
that's expected, quote the median. A prefill row with tiny `prompt_n` despite
a long prompt = prompt-cache hit, ignore it.

## Step 2 — archive old binaries

```bash
cd /ssd/data/ai/basalt
mkdir -p bin/archive/<old-tag>
mv bin/basalt bin/basalt-bench bin/basalt-probe bin/basalt-vision bin/archive/<old-tag>/
```

Safe to do while the service runs: the engine holds its inode open. Use the
`git describe --tags` output from step 0 as `<old-tag>`.

## Step 3 — pull and build

```bash
cd /ssd/data/ai/basalt
git pull --ff-only upstream main && git describe --tags   # record new tag
cmake --build build -j"$(nproc)" > /tmp/opencode/basalt_build.log 2>&1; echo "EXIT=$?"
```

Use the existing `build/` dir (Release, CUDA arch 120 — CMake reconfigures
itself if needed). Hundreds of commits ≈ near-full CUDA rebuild; allow ~10–20
min on 32 cores. Fail the upgrade on nonzero EXIT and show the log tail.
Executables land directly in `bin/` — no install step.

## Step 4 — deploy and verify

```bash
systemctl --user restart basalt
# poll until loaded (model load takes ~45 s; curl exits nonzero during "activating")
for i in $(seq 1 30); do curl -sf localhost:8080/health | grep -q '"loaded": true' && break; sleep 5; done
curl -s localhost:8080/health
```

Confirm the new engine version in `journalctl --user -u basalt -n 20`.

## Step 5 — post-benchmark and report

Re-run the exact same script and present an old→new table:

| Metric | Old (tag) | New (tag) | Δ% |
|---|---|---|---|
| Decode ts (256 tok ×3) | median [min–max] | median [min–max] | % |
| Decode ts (512 tok) | … | … | % |
| Prefill pp (~4k tok) | … | … | % |
| Draft accept | x/y (~%) | x/y (~%) | — |

Also mention any real traffic lines the journal shows (`s1 done … pp=… tg=…`)
as a sanity cross-check, and note the archived-binary path for rollback.

## Rollback

```bash
systemctl --user stop basalt
cd /ssd/data/ai/basalt
mv bin/archive/<old-tag>/basalt* bin/
systemctl --user start basalt   # poll /health as in step 4
```

Optionally `git checkout <old-tag>` afterwards to keep sources and binaries
consistent — ask the user first.

## Notes

- Never `git push`/publish basalt remotes without explicit user approval
  (project AGENTS.md rule).
- Do not touch the per-model `basalt_config*.json` files or `models/`.
- Flag odd numbers (e.g. prefill jumping >2×) per the project's rules before
  reporting them.
