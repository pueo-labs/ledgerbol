# Interrupted closes

A close can stop at any moment: the process is killed, the machine loses power, the disk fills up. This page says what the ledger looks like afterwards, how to recover it, and what has been tested.

## Recovering

A close that stops leaves `master/batch.lock` held, and every later close refuses to run (exit code `3`).

```bash
./bin/ledgerbol-recover                    # report only, changes nothing
./bin/ledgerbol-recover --writer-stopped   # recover and release the lock
```

`--writer-stopped` is your statement that no close is running. From v5.5.0 the program checks it: every writer holds a lock on `master/writer.lock` until it ends, and recovery is refused (exit `3`) while another program has it. The system drops that lock when a process is killed, so the file itself can stay. It cannot see a close of an older version. Do not delete `master/batch.lock`, `master/writer.lock` or `master/control.next` by hand, and do not edit `schedules/pq-keys.dat` before you have recovered.

| Finding | What it means | What recovery does |
|---|---|---|
| `OLD-STANDS` | The close stopped before its commit | Releases the lock. Run the close again |
| `NEW-STANDS` | The close stopped after its commit | Restores `schedules/pq-keys.dat` if a key rotation had not reached it, then releases the lock. Do not run the close again |
| `NOT-KNOWN` | The lock was written by v5.0.0 or older, which did not record where the close started, and nothing else shows whether it committed | Names the committed business date, which must not be run again. Restores the key registry only when it is empty or unchanged since the previous generation, and otherwise warns. Then releases the lock |
| `ROLL-FORWARD` | The close stopped inside its commit | Completes `control.dat` from `control.next`, then does the same |
| Refused, exit `1` | The files are damaged in a way no interrupted close can cause, or the generation fails its evidence check | Keeps the lock. Restore the ledger from a copy |

The lock names the generation the close started from (`OPEN=NNNN`). Recovery compares it with `control.dat`, so it can tell for certain whether the interrupted close committed.

Before the lock is released, the generation that stands must pass the full evidence check (`src/lib/snap-check.cob`). The opening generation `g0000` has no manifest, and neither has a ledger from before manifests. There the master file must match its digest in `control.dat`, and no generation may have a manifest.

After a stop that came later than the commit, advice files, statements or metrics of that night can be missing. They are not ledger evidence and are not rebuilt.

## How a close commits

1. Every artifact of the new generation is written under its own new name. Nothing committed is touched.
2. Each artifact is synced to disk, read back, and compared with the number of records and bytes the close wrote (`src/lib/file-proof.cob`).
3. The new control record is written to `master/control.next`, synced and read back.
4. The same record is written to `master/control.dat`, synced and read back. This is the commit (`src/lib/commit-control.cob`).
5. A rotated signing key is copied to `schedules/pq-keys.dat` and proved the same way.
6. `control.next` is removed. Then advice and metrics are written and the lock is released.

Every sync happens after the file is closed. `COMMIT` in GnuCOBOL 3.2 syncs an open file, but does not first write out a record that is still in the line sequential buffer. Each file is therefore closed, opened again with `EXTEND`, and synced then.

Step 2 exists because GnuCOBOL 3.2 does not report every failed write. Line sequential output is buffered, and when the last buffer does not fit on the disk, `CLOSE` still returns status `00`. Step 3 exists because COBOL has no atomic file replace: `OPEN OUTPUT` empties `control.dat` before the new record is there.

Through v5.0.0 neither step existed. A close killed inside the commit left an empty `control.dat` that nothing could repair, and a disk that filled up for a moment could leave a cut-off journal sealed as valid, or an empty key registry, while the close reported success.

## What is tested

`tools/faults.sh` runs a night of transfers with a key rotation, then a period close, and repeats each one with a fault at every call that creates, fills or removes a file. The faults are a kill, a disk that is full for one write, and a disk that is full from then on. Recovery itself is interrupted the same way. After each fault the ledger must be byte for byte the old generation or the complete new one, a rerun must give the uninterrupted result, `ledgerbol-verify` must pass, and what recovery told the operator to do must be right.

The system call trace of each uninterrupted run is checked too: every file a commit step relies on must be synced before that step begins.

It then flips bits in the committed files, including every byte of `control.dat`, and `ledgerbol-verify` must report each one.

```bash
bash tools/faults.sh          # seed 42, the run in CI
bash tools/faults.sh 7 8 9    # other seeds; a failure names its seed and call
```

It needs `strace`.

### The posting rules, checked by an independent model

`test/sim-gen.cob` writes seeded nights of valid, wrong and hostile inbox files. `test/sim-model.cob` works out from the same files what the close must do, and compares every balance, hold, approval, reject and journal leg. It was written from the documents and shares only the record copybooks with the close. It keeps its own state from night to night, so it never learns from the close.

```bash
./build.sh model              # 25 seeds, 184 nights, part of ./build.sh test
./build.sh model 37:40 99:10  # seed:nights
```

Each argument is a decimal seed (0 through 999999999) and a night count
(1 through 90), without leading zeros. Each gets a fresh temporary bank,
even when you repeat a case. To check reproducibility, run the same prefix
twice, for example `./build.sh model 37:6 37:6`.

On a failing step the runner prints the command to rebuild the history
from night 1 through that night and the first 20 lines of the step log.
When the only two arguments are identical, the runner compares the first
`DIFF` line byte for byte. `MATCH` requires the expected seed and night,
the field description, expected and actual text, and a completed model
comparison on both runs. A timeout, missing result or different first
difference gives `UNCONFIRMED`. Both outcomes still fail the command.
Two clean replays pass as before.

The standard runner always replays the entire prefix. Matching one
diagnostic cannot establish that every earlier choice had the same outcome.
The model does not cover signatures, quorums, valid key rotations, hashes
or period closes.

### Reducing a synthetic history

After `./build.sh`, try the same six-night experiment three ways.

```sh
python3 tools/reduce.py linked 37 6 TRACE
python3 tools/reduce.py whole 37 6 BOTH
python3 tools/reduce.py linked 37 6 BOTH
```

`TRACE` requires a clean history. The other probes deliberately introduce
a one-cent difference in the model's expected balance of account 20000001
on the last night. `CAP` requires a successful capture, `DUP` an E035
duplicate refusal and `BOTH` requires both outcomes. The probe runs only
after all ordinary model comparisons pass. It repeats the master comparison
without saving the changed expectation. A genuine earlier difference stops
the trial. The batch and the standard 184-night gate are unchanged.

The COBOL generator draws once per slot even when a choice is removed.
The optional Python driver selects slots and invokes the binaries in a
new temporary bank for each replay. It takes no ledger path. Night numbers
and dates never move. The six-night linked result reads as follows.

| ID | Result | Requires |
| --- | --- | --- |
| 4.2 | Transfer STORY-P posts | |
| 5.1 | Hold STORY-H opens | |
| 6.3 | Capture STORY-H succeeds | 5.1 |
| 6.4 | Repeating STORY-P is refused with E035 | 4.2 |

The remaining ten rows include three headers and three trailers. The last
output line is a standalone `check` command. Its fixture has five hex digits
per night, most significant bit first, for at most 40 nights. It encodes
the four choice slots above and 16 independent transfers per night. The
checker rejects out-of-schedule slots and orphan captures or repeats. It
must reproduce the exact seed, night, field, account, expected and observed
values in two fresh banks, including a successful ledger verification.

Both searches count the prefix and two final reproductions against a
100-replay limit. The whole-night search drops blocks of dates without
removing individual rows. Linked search first tries removing unrelated
transfers together, then blocks and individual choices. Dropping a parent
also drops its dependent. A different balance discrepancy cannot replace
the original. A timeout, incomplete result or changed posting or refusal
outcome stops the experiment. The result need not be a global minimum.

#### Measurement

In one local GnuCOBOL 3.2 run, all 20 clean controls passed. Each
method reproduced all 20 discrepancies twice, using at most 11 replays
per case including confirmations. The median original prefix had 190
rows. The five 40-night prefixes each had 730. The linked search kept
nine rows for CAP or DUP and ten for BOTH. Whole-night search kept 64
in every case. Removing a whole day could not separate its unrelated
transfers from an essential hold or payment.

| Method | Median per-case row reduction | Median prefix time | Median search time | Median confirmation time per replay |
| --- | ---: | ---: | ---: | ---: |
| Whole nights | 2.97x | 1.97 s | 10.92 s | 2.65 s |
| Linked choices | 19.86x | 1.56 s | 10.70 s | 1.76 s |

The ratios are medians of prefix rows divided by retained rows for each
case. Search excludes the initial prefix and the two confirmations.
Confirmation time averages those two replays within each case.

The fixed trial uses seeds 1 through 20 in order. Groups of five use
6, 8, 12 and 40 nights. Cycle CAP, DUP and BOTH starting at seed 1.
For each seed run a clean control, linked search and whole-night search.
Count every generated inbox line, including headers and trailers. A case
that cannot shrink counts as 1x. Times are local observations with up to six concurrent
trials and other builds on the same machine. They do not establish a speed advantage.

This tests one discrepancy with three triggers. Its unlinked transfers are intentionally separate from the
affected account. The 10x target needs a second trial with independent
failure mechanisms before drawing conclusions about general model
failures. The restricted grammar cannot reduce arbitrary hostile files,
approvals or reversals from the normal simulation.

## Known gaps

- **Power loss is not simulated.** Files are synced in the order above, but the directory entries of new files are not, because COBOL cannot do that. Whether they survive a power cut depends on the file system.
- **Damage that is not reported:** `batch.lock`, `metrics.gNNNN` and the working files `*.tmp` and `*.wrk` carry no ledger evidence, so `ledgerbol-verify` ignores them. Reports, advice files and schedules are outside the manifest too.
- **The writer lock needs a file system with working locks.** `master/writer.lock` is locked by the running process. Two machines that write to one ledger over a network share may both get it. Versions before v5.5.0 do not know this lock, so do not mix versions.
- **Device errors during a sync are not reported.** GnuCOBOL drops the result of the sync call. The contents are read back afterwards, but from the operating system's cache.
- **Advice, statements and metrics are not proved.** A full disk at that point can cut one short while the close reports success. They are not ledger evidence.
- **`ledgerbol-verify` does not report every change** to files that no digest covers: the `holds`, `pending`, `rejects` and `journal` files of `g0000`, or text added to a sidecar of a generation whose manifest was also deleted when older generations never had one. 
- **An inbox entry that is a named pipe blocks the close.** COBOL cannot tell a pipe from a file before it opens it. Let agents drop only regular files, for example through a copy step you control.
- **`ledgerbol-init`** is not covered. If it is interrupted, start again in an empty directory. It refuses (exit `3`) to write where `control.dat`, `control.next` or `master.g0000` exists.
