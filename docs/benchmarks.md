# Benchmarks and Capacity Envelope

Synthetic closes on one host. These numbers are not cross-ledger throughput and not a qualification of any real system. Every timing below comes with raw rows in [docs/data/](data/), and every timed run also passed exact count, total and digest checks written in COBOL.

## 1. Explicit Supported Envelope (Single Clearinghouse Shard)

| Dimension | Hard Cap | Over-Cap Behavior |
|---|---:|---|
| Accounts in master (`WS-ACCT-TBL`) | 256 | `LOAD-OPENING-MASTER` aborts fail-closed (`rc=2`); prior generation unchanged |
| Registered agents (`WS-AGENT-TBL`) | 64 | Bounded registration |
| Staged details per inbox (`WS-STG-TBL`) | 256 | Entire inbox rejected cleanly with `E008` (zero truncation, zero partial posting) |
| Active escrow / HTLC holds | 256 | Rejected cleanly before posting with `E021`; closed holds make room |
| Active HITL pending queue | 256 | Rejected with `E021`; closed items make room |
| Maxwell Merkle Sum Tree leaves | 256 (`depth <= 8`) | Bounded power-of-two padding |
| Generation counter (`CTRL-GEN-NUM`) | 9,999 | Fail-closed rollover refusal at `g9999` (`rc=2`) |

## 2. How it was measured

| Item | Value |
|---|---|
| Date and revision | 2026-12-21, commit `ff9e889`; baseline commit `8f53db4` where named |
| Host | AMD Ryzen 9 5950X, 32 logical cores, Ubuntu 26.04 container on WSL2, GnuCOBOL 3.2.0 |
| Storage | Container overlay filesystem, page cache warm, no fsync (closes sync their files only since Wave 26, after these runs). Cold storage was not measured |
| Clock | Wall time from bash `EPOCHREALTIME` (1 ms, not monotonic). Phase times from COBOL `CURRENT-DATE` in 10 ms steps, so `0` means under one step |
| Load | 0% of host CPU busy before each suite of the `ff9e889` runs. The baseline run did not record this |
| Repetitions | 5 per arm; tables show median (min to max). Spread is wide, so small differences mean nothing |
| Seed | 42. Fixtures come from `test/ledgerbol-gen.cob` |

Reproduce, each suite on its own on an idle machine:

```sh
./build.sh
BENCH_CSV=scaling.csv bash tools/bench.sh scaling   # also: micro, hot, growth
```

One shard fixture is `./bin/ledgerbol-gen RING 42 200 20261202 1 inbox`: five agents, 200 transfers each, 1,000 posted details and 2,024 journal legs including nightly interest. Counts are read from the close receipts. CI runs a tiny version (`tools/bench.sh smoke`) for correctness only; there is no timing gate.

### Compare two local builds on identical work

Use `pair` to check a suspected slowdown in a compatible local build.
Build both revisions first. A is this checkout, B is the trusted local
directory containing the other `ledgerbol-batch` executable. Set B to
`./bin` for an identical-build control. Use a fresh CSV path per run.
Set `BENCH_PAIR_PER_AGENT` (1 through 256, default 200) to match short or
long RING workloads.

```sh
BENCH_OTHER_BIN=../other/bin BENCH_REPS=20 BENCH_CSV=pair.csv bash tools/bench.sh pair
awk -v pairs=20 -f tools/pair-report.awk pair.csv
awk -v pairs=20 -v wall_only=1 -f tools/pair-report.awk pair.csv
```

The runner makes the RING fixture above once and copies it into a fresh
directory for each close. Odd pairs run A then B, even pairs B then A.
The default is 20 pairs. Choose an even count from 2 through 100. Only the
batch binary changes. A's verifier and COBOL oracle check every result.
The master, journal, manifest, control and summary must match the first
A run byte for byte. Missing, duplicate or malformed timing rows stop the
comparison. Do not compare releases that intentionally changed the format.

Read each line as B minus A in milliseconds. The report takes the median
of the paired differences, ranks the six phases from largest increase to
largest decrease and shows total and wall times separately. It also splits
the medians by execution order. A direction requires both order medians to
agree by at least one 10 ms phase tick. A reversal or smaller change stays
unresolved, and the final `DIAGNOSIS` line names a phase only when a
single phase is uniquely slower without a tie. Passing `-v wall_only=1`
produces the wall-time-only control at the same pair budget without phase
rows. This is a diagnostic heuristic, with no significance test or CI
latency threshold. Retain the environment output and both revisions.

#### Frozen 20-comparison trial (#45)

`tools/pair-trial.py` freezes 20 blinded comparisons (`ORDER_SEED=20261229`)
before collecting timings: 10 identical-build negative controls (5 short at
`per_agent=40` / 200 posts and 5 long at `per_agent=200` / 1,000 posts) and
10 single-phase extra-work cases covering all six phases (`LOAD`, `INGEST`,
`POST`, `SORT`, `INV`, `COMMIT`) across short and long workloads with
committed pure-COBOL `SHA256` iteration counts (`600`, `1000`, `1600`).
Zero product code in `src/` is changed: each slowed build is compiled in a
temporary directory from a copy of `src/ledgerbol-batch.cob`, checked by
`bin/ledgerbol-audit` (0 violations), and compiled with the same `cobc`
flags and `build/*.o` objects. All 20 comparisons run sequentially at 20
pairs each (400 pairs, 800 closes), and every close must pass
`ledgerbol-verify`, `test-bench-oracle`, and byte-identical `cmp` across
all five committed files.

```sh
python3 -B tools/pair-trial.py --pairs 20 \
  --summary-csv docs/data/pair-trial-2026-12-29.csv \
  --packets-dir .agents/pair-trial-packets
```

Recorded sequential run on GnuCOBOL 3.2.0 (`ledgerbol-ci:local`, AMD Ryzen 9
5950X WSL2, overlay filesystem, page cache warm, 6% background host CPU
load, 2026-12-29; full 20-row table in
[pair-trial-2026-12-29.csv](data/pair-trial-2026-12-29.csv)):

| Condition | Cases | Correct diagnosis | False alarms | Unaffected phases flagged | Order conflicts |
|---|---:|---:|---:|---:|---:|
| Identical builds (5 short, 5 long) | 10 | 10/10 (`unresolved`) | 0/10 | 0/60 | 0 |
| Planted single-phase work (5 short, 5 long) | 10 | 10/10 exact phase | 0 | 0/50 | 0 |
| Wall-time-only control (same 20 pairs) | 20 | 10/10 detected slower, 0/10 localized | 0/10 | n/a | 0 |

Observed deltas across the 20 cases:
- Identical builds: every phase median was `0` ms (`AB=0`, `BA=0`, `unresolved`); wall medians ranged from `-1` to `+1.5` ms (`unresolved`).
- Planted `600`-unit cases (`LOAD`, `POST`, `INV`): target phase median `+30` ms (`AB=+25..+30`, `BA=+30`), wall `+18` to `+21` ms.
- Planted `1000`-unit cases (`LOAD`, `INGEST`, `POST`, `SORT`): target phase median `+50` ms (`AB=+50`, `BA=+45..+50`), wall `+37` to `+41` ms.
- Planted `1600`-unit cases (`INGEST`, `COMMIT` short and long): target phase median `+70` to `+80` ms (`AB=+70..+80`, `BA=+75`), wall `+65.5` to `+68.5` ms.
- Because `CURRENT-DATE` steps in 10 ms ticks, a phase median can differ from `WALL` by about one tick (~10 ms); treat the report as a phase-localization heuristic rather than a sub-10 ms timer.

What remains open for [#45](https://github.com/pueo-labs/ledgerbol/issues/45):
Step 4 requires timed human reviewers comparing blinded raw tables, ranked
paired reports, and wall-only summaries. Passing `--packets-dir` writes
those blinded packets (`raw/`, `report/`, `wall/`) with the ground truth
separated in `answer-key.csv`. CI runs offline controls
(`tools/check-pair-report.sh`, `tools/check-pair-trial.py`, and
`tools/bench.sh smoke`) for correctness only, with no timing gate.

## 3. Parallel local closes

**Same work per worker (weak scaling).** Each worker closes its own 1,000-post ledger. Preparation and replay are timed separately.

| Workers | Posts | Prepare, ms | Close all, ms | Replay all, ms | One worker's close, ms |
|---:|---:|---:|---:|---:|---:|
| 1 | 1,000 | 138 (97 to 232) | 233 (202 to 518) | 375 (147 to 431) | 220 (191 to 496) |
| 2 | 2,000 | 278 (176 to 293) | 335 (243 to 377) | 237 (194 to 290) | 311 (219 to 359) |
| 4 | 4,000 | 453 (376 to 537) | 323 (211 to 438) | 246 (180 to 334) | 279 (175 to 424) |
| 8 | 8,000 | 851 (680 to 964) | 417 (299 to 526) | 323 (258 to 387) | 321 (252 to 511) |

Eight workers took 1.8 times as long as one at the median, for eight times the work. That is useful, and it is not linear scaling.

**Same total work (strong scaling).** Always eight 1,000-post ledgers, closed and replayed, with a limit on how many run at once.

| At once | Until the last ledger is verified, ms | Speedup |
|---:|---:|---:|
| 1 | 3,715 (2,730 to 4,768) | 1.0 |
| 2 | 1,752 (1,458 to 2,518) | 2.1 |
| 4 | 1,262 (960 to 1,975) | 2.9 |
| 8 | 836 (605 to 1,010) | 4.4 |

The 2.1 at two workers is noise within the spread, not better than perfect scaling. More than eight workers was not measured.

## 4. Reading files in blocks

Through `8f53db4`, hashing a file used one `READ`, and one system call, per byte. `src/lib/file-block.cob` now reads 4,096 bytes at a time. Outputs are byte-identical. Same suite, same host, same day:

| Measure | `8f53db4`, ms | `ff9e889`, ms | Ratio |
|---|---:|---:|---:|
| 1,000-post close, one worker | 972 (964 to 1,143) | 233 (202 to 518) | 4.2 |
| Close all, eight workers | 1,322 (1,163 to 2,431) | 417 (299 to 526) | 3.2 |
| Eight ledgers one at a time, close and replay | 12,459 (10,827 to 14,790) | 3,715 (2,730 to 4,768) | 3.4 |

## 5. Hot account

Both profiles post 1,000 transfers with 2,024 legs and the same total. In `UNIFORM`, account 20000002 is on 400 legs, like each of the other agent accounts. In `SKEWED` it is on 1,000 legs, half of all transfer legs.

| Profile | Close, ms | Replay, ms | Highest memory seen, KB |
|---|---:|---:|---:|
| Uniform | 397 (155 to 452) | 310 (156 to 370) | 6,116 |
| Skewed | 434 (212 to 451) | 339 (297 to 350) | 6,016 |

The ranges overlap: no hot-account penalty is visible at this size. The design makes that likely, since one writer posts from a sorted file and has no row lock to fight over. It does not cover larger ledgers. Phase medians were `INGEST` 100 and 120 ms, `COMMIT` 270 and 280 ms, all other phases 20 ms or less. Per-phase peak memory is in the raw rows.

All five repetitions of a profile committed identical bytes. A close killed before its commit left the previous generation valid, a second close was refused while the lock was held (`rc=3`), and the restarted close then committed the same bytes as an uninterrupted one.

## 6. A growing ledger

100 posted details every night, 20 accounts, empty rate, fee and standing schedules, so nights differ only in history. Journal size is constant at 18,710 bytes per night.

| Nights | Last close, ms | Full replay, ms | Replay per night, ms | Journal legs checked | Files | Bytes in `master/` |
|---:|---:|---:|---:|---:|---:|---:|
| 1 | 81 (64 to 166) | 50 (47 to 66) | 50 | 200 | 20 | 44,571 |
| 30 | 96 (59 to 107) | 727 (670 to 857) | 24 | 6,000 | 368 | 906,741 |
| 90 | 81 (71 to 93) | 4,112 (3,641 to 4,948) | 46 | 18,000 | 1,088 | 3,497,106 |
| 365 | 87 (60 to 202) | 19,169 (14,779 to 32,928) | 53 | 73,000 | 4,388 | 15,786,856 |

- **The nightly close does not slow down with age.** These figures are from v5.0.0, when it read only the previous generation. From v5.5.0 it also reads the journals of the last 30 (`E035`) and checks the opening files against their manifest. On the same machine, 9 repetitions each, page cache warm:

  | Nights | Close v5.4.0, ms | Close v5.5.0, ms |
  |---:|---:|---:|
  | 1 | 53 (49 to 62) | 52 (50 to 55) |
  | 30 | 75 (65 to 88) | 84 (82 to 88) |
  | 90 | 82 (75 to 97) | 99 (89 to 109) |

  The checks added after this run (row counts of the old journals, a stronger table of references) cost about 10% more: 313 to 354 ms at the median for 30 nights with 2,018 legs each, 5 runs.

  The extra work stops growing at 30 nights. The table of references takes about 9 MB more memory (8 MB before, 17 MB now). Raw rows: [bench-2026-12-21-references.csv](data/bench-2026-12-21-references.csv).
- **Full replay grows with history**, and faster than history between 30 and 90 nights. Each generation carries the register that recognizes retried batches (`replay.gNNNN`). It gains one row per agent per night until its cap of 256 rows, which this fixture reaches at night 52. From then on each night adds a constant amount to hash.
- **A checkpoint does not shorten replay.** At depth 90 with a checkpoint held at night 30, replay took 3,683 ms (2,789 to 5,143) with it and 4,660 ms (3,072 to 4,848) without. Both replayed all 91 generations and agreed; the difference is within the spread. What the checkpoint adds is detection: a complete substitute history passed plain replay and was refused with the checkpoint. One damaged byte in night 1 was refused in both modes.
- **An incremental verdict (`--verdict <file>`) keeps one-night replay flat with age.** Measured via `BENCH_DEPTHS="1 30 90 365" BENCH_REPS=3 bash tools/bench.sh growth` on GnuCOBOL 3.2.0 (`ledgerbol-ci:local`, AMD Ryzen 9 5950X WSL2, 3 repetitions, 12% background host load; separate host from the v5.0.0 table above):

  | Nights | Full replay, ms | Verdict replay (from night `N-1`), ms | Ratio |
  |---:|---:|---:|---:|
  | 1 | 51 (51 to 53) | 49 (49 to 52) | 1.0x (cold) |
  | 30 | 578 (574 to 579) | 61 (59 to 62) | 9.5x |
  | 90 | 1,976 (1,973 to 2,144) | 69 (67 to 69) | 28.6x |
  | 365 | 9,169 (8,561 to 9,262) | 71 (68 to 75) | 129.1x |

  Verdict replay stays flat once `replay.gNNNN` reaches its 256-row cap at night 52. It catches rollbacks and resealed rewrites of earlier nights, and states in its output that unresealed older artifacts were not re-hashed (run without `--verdict` for a full replay).

## 7. Cryptographic test programs

These time test programs, not closes. Medians: `test-pq` 1,098 ms (934 to 1,309), `test-sha256` 23 ms, `test-sha512` 18 ms, `test-sha3-512` 33 ms.

## 8. Historical numbers

Recorded for v4.0.0 on another setup (WSL2 ext4, not this container). They are not a new run and cannot be compared with the tables above. The often quoted **95x is the nine-case `test-pq` program only**, never a close.

| Optimization Round | Technique (100% Pure ISO COBOL) | `test-pq` (`L-LMS-SHA256`, `h=2`, 9 tests) | Cumulative Speedup | Equivalence |
|---|---|---:|---:|---|
| **Baseline (v3.0.0)** | `-O0`, linear `FIND-ACCOUNT`, 4-bit nibble loop `SHA-256`, `FUNCTION MOD`, `DIVIDE` in `ROTR-32` | `61.650 s` | 1.0x | Root `c1596d7e2e0f5a14...` |
| **Round 1 (Wave 16)** | `-O2` on `src/lib/*.cob`, `O(log N)` binary search `FIND-ACCOUNT`, 256x256 byte XOR/AND tables | `14.220 s` | **4.34x** | Bit-identical |
| **Round 2 (GF(2) tables)** | GF(2)-linear 4x256 precomputed byte-slice tables for `Sigma0`, `Sigma1`, `sigma0`, `sigma1`; inline `CH`/`MAJ`; zero `DIVIDE` and zero `FUNCTION MOD` in 64-round loop; `HEX256` output | `3.364 s` | **18.3x** | Bit-identical |
| **Round 3 (Zero-`cob_move` + `PQ-LMS` structs)** | Native `USAGE BINARY-LONG UNSIGNED` registers + `USAGE BINARY-CHAR UNSIGNED` direct byte `REDEFINES` (eliminating `cob_move` in `COMPRESS-BLOCK`), `WS-CH-IN` byte feed, fixed-layout `REDEFINES` buffers in `pq-lms.cob` | **`0.649 s`** (median of 3: `0.649s / 0.649s / 0.650s`) | **95.0x** | Bit-identical |

Exact verified Wave 16 deterministic batch digests (zero cent / zero byte divergence across all rounds):
- `master/master.g0001`: `bef098f2a1735549d4520ce367927a00772f1c53b1af35cc341b1450ffaca695`
- `master/journal.g0001`: `5f4a97343368e8dcea0c3c5281f502b27cdab407aedd6f3fc12536ca2bde4981`

An earlier version of this page reported 17,695 transactions per second for eight parallel closes, from a fixture and timer written in Python. That harness is gone; section 3 replaces it.
