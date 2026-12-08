# ledgerbol

**The agents asked for a bank. We built the only kind we trust: one that closes the books every night and proves every state transition with post-quantum hash-based cryptography.** ledgerbol is an air-gapped, post-quantum verifiable double-entry batch settlement framework and deterministic research simulator, written in 100% pure COBOL. Agents drop fixed-width transaction files (optionally signed with pure-COBOL `L-LMS-SHA256` Merkle signatures) into an inbox; a nightly batch verifies signatures and M-of-N operator quorums, enforces guardrails and HTLC hashlocks, posts packed-decimal double-entry journals, proves seven invariants, seals the generation with a FIPS 180-4 SHA-256 chain and a Maxwell Signed-Balance Merkle Sum Root, and emits a 132-column greenbar audit report, per-agent settlement advice, `O(log N)` solvency proofs, and an 80x24 3270-style phosphor inquiry terminal.

```
> be COBOL
> designed by a committee
> designed so managers could read the code
> still computing interest to the cent
> asked to bank for robots after Shor's algorithm
> mfw the batch window and SHA-256 are the trust model
```

**Status: v3.0.0 complete (Waves 0 through 14 built and verified on GnuCOBOL 3.2).** All 45 COBOL source, library, auditor and test files compile with zero warnings and pass the 7-rule static auditor, post-quantum `L-LMS-SHA256` signature and key rotation tests, 2-of-3 operator quorum tests, Maxwell Merkle Sum Tree solvency proof tests, air-gapped 2-bank HTLC atomic swap settlement, canonical `SPEC.md` conformance vectors (bit-for-bit cross-verified against Python `hashlib.sha256`), adversarial security suite, 1,000-tie rounding bias study, 7-day economy simulation, and 30-day continuous close + month-end P&L close (`g0000`..`g0031`). See [SPEC.md](SPEC.md), [DISCLAIMER.md](DISCLAIMER.md), [ROADMAP.md](ROADMAP.md), and [docs/architecture.md](docs/architecture.md).

> **Independent research software.** LedgerBol models banking and crypto-style settlement with synthetic units only. It does not hold funds, accept real financial data, connect to rails, or provide a banking service. Research cryptography is not independently audited, validated, or a claim of confidentiality. The [roadmap](ROADMAP.md#proposed-waves-15-20-build-out-the-research-reference) separates shipped evidence from future work; see the [scope notice](DISCLAIMER.md).

## Screenshots (captured from live COBOL runs)

### 3270-style inquiry terminal (phosphor green, account journal walk)

![ledgerbol 3270-style inquiry terminal in phosphor green showing account 20000001 journal history](docs/img/inquiry-green.svg)

### 3270-style inquiry terminal (amber toggle, trial balance and 7-invariant dashboard)

![ledgerbol 3270-style inquiry terminal in phosphor amber showing trial balance and 7 invariants](docs/img/inquiry-amber.svg)

### 3270-style inquiry terminal (phosphor green, agent policy guardrails matrix)

![ledgerbol 3270-style inquiry terminal in phosphor green showing per-account policy guardrails](docs/img/inquiry-guardrails.svg)

### 132-column greenbar audit report (tractor-feed batch close)

![ledgerbol 132-column greenbar audit report showing SHA-256 seals, 7 invariants, and trial balance](docs/img/greenbar-report.svg)

## Why COBOL (and why modern agent controls fit a nightly batch)

COBOL was made for business records: fixed-layout files, exact decimal arithmetic, deterministic control totals and reports a person can audit. Autonomous AI agents act fast and sometimes wrongly. Giving them a live API with instant finality turns a prompt loop into an empty vault. A nightly batch window turns time into a trust boundary:

- **Post-quantum stateful hash-based signatures (`L-LMS-SHA256`):** 100% pure-COBOL Merkle signature scheme (`src/lib/pq-lms.cob`, `ledgerbol-pq`) modeled on NIST SP 800-208 / RFC 8554 (`w=4`, 133 Winternitz chains, tree height `h=1..10`) relying strictly on SHA-256 collision and preimage resistance (zero elliptic curves, zero RSA). Monotonic batch sequences enforce one-time leaf non-reuse on-ledger, with on-ledger key rotation (`ROT`).
- **M-of-N post-quantum operator quorum:** Privileged `OPERATOR` batches (`APR`, `REJ`, `FRZ`, `UFR`, `OPN`, `LIM`, `CLS`, `REV`, `ROT`) can require `M` distinct valid `L-LMS-SHA256` signatures from `N` registered operator keys (`schedules/quorum.dat`), rejecting duplicate-signer replays (`E041`).
- **Maxwell Signed-Balance Merkle Sum Trees (`MST-SHA256`):** Every close automatically publishes `master/merkle.gNNNN` committing every account balance and proving global `0.00` solvency at the root (`src/lib/merkle-sum.cob`). Any participant can generate and independently verify `O(log N)` inclusion-and-solvency proofs (`ledgerbol-prove`) without seeing other accounts' balances.
- **Air-gapped 2-bank HTLC atomic swaps:** Hash time-locked escrows (`HLD` with `FEE-CODE=HTLC`, `master/htlc.gNNNN`) enforce SHA-256 preimage verification on capture (`CAP`, `E042`), block premature payer cancellation before expiry (`E022`), and enable trustless atomic swaps across two completely offline ledgerbol instances with staggered timeouts.
- **Canonical protocol specification & conformance vectors:** [SPEC.md](SPEC.md) defines the implementation-independent deterministic state transition, exact decimal rules, and domain-separated SHA-256 primitives, verified against `vectors/conformance-v3.dat` (`test/test-conformance.cob`).
- **Exact packed-decimal double entry:** Integer cents in `S9(13)V99 COMP-3`, single-step integer quotient-and-remainder interest and basis-point fees (zero double rounding), largest-remainder fee splits, explicit rounding modes and `ON SIZE ERROR` on every money operation.
- **Agent guardrails and lifecycle as policy records:** Per-account single-transaction caps, daily velocity limits, overdraft/credit limits, instant operator freezes (`FRZ`/`UFR`), dynamic account opening (`OPN`), live limit updates (`LIM`), safe zero-balance closure (`CLS`), and immutable journal reversals (`REV`).
- **Human-in-the-loop (HITL) approval suspense:** High-value agent debits automatically divert to a pending approval queue (`H001`) instead of posting or vanishing, awaiting an operator `APR`/`REJ` batch or clean expiry.
- **Two-phase on-ledger escrows:** Agents lock funds into `29000000` Escrow Holds Liability (`HLD`), capture on task completion (`CAP`), or release/expire (`REL`), proven conserved on the balance sheet every close.
- **Atomic compound entries (`CMP`) and weighted exact splits (`SPL`):** Multi-leg `CMP` entries must sum to zero or every leg rejects together; weighted `SPL` payouts distribute arbitrary cent totals via deterministic largest-remainder math (`MATH-SPLIT`).
- **Period-end P&L financial close (`ledgerbol-close`):** Closes temporary Revenue (`4xxxxxxx`) and Expense (`5xxxxxxx`) accounts into `31000000 Retained Earnings`, generates a 132-column Income Statement and Post-Closing Balance Sheet, and preserves SHA-256 chain continuity for `ledgerbol-verify`.
- **Agent inbox packager and CSV exporter (`ledgerbol-inbox`, `ledgerbol-export`):** Package simple pipe-delimited staging files into 128-byte fixed-width inboxes with automatic control totals (`BUILD`), pre-flight check any inbox before batch close (`CHECK`), and export RFC-4180 CSV snapshots (`reports/accounts.csv`, `reports/journal.csv`).
- **Data-driven banking schedules:** Tiered interest rates, flat + basis-point fees with multi-way revenue splits, and recurring daily stipends live in plain sequential schedule files.
- **Tamper-evident pure-COBOL SHA-256 chain:** Every master generation and journal is sealed in pure COBOL (FIPS 180-4, zero C calls). An offline edit to yesterday's master halts the batch, and `ledgerbol-verify` replays and re-proves the entire chain from genesis `g0000`.
- **Dry-run preview & per-agent advice:** Run the full close in `DRY-RUN` mode without advancing generations, and deliver machine-readable settlement advice files (`reports/advice/<agent-id>.gNNNN.txt`) with structured error codes so agents can self-correct.

## How it works

1. **Inbox.** Each registered agent owns one fixed-width file, `inbox/<agent-id>.txn`: an `H` header with batch sequence number, `D` detail records (`XFR`, `CMP`, `HLD`, `CAP`, `REL`, or operator `APR`/`REJ`/`FRZ`/`UFR`), and a `T` trailer with record count, amount total and account hash total.
2. **Nightly batch (`ledgerbol-batch`).** Verifies yesterday's master SHA-256 seal, ingests agent inboxes (missing files skipped, stale batch sequences skipped idempotently), validates guardrails and routes over-threshold items to HITL suspense, runs COBOL `SORT` and classic old-master/new-master merge posting, applies standing orders, tiered interest and split fees, and expires stale holds.
3. **Seven-invariant close.** Proves transaction balance, trial balance (`0.00`), per-account roll-forward, control totals, escrow conservation, hash-chain continuity and zero normalization. Only if all seven pass does it seal and write the next master generation (`master.gNNNN`) and flip `control.dat`.
4. **Reports (`ledgerbol-report`).** Writes a 132-column greenbar audit report with control breaks by COA class, the 7-invariant scorecard, per-agent statements, escrow and HITL registers, rejects and the rounding-account drift watch, plus per-agent advice files.
5. **Verification (`ledgerbol-verify`).** Independently replays from genesis `master.g0000` through the current generation, re-verifying every balance, roll-forward and SHA-256 link.
6. **Inquiry (`ledgerbol-inquiry`).** An 80x24 3270-style curses terminal in phosphor green (with amber toggle) for walking accounts, paged journal lines, trial balances, escrows, HITL queues and rejects. It is 3270-style (ncurses `SCREEN SECTION`), not a TN3270 network stream.

Research and simulation units only. ledgerbol never touches real money, real bank data, or a network, and its pure-COBOL cryptography is experimental research software (not FIPS-validated or side-channel hardened). Read [DISCLAIMER.md](DISCLAIMER.md) before use.

## The language rule

> COBOL only. No C, no libraries beyond the compiler's own runtime, no network.

- **Product:** COBOL source in `src/` compiled by GnuCOBOL. No `CALL` to C code or external programs, no embedded SQL, no external libraries. File handling uses `LINE SEQUENTIAL` and fixed-length `RECORD SEQUENTIAL` files only, so no ISAM library is needed.
- **Compiler runtime:** GnuCOBOL translates COBOL to C and links `libcob`, which uses GNU MP for decimal arithmetic and ncurses (or PDCurses) for `SCREEN SECTION` ([DEPENDENCIES.md](https://sourceforge.net/p/gnucobol/code/HEAD/tree/tags/gnucobol-3.2/DEPENDENCIES.md)). That is the compiler's runtime, and ledgerbol adds nothing to it.
- **Tooling, labeled as tooling:** `build.sh` compiles the programs and runs the test suite. The language-rule auditor (`tools/audit/`), the unit/integration tests and the 7-day workload generator (`test/`) are written in COBOL.
- **Network:** none. Agents interact only through files.

Toolchain pin: GnuCOBOL 3.2 (released Jul 28, 2023), the latest stable release ([GnuCOBOL](https://gnucobol.sourceforge.io/)). The compiler is GPL-3; `libcob` is LGPL.

## Phosphor caveat, proven early

GnuCOBOL 3.2's NEWS says that "while COLOR and CONTROL are parsed for SCREEN SECTION they are ignored at runtime" ([NEWS](https://sourceforge.net/p/gnucobol/code/HEAD/tree/tags/gnucobol-3.2/NEWS)). Those are extension clauses. Standard `FOREGROUND-COLOR 2` emits green (`ESC [32m`) through ncurses, and `FOREGROUND-COLOR 6 HIGHLIGHT` provides the yellow/amber candidate depending on the terminal palette. Wave 1 commits an automated terminal transcript test proving the emitted SGR sequences.

## Quick start

```sh
./build.sh                         # audit 7 COBOL rules, build all binaries
./build.sh test                    # run all unit, PQ, Merkle, HTLC, conformance, v2, 7d & 30d tests
./bin/ledgerbol-init               # initialize genesis master.g0000 and schedules
./bin/ledgerbol-pq KEYGEN seed 02 agent.pub               # generate L-LMS-SHA256 PQ keypair
./bin/ledgerbol-inbox BUILD a.pipe inbox/RESEARCHER.txn   # package agent inbox
./bin/ledgerbol-pq SIGN seed 02 0000 RESEARCHER inbox/RESEARCHER.txn inbox/RESEARCHER.sig
./bin/ledgerbol-batch              # run the nightly batch (or DRY-RUN)
./bin/ledgerbol-prove PROVE 20000001 proof.txt            # emit O(log N) solvency proof
./bin/ledgerbol-prove VERIFY <mst-root> proof.txt         # verify inclusion + 0.00 solvency
./bin/ledgerbol-close              # period-end P&L close + 132-col income statement
./bin/ledgerbol-report             # generate 132-column greenbar report
./bin/ledgerbol-export             # export reports/accounts.csv and journal.csv
./bin/ledgerbol-verify             # replay SHA-256 chain & Merkle Sum Roots from genesis
./bin/ledgerbol-inquiry            # launch 3270-style green/amber inquiry screen
less reports/greenbar.txt          # read the audit report
```

## Docs

- [SPEC.md](SPEC.md): canonical v3.0 protocol specification (deterministic state machine, `L-LMS-SHA256`, `MST-SHA256`, HTLCs, M-of-N quorum).
- [DISCLAIMER.md](DISCLAIMER.md): non-financial research scope and experimental cryptography notice.
- [vectors/conformance-v3.dat](vectors/conformance-v3.dat): cross-verified canonical protocol conformance vectors.
- [ROADMAP.md](ROADMAP.md): wave-by-wave build and validation plan.
- [PRINCIPLES.md](PRINCIPLES.md): design goals and explicit non-goals.
- [AGENTS.md](AGENTS.md): repository gates and working agreements.
- [docs/architecture.md](docs/architecture.md): Chart of Accounts, record layouts, transaction codes, reason codes, invariants and screen map.
- [docs/security.md](docs/security.md): threat model, trust boundary and verified adversarial guardrail matrix.
- [docs/math.md](docs/math.md): exact decimal arithmetic, rounding, interest and fee calculation without double rounding, largest-remainder splits and invariants.
- [docs/research.md](docs/research.md): GnuCOBOL 3.2 verified behaviors and measurements.
- [docs/prior-art.md](docs/prior-art.md): COBOL banks and agent ledgers, and what is new here.

## License

Apache License 2.0. See [LICENSE](LICENSE).
