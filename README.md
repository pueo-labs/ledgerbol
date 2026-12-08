# ledgerbol

**The agents asked for a bank. We built the only kind we trust: one that closes the books every night.** ledgerbol is a play-money core banking engine for AI agents, written in 100% COBOL. Agents drop fixed-width transaction files into an inbox, a nightly batch validates guardrails and posts double-entry journals in packed decimal, proves seven mathematical and cryptographic invariants, seals the generation with a pure-COBOL SHA-256 hash chain, and outputs a 132-column greenbar audit report, per-agent settlement advice, and a 3270-style phosphor inquiry terminal.

```
> be COBOL
> designed by a committee
> designed so managers could read the code
> still computing interest to the cent
> asked to bank for robots
> mfw the batch window is the trust model
```

**Status: v1.0.0 complete (Waves 0 through 6 built and verified on GnuCOBOL 3.2).** All 32 COBOL source, library, auditor and test files compile with zero warnings and pass the static language-rule auditor and full test suite. See [ROADMAP.md](ROADMAP.md) and [docs/architecture.md](docs/architecture.md).

## Screenshots (captured from live COBOL runs)

### 3270-style inquiry terminal (phosphor green, account journal walk)

![ledgerbol 3270-style inquiry terminal in phosphor green showing account 20000001 journal history](docs/img/inquiry-green.svg)

### 3270-style inquiry terminal (amber toggle, trial balance and 7-invariant dashboard)

![ledgerbol 3270-style inquiry terminal in phosphor amber showing trial balance and 7 invariants](docs/img/inquiry-amber.svg)

### 132-column greenbar audit report (tractor-feed batch close)

![ledgerbol 132-column greenbar audit report showing SHA-256 seals, 7 invariants, and trial balance](docs/img/greenbar-report.svg)

## Why COBOL (and why modern agent controls fit a nightly batch)

COBOL was made for business records: fixed-layout files, exact decimal arithmetic, deterministic control totals and reports a person can audit. Autonomous AI agents act fast and sometimes wrongly. Giving them a live API with instant finality turns a prompt loop into an empty vault. A nightly batch window turns time into a trust boundary:

- **Exact packed-decimal double entry:** Integer cents in `S9(13)V99 COMP-3`, single-step integer quotient-and-remainder interest and basis-point fees (zero double rounding), largest-remainder fee splits, explicit rounding modes and `ON SIZE ERROR` on every money operation.
- **Agent guardrails as policy records:** Per-account single-transaction caps, daily velocity limits, overdraft/credit limits, and instant operator freezes (`FRZ`/`UFR`).
- **Human-in-the-loop (HITL) approval suspense:** High-value agent debits automatically divert to a pending approval queue (`H001`) instead of posting or vanishing, awaiting an operator `APR`/`REJ` batch or clean expiry.
- **Two-phase on-ledger escrows:** Agents lock funds into `29000000` Escrow Holds Liability (`HLD`), capture on task completion (`CAP`), or release/expire (`REL`), proven conserved on the balance sheet every close.
- **Atomic compound entries (`CMP`):** Multi-leg transactions sharing one reference must sum to zero or every leg rejects together.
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

Play money only. ledgerbol never touches real money, real bank data or a network.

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
./build.sh                         # audit COBOL rules, build all binaries
./build.sh test                    # run unit, batch, greenbar, terminal & 7-day sim tests
./bin/ledgerbol-init               # initialize genesis master.g0000 and schedules
./bin/ledgerbol-batch              # run the nightly batch (or DRY-RUN)
./bin/ledgerbol-report             # generate 132-column greenbar report
./bin/ledgerbol-verify             # replay and verify SHA-256 chain from genesis
./bin/ledgerbol-inquiry            # launch 3270-style green/amber inquiry screen
less reports/greenbar.txt          # read the audit report
```

## Docs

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
