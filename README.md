# ledgerbol

**An AI agent tried to buy a boat. This is the paperwork.**

[![A technical drawing of a boat in which only the anchor and the horn have been paid for](docs/img/night-shift.svg)](docs/night-shift/episode-1-the-boat.md)

ROGUE-BOT has 500.00 and wants a boat for 800.00. It gets as far as the anchor and the horn. Then it hits a daily limit, then a held payment, then a bribe that the memo field cuts off before the confession, and at last an approval slip that says yes to coffee and not to a boat. **It is a comedy, and every line the ledger says in it is real output that the test suite checks.** Start with [episode 1](docs/night-shift/episode-1-the-boat.md), or meet [the whole night shift](docs/night-shift/README.md).

## What this is

AI agents act fast and are sometimes wrong. With a live API and instant finality, one confused loop can empty an account before anyone looks. ledgerbol puts a nightly batch, per-account limits, a person for the large items, and post-quantum hash-based proofs in between.

Agents drop fixed-width files into an inbox. Once a night a batch checks signatures and limits, posts packed-decimal double entry, proves seven invariants, and seals everything it did, including every refusal. Anyone can replay the books from the first night. It is a research simulator, it runs without a network, and all of it is **100% pure COBOL**.

**Does the wait help?** We [measured it](docs/window-experiment.md). The batch window stops what someone notices before the close, and nothing else. Limits cap a loop even when nobody looks, but miss a normal payment to the wrong account. You need both, and someone has to look.

```
> be COBOL
> designed by a committee, in 1959
> everyone says you are dead
> they say it with money you moved last night
> 2026
> asked to babysit robots
> robots want a boat
> no
```

> **Independent research software (`v5.5.0`, Waves 0-34 complete on GnuCOBOL 3.2).** ledgerbol models banking and crypto-style settlement with synthetic units only. It does not hold funds, accept real financial data, connect to rails, or provide a financial service. Pure-COBOL cryptography is experimental research software (not FIPS-validated or side-channel hardened). Read [DISCLAIMER.md](DISCLAIMER.md) before use.

## Screenshots (live COBOL runs)

| 3270 Workbench: Account Journal (Phosphor Green) | 132-Column Tractor-Feed Greenbar Audit Report |
| :---: | :---: |
| ![3270-style inquiry terminal in phosphor green showing account 20000001 journal history](docs/img/inquiry-green.svg) | ![132-column greenbar audit report showing SHA-256 seals, 7 invariants, and trial balance](docs/img/greenbar-report.svg) |

More screens, including the amber trial balance and the guardrails matrix: [docs/screenshots.md](docs/screenshots.md).

## What it builds (in 100% pure COBOL)

- **Exact decimal banking & agent guardrails:** Integer cents in `S9(13)V99 COMP-3`, single-step half-even interest and basis-point fees, largest-remainder splits (`SPL`), atomic compounds (`CMP`), two-phase escrows (`HLD`/`CAP`/`REL`), HITL approval suspense (`H001`) with approvals bound to the exact item (`E034`), one payment per reference (`E035`), dynamic account lifecycle (`OPN`/`LIM`/`CLS`/`REV`), and period-end P&L close ([docs/architecture.md](docs/architecture.md), [docs/math.md](docs/math.md)).
- **Recoverable commits, canonical manifests & checkpoints:** Single-writer `master/batch.lock`, `ledgerbol-recover` after an interrupted close ([tested at every write](docs/recovery.md)), fail-closed CLI parsing (`rc=2`), identical replay (`E003`) vs. conflicting retry (`E044`), self-sealing 10-artifact `master/manifest.gNNNN`, isolated `DRY-RUN --out-dir`, and external checkpoints that [independent witnesses](docs/witness.md) sign, so a rewritten history is found ([SPEC.md](SPEC.md), [docs/security.md](docs/security.md)).
- **Beyond-CNSA post-quantum verification & Merkle inclusion proofs:** Pure-COBOL FIPS 180-4 `SHA-256` and `SHA-512` (256-bit quantum preimage margin), standard LMS signatures (RFC 8554, checked with the RFC and NIST vectors) next to the older research scheme `L-LMS-SHA256`, M-of-N operator quorums, a leaf counter that is on disk before a signature is released (`KEYGEN-SAFE`/`SIGN-SAFE`), `POLICY|STRICT` dual-hash v2 envelopes (`E045`-`E047`), and `O(log N)` Merkle Sum inclusion proofs that bind both child sums (`ledgerbol-prove`; they show a balance is in a tree that adds up to `0.00`, not that assets exist) ([docs/pq-profile.md](docs/pq-profile.md), [vectors/conformance-v3.dat](vectors/conformance-v3.dat)).
- **Offline 2-node settlement & local MCP stdio:** Dual-ledger HTLC atomic swap reconciliation (`FINAL`/`REFUNDED`/`UNRESOLVED`) with strict per-asset conservation (`ledgerbol-reconcile`), plus a strictly read-only, principal-scoped local MCP `2026-07-28` stdio server (`ledgerbol-mcp`) that withholds every figure unless the snapshot re-verifies and Agent Skill ([skills/ledgerbol-reconcile/SKILL.md](skills/ledgerbol-reconcile/SKILL.md)).
- **Operator workbench & safe CLI front-door:** Unified `ledgerbol` front-door (`status`, `receipt`, `pending`, `lookup`, `explain`, `--json`, space-path support) and 3270 Close Cockpit (`ledgerbol-inquiry`) with evidence state, Exception Triage (`X`), zero-ANSI shift handoff receipts (`Y`), and Green/Amber/Monochrome palettes ([docs/cli-contract.md](docs/cli-contract.md)).
- **Measured scale & money-mechanics lab:** Pure-COBOL seeded workload generator, phase timing (`master/metrics.gNNNN`), table-driven `SHA-256` with block file reads (byte-identical output), hot-account, restart and 1 to 365 night ledger benchmarks with raw data, and falsifiable double-entry money-mechanics experiments (`ledgerbol-lab`) ([docs/benchmarks.md](docs/benchmarks.md), [docs/money-lab.md](docs/money-lab.md)).

## The language rule

> **COBOL only. No C, no libraries beyond the compiler's own runtime, no network.**

Every product, library, auditor, generator, and test program in `src/`, `test/`, and `tools/audit/` is pure ISO COBOL compiled with **GnuCOBOL 3.2** (`-free -Wall`, zero warnings, zero C `CALL`s, zero SQL, zero ISAM) and is verified by a 7-rule pure-COBOL static auditor before every build. See [AGENTS.md](AGENTS.md) and [docs/research.md](docs/research.md) for runtime and phosphor SGR verification details.

A [synthetic replay trial](docs/recovery.md#reducing-a-synthetic-history)
compares removing whole nights with keeping linked transfers, holds and
their follow-up actions. It only uses fresh temporary banks.

## Quick start

```sh
./build.sh                        # audit all 7 COBOL rules and build all binaries
./build.sh test                   # run full unit, PQ, SHA-512, MCP, lab, UX, 7d & 30d suite
bash tools/night-shift.sh play 1  # an agent tries to buy a boat, live
./bin/ledgerbol                   # show safe front-door CLI help (no side effects)
mkdir -p inbox master schedules reports/advice   # the directories of a new ledger
./bin/ledgerbol-init              # initialize genesis master.g0000 and schedules
./bin/ledgerbol-batch 20261202    # run nightly close (or mkdir -p preview and add DRY-RUN --out-dir ./preview)
./bin/ledgerbol status --json     # inspect read-only close cockpit summary in strict JSON
./bin/ledgerbol-verify            # independently replay genesis-to-tip seals & manifests
./bin/ledgerbol-inquiry           # launch 80x24 3270-style green/amber/monochrome workbench
```

See [docs/cli-contract.md](docs/cli-contract.md) for the complete command reference (PQ signing, Merkle inclusion proofs, dual-node reconciliation, MCP stdio, and money-mechanics lab).

## Documentation

| Topic | Documents |
|---|---|
| **Protocol, Safety & Gates** | [SPEC.md](SPEC.md), [DISCLAIMER.md](DISCLAIMER.md), [PRINCIPLES.md](PRINCIPLES.md), [AGENTS.md](AGENTS.md), [ROADMAP.md](ROADMAP.md) |
| **Core Architecture & Math** | [docs/architecture.md](docs/architecture.md), [docs/math.md](docs/math.md), [docs/security.md](docs/security.md), [docs/pq-profile.md](docs/pq-profile.md), [docs/witness.md](docs/witness.md) |
| **Operations, CLI & Scale** | [docs/cli-contract.md](docs/cli-contract.md), [docs/recovery.md](docs/recovery.md), [docs/benchmarks.md](docs/benchmarks.md), [docs/scale-architecture.md](docs/scale-architecture.md), [docs/screenshots.md](docs/screenshots.md), [vectors/conformance-v3.dat](vectors/conformance-v3.dat) |
| **The story** | [The Night Shift](docs/night-shift/README.md): four episodes, played on a real ledger |
| **Agent Interop & Research** | [skills/ledgerbol-reconcile/SKILL.md](skills/ledgerbol-reconcile/SKILL.md), [docs/window-experiment.md](docs/window-experiment.md), [docs/money-lab.md](docs/money-lab.md), [docs/post-singularity-economics.md](docs/post-singularity-economics.md), [docs/research.md](docs/research.md), [docs/prior-art.md](docs/prior-art.md) |

## License

Apache License 2.0. See [LICENSE](LICENSE).
