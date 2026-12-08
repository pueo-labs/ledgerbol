# Roadmap

ledgerbol is built in disciplined, verifiable **waves**. Every wave ships working COBOL code, automated COBOL tests, and a hard exit gate before the next wave begins. All waves strictly obey the language rule in [README.md](README.md) and the gates in [AGENTS.md](AGENTS.md).

**CI.** This is a public repository, so GitHub Actions workflows run exclusively on GitHub-hosted runners (`ubuntu-latest`) with GnuCOBOL 3.2 (never self-hosted runners, never `cancel-in-progress: true`).

**Testing.** Every test is a standalone COBOL program under `test/` with an `ASSERT` paragraph that prints `PASS` or `FAIL` and sets a nonzero `RETURN-CODE` on any failure. `./build.sh test` runs the static auditor first and then every test suite in order.

## Wave 0: Research, architecture and specification (complete)

- Establish principles, exact decimal math proofs, prior art review and GnuCOBOL 3.2 scratch checks.
- Specify the full modern-in-retro architecture in [docs/architecture.md](docs/architecture.md): 5-class Chart of Accounts, fixed-width record layouts, guardrails, HITL approval suspense, double-entry escrows, atomic compound entries, data-driven schedules, pure-COBOL SHA-256 chain seal, 7 batch invariants, 132-column greenbar layout and 3270-style screen map.

**Exit:** Architecture and math specs are complete and consistent.

## Wave 1: Build tooling, COBOL language-rule auditor and phosphor proof (complete)

- `build.sh`: compiles all COBOL programs and runs the auditor and test suites.
- `tools/audit/ledgerbol-audit.cob`: pure-COBOL static auditor scanning `src/`, `test/` and `tools/audit/` for:
  1. Non-COBOL source files in COBOL-only trees
  2. `CALL` statements targeting anything outside the repo's COBOL allow-list
  3. `EXEC SQL`
  4. `ORGANIZATION INDEXED`
  5. Money arithmetic without explicit `ROUNDED MODE` or integer `REMAINDER`
  6. Money arithmetic without `ON SIZE ERROR`
- `test/test-audit.cob` + planted violation fixtures proving the auditor catches every violation class.
- `test/phosphor-proof.cob`: `SCREEN SECTION` test proving `FOREGROUND-COLOR 2` (green) and `FOREGROUND-COLOR 6 HIGHLIGHT` (amber candidate) emit expected SGR sequences under ncurses.

**Exit:** Auditor passes cleanly on the repository and fails on every planted violation; phosphor transcript proof passes.

## Wave 2: Exact arithmetic core and pure-COBOL SHA-256 (complete)

- Standard copybooks in `src/copy/` for money types, record layouts and reason codes.
- `src/lib/math-interest.cob`: exact integer quotient-and-remainder daily interest (positive and negative balances, no double rounding, half-even tie-breaking).
- `src/lib/math-fee.cob`: flat + basis-point single-rounded fee calculator with min/max clamping.
- `src/lib/math-split.cob`: deterministic largest-remainder splitter with ascending-account tie breaking.
- `src/lib/sha256.cob`: 100% pure COBOL FIPS 180-4 SHA-256 implementation using unsigned 32-bit `COMP-5` and GnuCOBOL bitwise intrinsics.
- `test/test-math.cob` and `test/test-sha256.cob`: tests covering ties, negatives, the double-rounding proof from [docs/math.md](docs/math.md), half-even vs. half-away divergence, fee splits, `ON SIZE ERROR`, and official NIST SHA-256 test vectors.

**Exit:** All arithmetic and SHA-256 unit tests pass with zero warnings and pass the COBOL auditor.

## Wave 3: Nightly batch engine, guardrails, escrows, HITL and chain verifier (complete)

- `src/ledgerbol-init.cob`: initializes genesis `master.g0000`, `control.dat`, COA, registered agents and default `schedules/{rates,fees,standing}.dat`.
- `src/ledgerbol-batch.cob`:
  - Verifies opening master SHA-256 against `control.dat`.
  - Ingests agent inboxes (`H`/`D`/`T`), skips missing files, skips duplicate/stale batch sequences idempotently, rejects entire files on trailer mismatch (`E005`-`E007`).
  - Validates account status (`A`/`F`/`S`/`C`), ownership, single-txn caps, daily velocity caps, credit limits, atomic `CMP` groups, escrow lifecycle (`HLD`/`CAP`/`REL`/expiry), and HITL suspense routing (`H001`) + operator `APR`/`REJ`/`FRZ`/`UFR`.
  - Runs COBOL `SORT` and old-master/new-master merge posting, standing orders, nightly tiered interest and split fees.
  - Proves all 7 invariants (Transaction Balance, Trial Balance = 0, Roll-Forward, Control Totals, Escrow Conservation, Hash Chain Continuity, Zero Normalization) before writing `master.gNNNN` and flipping `control.dat`.
  - Supports `DRY-RUN` mode and emits per-agent settlement advice (`reports/advice/<agent-id>.gNNNN.txt`).
- `src/ledgerbol-verify.cob`: independent genesis-to-tip replay verifier checking every generation's trial balance, roll-forward and SHA-256 chain seal.
- `test/test-batch.cob`: integration tests covering valid multi-agent posting, bad trailer rejection, idempotent re-run, compound rejection, escrow lifecycle, HITL suspense + operator approval, freeze enforcement, dry-run non-mutation, tamper detection and genesis replay verification.

**Exit:** Every batch and verifier test passes; planted tampering halts the batch and leaves the prior master intact.

## Wave 4: 132-column greenbar audit report and golden proof (complete)

- `src/ledgerbol-report.cob`: generates paginated 132-column `reports/greenbar.gNNNN.txt` and `reports/greenbar.txt` with COA class control breaks, 7-invariant proof scorecard, trial balance, per-agent statements, escrow and HITL registers, reject register and rounding-account drift section.
- Negative-zero formatting test proving packed `x'0D'` always formats as `0.00`.
- Committed golden fixture test verifying byte-for-byte reproducibility of the sample day greenbar report.

**Exit:** Greenbar report matches the committed expected fixture byte-for-byte; negative-zero test passes.

## Wave 5: 3270-style phosphor inquiry terminal (complete)

- `src/ledgerbol-inquiry.cob`: 80x24 curses `SCREEN SECTION` terminal in phosphor green with F2 amber toggle, featuring 7 screens (Main Menu, Account Directory & Lookup, Account Detail & Paged Journal History with F7/F8, Trial Balance & Invariants, Holds & HITL Queue, Reject Browser, Help).
- Automated scripted terminal harness test walking from Main Menu -> Account Lookup -> Account Detail & Paged Journal -> Exit, verifying displayed balances, journal lines and phosphor SGR codes.

**Exit:** Scripted terminal session passes end-to-end and passes the COBOL auditor.

## Wave 6: 7-day multi-agent simulation, security hardening and CI (complete)

- `test/sim-7day.cob`: pure-COBOL 7-day multi-agent economy workload (8 distinct agents including an active `OPERATOR` and a misbehaving `ROGUE-BOT`) exercising transfers, compound splits, escrows, HITL approvals and expiries, daily interest, tiered split fees, freezes, bad trailers and duplicate re-runs across 7 consecutive generations, followed by `ledgerbol-verify` full-chain replay and a 7-day rounding-account drift summary.
- `.github/workflows/ci.yml`: GitHub Actions workflow on `ubuntu-latest` that installs/builds GnuCOBOL 3.2 and executes `./build.sh test`.

**Exit:** Full 7-day simulation closes all 7 generations cleanly, `ledgerbol-verify` validates `g0000`..`g0007`, auditor passes, and CI is green on `main`.
