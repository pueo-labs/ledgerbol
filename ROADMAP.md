# Roadmap

ledgerbol is built in disciplined, verifiable **waves**. Every wave ships working COBOL code, automated COBOL tests, and a hard exit gate before the next wave begins. All waves strictly obey the language rule in [README.md](README.md) and the gates in [AGENTS.md](AGENTS.md).

**CI.** This is a public repository, so GitHub Actions workflows run exclusively on GitHub-hosted runners (`ubuntu-latest`) with GnuCOBOL 3.2 (never self-hosted runners, never `cancel-in-progress: true`). [Dependabot](.github/dependabot.yml) checks workflow actions daily. Minor and patch updates share a pull request. Major upgrades get separate reviews.

**Testing.** Test programs under `test/` are COBOL, print `PASS` or `FAIL` and set a nonzero `RETURN-CODE` on any failure. `build.sh` drives them and adds independent checks, such as Python `hashlib` against the COBOL hashes. `./build.sh test` runs the static auditor first and then every test suite, with independent groups side by side.

## What this is for

ledgerbol is a deterministic, replayable gate between untrusted agent proposals and committed state, and it leaves evidence that others can check again. The next waves deepen that, not raw speed: test whether the gate helps, and let independent code reach the same verdict.

## Next waves (planned)

| Order | Wave | Exit gate |
| --- | --- | --- |
| Next | Seal the schedules, so that a verifier can compute interest and fees again ([#29](https://github.com/pueo-labs/ledgerbol/issues/29)) | The ledger `valid-wrong-interest` fails without a checkpoint |
| Complete | Seal agent inputs (`MF-VER|4`) and replay decisions independently ([#36](https://github.com/pueo-labs/ledgerbol/issues/36)) | `ledgerbol-verify --decisions` replays every `MF-VER|4` night purely from `master/` across all 34/34 `E0xx` refusal codes + `H001`/`H002` (including PQ/LMS/quorum/revocations/`ROT` and repeating-group holds), catches resealed decision forgeries without a checkpoint, and is tested by Episode 6 ([The Second Night Shift](docs/night-shift/episode-6-the-second-night-shift.md)) |
| Next | A home outside this repository for a second verifier ([#18](https://github.com/pueo-labs/ledgerbol/issues/18)) | Its own checks judge `vectors/ledgers/` the same way |

## Test tooling alongside the planned waves

- [Reduce a synthetic history](docs/recovery.md#frozen-field-trial)
  ([#43](https://github.com/pueo-labs/ledgerbol/issues/43)). Complete for
  transfers and holds. Across 20 independent field edits, linked choices
  reduced rows by a median 37.67x versus 2.97x for whole nights. Both
  methods reproduced every discrepancy twice and all clean controls
  passed. Keep the linked search for this grammar. Approvals and reversals
  need their own dependency rules before expanding the scope.
- [Compare two builds](docs/benchmarks.md#compare-two-local-builds-on-identical-work)
  on the same synthetic input ([#45](https://github.com/pueo-labs/ledgerbol/issues/45)).
  Frozen 20-comparison trial (`ORDER_SEED=20261229`, 20 pairs per case,
  zero new product code) measured 0/10 false alarms on identical builds,
  10/10 exact single-phase localizations with 0 unaffected phases flagged
  and 0 order conflicts, and 0/10 phase localizations for the wall-only
  control. Blinded human reviewer timing (Step 4) remains open.

## Wave 34: The Night Shift (complete in v5.5.0)

| Wave | Outcome |
|---|---|
| 34. A story that is also a test | **Complete:** four comic episodes in [docs/night-shift/](docs/night-shift/README.md) about agents who want a boat, a pizza and a different past. Every ledger line in them is real output. `./build.sh test` plays them again and fails when the ledger no longer says what the script says. |

## Wave 33: review and hardening (complete in v5.5.0)

| Wave | Outcome |
|---|---|
| 33. Bug hunt and security review | **Complete:** three reviews that did not trust the author went through the batch, the command line tools and the evidence programs. What they confirmed was fixed, or documented where it is meant to be so. The main defects: a reversal took in the payment of another agent with the same reference, a dry run wrote into the working files of a running close, an emptied old journal made its references free again, a schedule row with a decimal point was read as another amount, `ledgerbol-init` replaced an existing ledger, a hold could be captured after its last day when nights were skipped, a new signing key accepted a seed that anybody can guess, and a swap could be called final from unverified evidence. |

## Wave 31: rules for judging a ledger (complete in v5.5.0)

| Wave | Outcome |
|---|---|
| 31. Ledger corpus and a second verifier ([#18](https://github.com/pueo-labs/ledgerbol/issues/18)) | **Complete, except for a public home of the second verifier:** [vectors/ledgers/](vectors/ledgers/) has 65 small ledgers with their verdict and the rule they break. A second verifier in another language was written from [SPEC.md](SPEC.md) alone, without the source here. It gives the same verdict and names the same rule for all 65, and agreed on 1,800 ledgers with random changes. On the way it found 13 differences and more than 25 unclear points. The text now answers them, and `ledgerbol-verify` became stricter about file form, order, dates and counts. |

## Wave 32: one payment per reference (complete in v5.5.0)

| Wave | Outcome |
|---|---|
| 32. Payment references and shared rules ([#24](https://github.com/pueo-labs/ledgerbol/issues/24), [#23](https://github.com/pueo-labs/ledgerbol/issues/23)) | **Complete:** an agent that sends a payment again under a new file number gets `E035` for 30 generations. The window experiment was repeated with the predictions committed first: repeated payments cost 243.64 per trial before and 0.00 now, and nothing else changed. Each agent has a share of 64 holds and 64 approvals. The daily limit counts per date, not per close. A close starts only from files that match their manifest, and one lock is held by the running process, so two closes at the same instant cannot both write. The independent model agrees on 184 seeded nights. |

## Wave 29: witnessed checkpoints (complete in v5.4.0)

| Wave | Outcome |
|---|---|
| 29. Witnesses ([#16](https://github.com/pueo-labs/ledgerbol/issues/16)) | **Complete:** `ledgerbol-witness` signs a checkpoint only if its history contains what it signed before, and stores its state first. `ledgerbol-verify` needs k of n witnesses. Tests cover a fork by the operator, rollback, stale, expired and replayed signatures, lost and damaged state, a stop at every call that changes a file, and two processes at once. Checkpoints now cover every sealed file: before, a rewritten list of refusals got past one. An independent review found ten defects before release, one of them old: a ledger with exactly 10,000 errors passed `ledgerbol-verify` ([docs/witness.md](docs/witness.md)). |

## Wave 30: standard signatures (complete in v5.3.0)

Done before Wave 29, so that witnesses use the standard scheme from the start.

| Wave | Status & verified deliverable |
| --- | --- |
| 30. Standard LMS ([#17](https://github.com/pueo-labs/ledgerbol/issues/17)) | **Complete:** new keys use LMS of RFC 8554 (`LMS_SHA256_M32_H5` or `_H10` with `LMOTS_SHA256_N32_W4`). The RFC 8554 cases match, byte for byte where the RFC gives the private key, and 17 NIST ACVP cases pass. A second verifier written from the RFC checks the envelopes on every run. `L-LMS-SHA256` keys still work. The signer is stopped at every call that changes a file, and signers use one state file at the same time, also through links: no leaf is used twice. A mistake in a key, quorum, policy or revocation file stops the close, and so does an operator listed twice. |

## Wave 28: approvals bound to the item, and one answer per payment (complete in v5.2.0)

| Wave | Status & verified deliverable |
| --- | --- |
| 28. Approval binding and outcome lookup ([#20](https://github.com/pueo-labs/ledgerbol/issues/20)) | **Complete:** an approval carries the SHA-256 of the exact held row, and anything else is refused with `E034`. `ledgerbol pending` and the cockpit (`V`) show every field it covers and the balance after. `ledgerbol lookup` tells an interrupted agent whether a payment posted, was held, refused, skipped or not seen, from verified files only. |

## Waves 26-27: closes that survive interruption, and the central claim measured (complete in v5.1.0)

| Wave | Status & verified deliverable |
| --- | --- |
| 26. Seeded fault simulation ([#19](https://github.com/pueo-labs/ledgerbol/issues/19)) | **Complete:** `tools/faults.sh` stops a nightly close, a period close and recovery at every call that changes a file, and the ledger is always the old or the complete new generation. `ledgerbol-recover` finishes an interrupted commit. Every artifact is synced, read back and counted before the commit, and the sync order is checked from the system call trace. An independent model (`test/sim-model.cob`) agrees with 184 seeded nights of valid and hostile inbox files. Details and known gaps: [docs/recovery.md](docs/recovery.md). |
| 27. Does the window help? ([#15](https://github.com/pueo-labs/ledgerbol/issues/15)) | **Complete:** identical seeded traces through instant and batched arms, with and without limits, with the predictions committed first. The window helps only when someone looks before the close; limits and window cover different faults. One prediction was wrong. Results: [docs/window-experiment.md](docs/window-experiment.md). |

## Waves 21-25: evidence you can lean on (complete in v5.0.0)

| Wave | Status & verified deliverable |
| --- | --- |
| 21. Snapshot evidence gate ([#11](https://github.com/pueo-labs/ledgerbol/issues/11)) | **Complete:** one checker (`src/lib/snap-check.cob`) for MCP, CLI and cockpit re-hashes all 10 artifacts and re-derives the ledger rules; figures are withheld with a state and reason otherwise. Tested over real stdio with missing, malformed, mismatched, over-cap and fully resealed forged snapshots. MCP `2026-07-28` without a handshake, `2025-11-25` still accepted. |
| 22. Benchmarks owned by COBOL ([#10](https://github.com/pueo-labs/ledgerbol/issues/10)) | **Complete:** generator and result checks in COBOL (`test/ledgerbol-gen.cob`, `test/test-bench-oracle.cob`), shell only starts and times processes. Weak scaling at 1/2/4/8 workers, uniform versus hot account, interrupted close, per-phase peak memory. |
| 23. Growing ledger ([#12](https://github.com/pueo-labs/ledgerbol/issues/12)) | **Complete:** last close versus full replay at depths 1, 30, 90 and 365, with and without a held checkpoint, plus damage and substitute-history controls. |
| 24. Block hashing and README ([#13](https://github.com/pueo-labs/ledgerbol/issues/13)) | **Complete:** file hashes read 4,096 bytes per `READ` with a proven final length, checked against independent implementations. README shows two images; the rest are in [docs/screenshots.md](docs/screenshots.md). |
| 25. Merkle node format 2 ([#14](https://github.com/pueo-labs/ledgerbol/issues/14)) | **Complete:** nodes bind both child sums, so one root cannot tell two depositors different stories. Older generations still replay. |

## Waves 15-20 & Operator Workbench: research reference build-out (complete in v4.0.0)

The goal is a 100% pure-COBOL reference system that a separate team can reproduce and challenge, not a financial service. Synthetic units and generated test data only; zero network sockets, zero C calls, zero real rails.

| Wave | Status & verified deliverable |
| --- | --- |
| 15. Recoverable close ([#1](https://github.com/pueo-labs/ledgerbol/issues/1)) | **Complete:** single-writer `master/batch.lock`, fail-closed strict CLI parser (`rc=2`), identical replay (`E003`) vs. conflicting retry (`E044`), self-sealing 10-artifact `master/manifest.gNNNN`, isolated `DRY-RUN --out-dir`, external checkpoint rollback/fork verification (`ledgerbol-verify --checkpoint`), and `test-wave15-assert`. |
| 16. Scale with evidence ([#4](https://github.com/pueo-labs/ledgerbol/issues/4)) | **Complete:** phase timing (`master/metrics.gNNNN`), pure-COBOL deterministic seeded generator (`test/ledgerbol-gen.cob`), stress/over-cap oracle (`test/test-wave16-stress.cob`), `O(log N)` binary search in `FIND-ACCOUNT`, and endian-independent 256x256 byte-lookup SHA-256 (4.34x measured PQ speedup, byte-for-byte identical outputs; [docs/benchmarks.md](docs/benchmarks.md)). |
| 17. Verifiable receipts & beyond-CNSA custody ([#2](https://github.com/pueo-labs/ledgerbol/issues/2)) | **Complete:** 100% pure-COBOL FIPS 180-4 `SHA-512` (`src/lib/sha512.cob`, NIST verified), `POLICY|STRICT` v2 dual-hash (`SHA-256` + `SHA-512`) envelopes with ledger/purpose/expiry/revocation enforcement (`E045`-`E047`), durable crash-safe leaf allocation (`KEYGEN-SAFE`/`SIGN-SAFE`, zero secrets on argv), and full red-team suite (`test/test-wave17-redteam.cob`; [docs/pq-profile.md](docs/pq-profile.md)). |
| 18. Agent interoperability ([#3](https://github.com/pueo-labs/ledgerbol/issues/3)) | **Complete:** local read-only pure-COBOL MCP `2026-07-28` stdio server (`src/ledgerbol-mcp.cob`), Agent Skill ([skills/ledgerbol-reconcile/SKILL.md](skills/ledgerbol-reconcile/SKILL.md)), cross-principal scope denial (`-32003`), traversal/parse/write-tool negative controls, and byte-identical snapshot immutability proof (`test/test-mcp.cob`). |
| 19. Crypto-style reconciliation ([#5](https://github.com/pueo-labs/ledgerbol/issues/5)) | **Complete:** dual-node offline reconciler (`src/ledgerbol-reconcile.cob`) enforcing per-asset conservation across distinct synthetic units (`SYN-USD`/`SYN-JOULE`) and classifying swaps into `FINAL`, `REFUNDED`, and `UNRESOLVED` (`rc=3`) with `--json` receipts. |
| 20. Money-mechanics lab ([#6](https://github.com/pueo-labs/ledgerbol/issues/6)) | **Complete:** pure-COBOL double-entry lab (`src/ledgerbol-lab.cob`) and claim cards ([docs/money-lab.md](docs/money-lab.md)) for `LOAN-CREATION`, `ILLIQUIDITY`, and `AUDIT-SCOPE` (`BASE`, `STRESS`, `BAD-POST`), plus post-singularity scarcity & ethical guardrails note ([docs/post-singularity-economics.md](docs/post-singularity-economics.md)). |
| Operator UI & Safe CLI ([#8](https://github.com/pueo-labs/ledgerbol/issues/8)) | **Complete:** safe COBOL CLI front-door (`src/ledgerbol.cob`, [docs/cli-contract.md](docs/cli-contract.md)) supporting space paths, `--json`, `status`/`receipt`/`explain`, and enhanced 3270 Close Cockpit (`src/ledgerbol-inquiry.cob`) with evidence state, Exception Triage (`X`), zero-ANSI plain shift receipts (`Y`), and Green/Amber/Monochrome palettes. |

Design feedback: the [simulated COBOL, incumbent-bank and new-rails review](https://github.com/pueo-labs/ledgerbol/issues/1#issuecomment-7523741879) sets a shared acceptance demo: independently verify a synthetic proposal through the close, interrupt and restore, then reconcile the resulting balances and receipt. Fictional reviewers, not endorsements. Each wave should keep an exact-revision runnable receipt, its counterexample, and what remains unproved. No release or external integration follows automatically from a green result.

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
- `test_audit_planted` in `build.sh` + planted violation fixtures proving the auditor catches every violation class.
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
- `test/test-batch-gen.cob` and `test/test-batch-assert.cob`: integration tests covering valid multi-agent posting, bad trailer rejection, idempotent re-run, compound rejection, escrow lifecycle, HITL suspense + operator approval, freeze enforcement, dry-run non-mutation, tamper detection and genesis replay verification.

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

- `test/sim-7day-gen.cob` and `test/sim-7day-assert.cob`: pure-COBOL 7-day multi-agent economy workload (8 distinct agents including an active `OPERATOR` and a misbehaving `ROGUE-BOT`) exercising transfers, compound splits, escrows, HITL approvals and expiries, daily interest, tiered split fees, freezes, bad trailers and duplicate re-runs across 7 consecutive generations, followed by `ledgerbol-verify` full-chain replay and a 7-day rounding-account drift summary.
- `.github/workflows/ci.yml`: GitHub Actions workflow on `ubuntu-latest` that installs/builds GnuCOBOL 3.2 and executes `./build.sh test`.

**Exit:** Full 7-day simulation closes all 7 generations cleanly, `ledgerbol-verify` validates `g0000`..`g0007`, auditor passes, and CI is green on `main`.

## Wave 7: Dynamic account lifecycle, weighted splits, reversals and auditor Rule 7 (complete)

- `tools/audit/ledgerbol-audit.cob`: added Rule 7 (`RULE-SCOPE`) catching nested arithmetic verbs inside `ON SIZE ERROR` plus a 7th planted violation fixture (`bad-scope.cob`), and fixed back-to-back tracked verb classification.
- `src/ledgerbol-batch.cob`: added `OPN` (dynamic sorted account opening), `LIM` (live policy guardrail updates), `CLS` (safe zero-balance / zero-open-hold closure with `E032`), `SPL` (weighted multi-party exact splits via `MATH-SPLIT`), and `REV` (immutable reversing entries from previous generation journal with `E033` and duplicate/close guards).
- Updated `ledgerbol-verify` and `ledgerbol-report` to replay and report seamlessly across dynamically opened accounts.

**Exit:** All 5 new opcodes pass positive and adversarial tests; `ledgerbol-verify` proves roll-forward across dynamic account openings.

## Wave 8: Period-end P&L close, inbox packager and CSV exporter (complete)

- `src/ledgerbol-close.cob`: closes temporary Class 4 Revenue and Class 5 Expense accounts into `31000000 Retained Earnings`, preserves SHA-256 chain continuity across closes, and emits a 132-column Income Statement and Post-Closing Balance Sheet (`reports/income-stmt.txt`).
- `src/ledgerbol-inbox.cob`: pure-COBOL agent inbox packager (`BUILD` from pipe-delimited staging files with automatic control totals and account hash) and pre-flight validator (`CHECK`).
- `src/ledgerbol-export.cob`: pure-COBOL RFC-4180 CSV exporter (`reports/accounts.csv` and `reports/journal.csv`).

**Exit:** Period-end close zeros all P&L accounts with TB = `0.00`, `ledgerbol-verify` replays across the close, `inbox CHECK` catches corrupted trailers, and CSV exports match closing state.

## Wave 9: 3270 Guardrails/P&L views, 1,000-tie rounding proof and 30-day stress close (complete)

- `src/ledgerbol-inquiry.cob`: added Screen 8 (`G` Agent Policy Guardrails Matrix) and Screen 9 (`I` Live Income Statement / P&L view), verified by scripted PTY walk (`test/test-inquiry.cob`).
- `test/test-rounding-drift.cob`: empirical 1,000-accrual tie study proving half-even achieves `0.00` drift vs. `+5.00` systematic upward bias under half-away-from-zero.
- 30-day continuous nightly close + month-end P&L close (`g0000`..`g0031`), all 32 generations independently replayed and proved by `ledgerbol-verify`.

**Exit:** All 37 COBOL files compile with zero warnings, 547+ statements pass all 7 auditor rules, all unit/security/v2/7-day/30-day tests pass locally and in CI, and `v2.0.0` is released.

## Wave 10: Canonical protocol specification and research CYA (complete)

- `DISCLAIMER.md`: explicit non-financial, non-monetary research notice, no-advice boundary, and experimental pure-COBOL cryptography notice (not FIPS-validated or side-channel hardened).
- `SPEC.md`: canonical v3.0 implementation-independent protocol specification covering the deterministic state transition function, exact decimal rules, `L-LMS-SHA256`, `MST-SHA256`, HTLC atomic swaps, M-of-N quorum governance, and reason codes `E040`-`E043`.
- Updated `PRINCIPLES.md` for the air-gapped, post-quantum verifiable batch settlement framework.

**Exit:** Protocol specification and disclaimers are complete and aligned with implementation.

## Wave 11: 100% pure-COBOL post-quantum `L-LMS-SHA256` signatures (complete)

- `src/lib/sha256.cob`: optimized bitwise nibble lookup tables (`COMP-5`) for high-throughput pure-COBOL hashing.
- `src/lib/pq-lms.cob`: stateful Merkle hash-based signature scheme modeled on NIST SP 800-208 / RFC 8554 (`w=4`, 133 Winternitz chains, height `h=1..10`), supporting `K` (Keygen), `S` (Sign), and `V` (Verify).
- `src/ledgerbol-pq.cob`: standalone CLI (`KEYGEN`, `SIGN [APPEND]`, `VERIFY`).
- `test/test-pq.cob`: 9/9 unit tests covering keygen, multi-leaf sign/verify, and forgery rejection across message, WOTS chain, auth path, leaf index, and root tampering.

**Exit:** `test-pq` passes 9/9 with zero warnings and passes all 7 auditor rules.

## Wave 12: Maxwell Signed-Balance Merkle Sum Trees (`MST-SHA256`) (complete)

- `src/lib/merkle-sum.cob`: binary SHA-256 sum tree committing every account balance and proving global `0.00` trial balance at the root, with `O(log N)` inclusion proofs (node rule replaced in Wave 25).
- `src/ledgerbol-prove.cob`: standalone CLI (`ROOT`, `PROVE`, `VERIFY`) for publishing roots and verifying inclusion proofs.
- `test/test-merkle.cob`: 8/8 unit tests verifying balanced tree builds, all leaf proofs, 1-cent balance lie detection, sibling tamper detection, and unbalanced root rejection.

**Exit:** `test-merkle` passes 8/8 and `ledgerbol-prove VERIFY` catches 1-cent tampered proofs.

## Wave 13: Batch PQ auth, M-of-N quorum, `ROT`, HTLC atomic swaps & Merkle verification (complete)

- `src/ledgerbol-batch.cob`: integrated optional per-agent PQ key enforcement (`schedules/pq-keys.dat`, monotonic leaf binding `SIG-LEAF-IDX == seq - 1`, `E040`), `ROT` key rotation (`E043`), M-of-N PQ operator quorum (`schedules/quorum.dat`, duplicate-signer replay protection, `E041`), HTLC hash-locked escrows (`master/htlc.gNNNN`, SHA-256 preimage capture `E042`, early-cancel protection `E022`), and automatic `master/merkle.gNNNN` + advice `MERKLE-SUM-ROOT` publishing.
- `src/ledgerbol-close.cob`: carries forward `master/htlc.gNNNN` across period-end closes and publishes post-closing `master/merkle.gNNNN`.
- `src/ledgerbol-verify.cob`: independently recomputes and verifies `master/merkle.gNNNN` on every generation during genesis-to-tip replay.
- `test/test-v3-assert.cob` & `build.sh`: end-to-end verification of PQ `E040` rejection, valid signed posting, `ledgerbol-prove` tamper detection, `ROT`, 2-of-3 quorum with duplicate replay rejection, and a full air-gapped 2-bank HTLC atomic swap across two independent clearinghouses.

**Exit:** Full v3.0 PQ/quorum/Merkle/HTLC integration suite passes cleanly.

## Wave 14: Canonical conformance vectors, 3270 Merkle view, security audit & v3.0.0 release (complete)

- `vectors/conformance-v3.dat` & `test/test-conformance.cob`: canonical `SPEC.md` test vectors (FIPS 180-4 SHA-256, `L-LMS-SHA256`, `MST-SHA256`, exact decimal math), independently cross-verified bit-for-bit against Python `hashlib.sha256`.
- `src/ledgerbol-inquiry.cob`: live `MERKLE SUM ROOT` display on Screen `T` (Trial Balance) and `E040`-`E043` reference on Screen `H`.
- Full security hardening pass (strict 64-hex validation, signature/proof truncation checks, buffer clearing, HTLC early-cancel lock, period-end HTLC continuity).

**Exit:** All 45 COBOL files compile with zero warnings, 740+ statements pass all 7 auditor rules, full test suite passes locally and in CI, and `v3.0.0` is released.
