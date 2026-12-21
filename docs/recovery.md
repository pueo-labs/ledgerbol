# Interrupted closes

A close can stop at any moment: the process is killed, the machine loses power, the disk fills up. This page says what the ledger looks like afterwards, how to recover it, and what has been tested.

## Recovering

A close that stops leaves `master/batch.lock` held, and every later close refuses to run (exit code `3`).

```bash
./bin/ledgerbol-recover                    # report only, changes nothing
./bin/ledgerbol-recover --writer-stopped   # recover and release the lock
```

COBOL cannot see whether another close is still running. `--writer-stopped` is your statement that none is. Do not delete the lock or `master/control.next` by hand.

| Finding | What it means | What recovery does |
|---|---|---|
| `OLD-STANDS` | The close stopped before its commit | Releases the lock. Run the close again |
| `NEW-STANDS` | The close stopped after its commit | Restores `schedules/pq-keys.dat` if a key rotation had not reached it, then releases the lock |
| `ROLL-FORWARD` | The close stopped inside its commit | Completes `control.dat` from `control.next`, then does the same |
| Refused, exit `1` | The files are damaged in a way no interrupted close can cause, or the generation fails its evidence check | Keeps the lock. Restore the ledger from a copy |

Before the lock is released, the generation that stands must pass the full evidence check (`src/lib/snap-check.cob`). The opening generation `g0000` has no manifest; its master digest is checked by the next close. A ledger whose newest generation is from before manifests is refused.

After a stop that came later than the commit, advice files, statements or metrics of that night can be missing. They are not ledger evidence and are not rebuilt.

## How a close commits

1. Every artifact of the new generation is written under its own new name. Nothing committed is touched.
2. Each artifact is synced to disk, read back, and compared with the number of records and bytes the close wrote (`src/lib/file-proof.cob`).
3. The new control record is written to `master/control.next`, synced and read back.
4. The same record is written to `master/control.dat`, synced and read back. This is the commit (`src/lib/commit-control.cob`).
5. A rotated signing key is copied to `schedules/pq-keys.dat` and proved the same way.
6. Advice and metrics are written, `control.next` is removed, and the lock is released.

Step 2 exists because GnuCOBOL 3.2 does not report every failed write. Line sequential output is buffered, and when the last buffer does not fit on the disk, `CLOSE` still returns status `00`. Step 3 exists because COBOL has no atomic file replace: `OPEN OUTPUT` empties `control.dat` before the new record is there.

Through v5.0.0 neither step existed. A close killed inside the commit left an empty `control.dat` that nothing could repair, and a disk that filled up for a moment could leave a cut-off journal sealed as valid, or an empty key registry, while the close reported success.

## What is tested

`tools/faults.sh` runs a night of transfers with a key rotation, then a period close, and repeats each one with a fault at every call that creates, fills or removes a file. The faults are a kill, a disk that is full for one write, and a disk that is full from then on. Recovery itself is interrupted the same way. After each fault the ledger must be byte for byte the old generation or the complete new one, a rerun must give the uninterrupted result, and `ledgerbol-verify` must pass.

It then flips bits in the committed files, including every byte of `control.dat`, and `ledgerbol-verify` must report each one.

```bash
bash tools/faults.sh          # seed 42, the run in CI
bash tools/faults.sh 7 8 9    # other seeds; a failure names its seed and call
```

It needs `strace`.

## Known gaps

- **Power loss is not simulated.** Files are synced in the order above, but the directory entries of new files are not, because COBOL cannot do that. Whether they survive a power cut depends on the file system.
- **Damage that is not reported:** `batch.lock`, `metrics.gNNNN` and the working files `*.tmp` and `*.wrk` carry no ledger evidence, so `ledgerbol-verify` ignores them. Reports, advice files and schedules are outside the manifest too.
- **Two closes started at the same instant** can both find the lock free. The lock stops a second close that starts later, not a race.
- **`ledgerbol-init`** is not covered. If it is interrupted, start again in an empty directory.
