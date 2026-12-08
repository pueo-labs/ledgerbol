# Scale envelope, phase metrics, and measured optimizations

This report records the verified capacity envelope, phase-level instrumentation, and before/after measurements on GnuCOBOL 3.2 (WSL2 Ubuntu 20.04, x86_64, pure ISO COBOL with zero external C calls).

## 1. Explicit Supported Envelope (Single Clearinghouse Instance)

| Dimension | Hard Cap | Over-Cap Behavior |
|---|---:|---|
| Accounts in master (`WS-ACCT-TBL`) | 256 | `LOAD-OPENING-MASTER` aborts fail-closed (`rc=2`); prior generation unchanged |
| Registered agents (`WS-AGENT-TBL`) | 64 | Bounded registration |
| Staged details per inbox (`WS-STG-TBL`) | 256 | Entire inbox rejected cleanly with `E008` (zero truncation, zero partial posting) |
| Active escrow / HTLC holds | 256 | Rejected with `E021` / `E042` |
| Active HITL pending queue | 256 | Rejected with `E021` |
| Maxwell Merkle Sum Tree leaves | 256 (`depth <= 8`) | Bounded power-of-two padding |
| Generation counter (`CTRL-GEN-NUM`) | 9,999 | Fail-closed rollover refusal at `g9999` (`rc=2`) |

For horizontal scaling beyond a single clearinghouse (including high-latency or delay-tolerant multi-region / space-link research topologies), independent clearinghouses scale horizontally without shared state and settle across boundaries using air-gapped HTLC atomic swaps (`SPEC.md` section 5).

## 2. Measured Baseline vs. Candidate Optimization (Zero Cent / Zero Byte Divergence)

Workload: deterministic 100% pure-COBOL seeded generator (`bin/ledgerbol-gen BALANCED 42 200 20261202 1`), producing 200 transfers (424 journal legs, 20 accounts, 8 agents, full SHA-256 chain + Maxwell Merkle Sum Root + 10-artifact canonical manifest).

| Benchmark | Baseline (`-O0`, linear `FIND-ACCOUNT`, 4-bit nibble SHA-256) | Candidate (`-O2`, `O(log N)` binary search, 256x256 byte SHA-256) | Measured Change | Output Equivalence |
|---|---:|---:|---:|---|
| `test-pq` (`L-LMS-SHA256`, `h=2`, 9 tests) | `61.65 s` | `14.22 s` | **4.34x faster** | Identical root `c1596d7e2e0f5a14...` |
| 200-txn close `TOTAL` (`master/metrics.g0001`) | `12,920 ms` | `10,220 ms` | **-21%** | Byte-identical `master.g0001` & `journal.g0001` |
| 200-txn close `LOAD` phase | `470 ms` | `400 ms` | -15% | Verified |
| 200-txn close `INGEST` phase | `3,230 ms` | `2,510 ms` | -22% | Verified |
| 200-txn close `SORT` + merge phase | `30 ms` | `40 ms` | Within 10ms timer jitter | Verified |
| 200-txn close `INV` (7 invariants) | `10 ms` | `0 ms` | < 10ms resolution | Verified |
| 200-txn close `COMMIT` (seals + Merkle + manifest) | `9,160 ms` | `7,240 ms` | -21% | Verified |

Exact verified SHA-256 hashes matched byte-for-byte between baseline and candidate:
- `master/master.g0001`: `bef098f2a1735549d4520ce367927a00772f1c53b1af35cc341b1450ffaca695`
- `master/journal.g0001`: `5f4a97343368e8dcea0c3c5281f502b27cdab407aedd6f3fc12536ca2bde4981`

## 3. Honest Bottleneck & Instrumentation Notes

- **Timer resolution:** Phase timings in `master/metrics.gNNNN` use ISO COBOL `FUNCTION CURRENT-DATE` (10ms centisecond resolution, midnight-rollover safe) so zero OS-specific C calls are introduced.
- **Dominant remaining cost:** `COMMIT` and `INGEST` file hashing in pure-COBOL `src/lib/sha256.cob` read 1 byte per `RECORD SEQUENTIAL` `READ` to handle arbitrary non-block-aligned file lengths portably, and `ROTR-32` uses `DIVIDE ... REMAINDER`. Higher-cardinality experiments (1K/10K accounts) require streaming old-master/new-master merge and chunked file reads before growing in-memory `OCCURS` tables.
- **Reproduce locally:** Run `./build.sh test-w16`.
