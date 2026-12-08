# ledgerbol

An air-gapped, post-quantum verifiable batch settlement framework and synthetic banking simulator for AI agents in 100% pure COBOL: file inbox, packed-decimal nightly batch, SHA-256/SHA-512 manifests, L-LMS-SHA256 signatures, Maxwell Merkle Sum proofs, local read-only MCP stdio, greenbar audit report and a 3270-style phosphor workbench. See [README.md](README.md), [SPEC.md](SPEC.md), [DISCLAIMER.md](DISCLAIMER.md) and [ROADMAP.md](ROADMAP.md).

## Layout and seams
- Product: `src/` (COBOL programs and copybooks).
- Tests: `test/` (hand-rolled COBOL test programs), `test/data/` (sample inbox files and expected reports).
- Tooling: `build.sh` (cobc invocation), `tools/audit/` (COBOL language-rule auditor).
- Runtime data, never committed: `inbox/`, `master/`, `reports/`.
- Sources of truth: `README.md`, `ROADMAP.md`, `docs/math.md`, `docs/research.md`. Source and tests outrank prose.
- Agent scratch directory: `.agents/` (gitignored).

<!-- agent-baseline v1. Shared across repositories. Edit the canonical copy, not this block. -->
## Working agreements

### Start tidy, stop tidy
Work here may come from several agent tools, and sessions can end partway through a task.
- **Check first.** Before new work, run `git fetch --prune`, then check `git worktree list`, local and remote branches, and open PRs. Finish, merge or park leftover work instead of starting a parallel attempt. Squash merges hide merged work from ancestry, so check PR state, not only `git branch --merged`.
- **Checkpoint and hand off.** Commit and push at meaningful checkpoints. Before stopping, leave a short handoff note in the PR or commit message saying what is done and what is next.
- **Keep the tree clean.** Fixtures, scratch scripts, logs and generated output go only in the designated test or temp locations or this repository's gitignored agent scratch directory. Remove scratch artifacts before finishing.
- **Leave no orphans.** Merge promptly, delete merged branches, and close finished PRs and issues. Remove a worktree or branch only once its work is merged or pushed, never with `--force`. Run `git worktree prune` for entries whose directories are gone.
- **Goal state.** One `main` with CI passing. Never leave `main` red or work stranded on a side branch.
- **Ask when unclear.** If it is unclear whether leftover work should be finished, kept or removed, stop and ask instead of guessing.

### Evidence over assertion
- Done means the repository's own checks pass on the exact revision and the evidence matches the claim: a test, a smoke run, a measurement. Say which commands ran and what they showed.
- The author of a change never certifies its own work. Tests you wrote or changed are judged by CI or an independent reviewer, not by your summary.
- Never weaken, skip or delete a check, test or lint rule to get green. Fix the root cause, or stop and report.

### Stay current
- Use the latest stable release of dependencies, toolchains, actions and base images. Pins and lockfiles exist for reproducibility and are bumped by automation; they are never a reason to stay on an old version.
- Never downgrade or pin back to make CI pass. A hold needs a reason, a linked upstream issue and an expiry date, and is tracked as debt.
- Fix security advisories by updating.

### Privacy, spend and CI
- Privacy first: no telemetry, analytics or phone-home code. Network calls only for the product's stated purpose.
- No paid service calls, cloud resources or new spend without the owner's explicit approval. Add a dependency only with a stated need.
- Private repositories run CI only on the self-hosted runners, with no hosted fallback. Public repositories never use self-hosted runners.
- Never cancel CI runs, and never set `cancel-in-progress: true`.

### Writing and attribution
- No AI or tool attribution anywhere: no `Co-authored-by` trailer naming a tool, model or bot, no "Generated with" lines, and no tool names as credit in commits, PRs, issues, release notes, comments or docs.
- No em dashes, en dashes or emoji in anything written to the repository or forge.
- Instruction files name no individuals. Say "the owner" or "the maintainer".
<!-- end agent-baseline v1 -->

## Verify
From Stage 1, the commands live in `build.sh` and the test runner it builds. Toolchain versions are pinned in the README. Do not restate them here.

## Repository gates
- **Language rule:** COBOL only in `src/`, `test/` and `tools/audit/`. No `CALL` to C or to programs outside the repo, no `EXEC SQL`, no indexed files, no added libraries.
- **Money math:** integer cents in packed decimal; every money operation names its rounding mode or uses integer quotient and remainder, and carries `ON SIZE ERROR`. Any change to rounding or formats updates `docs/math.md` in the same PR.
- **Invariants:** never weaken or bypass a batch invariant. A failed check stops the batch.
- **No network, no real money:** never add sockets, HTTP, real bank formats or real account data.
- **3270-style only:** do not claim TN3270 compatibility.
- **Look:** green or amber on black. No neon, no magenta.
- **Wording:** no financial, accounting or legal advice in docs or output.

## Deeper docs
- [README.md](README.md), [ROADMAP.md](ROADMAP.md), [PRINCIPLES.md](PRINCIPLES.md)
- [docs/math.md](docs/math.md): formats, rounding, interest, splits, invariants.
- [docs/research.md](docs/research.md), [docs/prior-art.md](docs/prior-art.md)
