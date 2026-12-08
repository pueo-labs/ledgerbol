# Scale Envelope, Phase Metrics & Multi-Round Measured Benchmarks

This report records the verified single-instance capacity envelope, automated multi-scale benchmark suite (`./build.sh bench`), and measured pure-COBOL optimization rounds on GnuCOBOL 3.2 (Ubuntu Linux, x86_64, 100% pure ISO COBOL with zero external C calls).

## 1. Explicit Supported Envelope (Single Clearinghouse Shard)

| Dimension | Hard Cap | Over-Cap Behavior |
|---|---:|---|
| Accounts in master (`WS-ACCT-TBL`) | 256 | `LOAD-OPENING-MASTER` aborts fail-closed (`rc=2`); prior generation unchanged |
| Registered agents (`WS-AGENT-TBL`) | 64 | Bounded registration |
| Staged details per inbox (`WS-STG-TBL`) | 256 | Entire inbox rejected cleanly with `E008` (zero truncation, zero partial posting) |
| Active escrow / HTLC holds | 256 | Rejected cleanly before posting with `E021` / `E042` |
| Active HITL pending queue | 256 | Rejected with `E021` |
| Maxwell Merkle Sum Tree leaves | 256 (`depth <= 8`) | Bounded power-of-two padding |
| Generation counter (`CTRL-GEN-NUM`) | 9,999 | Fail-closed rollover refusal at `g9999` (`rc=2`) |

For horizontal scaling from a laptop PC up to massive federated throughput, see [docs/scale-architecture.md](scale-architecture.md).

## 2. Multi-Round Pure-COBOL Cryptographic Optimization Progression

Every round preserves 100% pure ISO COBOL, zero external C calls, endian independence, and exact bit-for-bit NIST FIPS 180-4 / FIPS 202 / `vectors/conformance-v3.dat` equivalence.

| Optimization Round | Technique (100% Pure ISO COBOL) | `test-pq` (`L-LMS-SHA256`, `h=2`, 9 tests) | Cumulative Speedup | Equivalence |
|---|---|---:|---:|---|
| **Baseline (v3.0.0)** | `-O0`, linear `FIND-ACCOUNT`, 4-bit nibble loop `SHA-256`, `FUNCTION MOD`, `DIVIDE` in `ROTR-32` | `61.650 s` | 1.0x | Root `c1596d7e2e0f5a14...` |
| **Round 1 (Wave 16)** | `-O2` on `src/lib/*.cob`, `O(log N)` binary search `FIND-ACCOUNT`, 256x256 byte XOR/AND tables | `14.220 s` | **4.34x** | Bit-identical |
| **Round 2 (GF(2) tables)** | GF(2)-linear 4x256 precomputed byte-slice tables for `Sigma0`, `Sigma1`, `sigma0`, `sigma1`; inline `CH`/`MAJ`; zero `DIVIDE` and zero `FUNCTION MOD` in 64-round loop; `HEX256` output | `3.364 s` | **18.3x** | Bit-identical |
| **Round 3 (Zero-`cob_move` + `PQ-LMS` structs)** | Native `USAGE BINARY-LONG UNSIGNED` registers + `USAGE BINARY-CHAR UNSIGNED` direct byte `REDEFINES` (eliminating `cob_move` in `COMPRESS-BLOCK`), `WS-CH-IN` byte feed, fixed-layout `REDEFINES` buffers in `pq-lms.cob` | **`0.649 s`** (median of 3: `0.649s / 0.649s / 0.650s`) | **95.0x** | Bit-identical |

Exact verified Wave 16 deterministic batch digests (zero cent / zero byte divergence across all rounds):
- `master/master.g0001`: `bef098f2a1735549d4520ce367927a00772f1c53b1af35cc341b1450ffaca695`
- `master/journal.g0001`: `5f4a97343368e8dcea0c3c5281f502b27cdab407aedd6f3fc12536ca2bde4981`

## 3. Automated Multi-Scale Benchmark Results (`./build.sh bench`, Native Linux Storage)

Run `./build.sh bench` to reproduce all measurements automatically on your machine. Measurements below were recorded on native Linux ext4 storage (WSL2 Ubuntu, x86_64):

| Benchmark | Workload | Measured Wall Time | Throughput | Verification |
|---|---|---:|---:|---|
| **BENCH-1: PQ Crypto** | `test-pq` (`L-LMS-SHA256` keygen + sign + 7 verify/tamper tests, 3 rounds) | `0.649 s` median (`0.649s..0.650s`) | 100% pure COBOL | `9/9 PASS` |
| **BENCH-2: Dual-Family NIST Hashes** | `test-sha256`, `test-sha512`, `test-sha3-512` (FIPS 180-4 & FIPS 202) | `38.5 ms` / `38.3 ms` / `36.2 ms` | All < 40 ms | `18/18 PASS` |
| **BENCH-3a: PC Single-Node (200 txns)** | 1 agent, 200 txns, 424 legs, Merkle Sum Root, 10-artifact manifest | Batch `0.105 s` (`TOTAL=100ms`), Verify `0.082 s` | **`1,902 txns/s`** | `TB=0.00`, `VERIFY PASS` |
| **BENCH-3b: PC Single-Node (1,000 txns)** | 5 agents x 200 txns, 2,024 legs, Merkle Sum Root, 10-artifact manifest | Batch `0.323 s` (`TOTAL=320ms`), Verify `0.231 s` | **`3,100 txns/s`** (`6,266 legs/s`) | `READ=001000`, `POST=001000`, `VERIFY PASS` |
| **BENCH-4: 8-Shard Parallel Clearinghouse** | 8 independent COBOL shards x 1,000 txns = **8,000 txns** (16,192 legs), 8x Merkle + Manifest + Verify | Close **`0.452 s`** (max shard `0.451 s`), Verify **`0.267 s`** (max shard `0.263 s`) | **`17,695 txns/s`** close (**`35,389 legs/s`**); **`29,984 txns/s`** replay | `8/8 shards TB=0.00`, `VERIFY PASS` |

Phase breakdown from COBOL `master/metrics.g0001` (1,000-txn PC single-node close):
- `LOAD=20ms`, `INGEST=80ms`, `POST=0ms (<10ms)`, `SORT=10ms`, `INV=0ms (<10ms)`, `COMMIT=210ms`, `TOTAL=320ms`.

## 4. Filesystem & Instrumentation Notes

- **Timer resolution:** `master/metrics.gNNNN` uses ISO COBOL `FUNCTION CURRENT-DATE` (10ms centisecond resolution, midnight-rollover safe) so zero OS-specific C calls are required.
- **Storage sensitivity:** File hashing (`SHA-256`, `SHA-512`, `SHA3-512`) streams 1 byte per `RECORD SEQUENTIAL` `READ` for portable handling of arbitrary non-block-aligned files. On native local filesystems (Linux ext4, NVMe, tmpfs), the OS page cache makes 1,000-txn closes finish in `320 ms`. On cross-OS network/9P bridges (such as WSL2 `/mnt/c`), per-read IPC latency dominates; run production or benchmark workloads on native local storage.
- **Reproduce locally:** Run `./build.sh bench` (multi-scale benchmark suite) or `./build.sh test-w16` (deterministic hash-equivalence and stress checks).
