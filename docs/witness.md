# Witnesses

A ledger can prove that its books agree with themselves. It cannot prove that they are the same books it had last week. Whoever can write every file can build another history that passes every check in this repository. The story version is [episode 3](night-shift/episode-3-nobody-will-ever-know.md).

A witness is somebody else who remembers. `ledgerbol-witness` runs on another machine, for another person. It is shown a signed checkpoint and the list of generations behind it. It signs only if that list contains everything it signed before. Later, `ledgerbol-verify` asks for the signatures of, for example, 2 of 3 witnesses. All exchange is by files. There is no network code.

## One round

The operator has a key for checkpoints, and each witness has its own key and state file.

```sh
# Once, on each machine: a key (docs/pq-profile.md)
ledgerbol-pq KEYGEN-SAFE op.seed op.key 05 op.pub                       # operator
ledgerbol-pq KEYGEN-SAFE w1.seed w1.key 05 w1.pub                       # witness 1
ledgerbol-witness INIT w1.state BANK-A <value in op.pub> 05             # witness 1

# After a close, the operator publishes three files
ledgerbol-verify --write-checkpoint bank.chk --write-history bank.hist
ledgerbol-pq SIGN-SAFE op.seed op.key 05 OPERATOR BANK-A CHECKPOINT 20261231 bank.chk bank.sig

# Each witness checks them and answers with <dir>/W1.chk and <dir>/W1.sig
mkdir -p answers
ledgerbol-witness COSIGN w1.state bank.hist bank.chk bank.sig w1.seed w1.key 05 W1 20261231 answers

# Anyone who has the ledger and the answers
ledgerbol-verify --witness-policy witnesses.dat --witness-dir answers
```

The value in a `.pub` file is the third field of its first line. Get it from the person, not from the ledger.

`witnesses.dat` belongs to whoever checks, not to the operator:

```
W-HDR|02|03|0001|BANK-A
W-KEY|W1          |05|<64 hex digits from w1.pub>
W-KEY|W2          |05|<64 hex digits from w2.pub>
W-KEY|W3          |05|<64 hex digits from w3.pub>
```

The first row says: 2 of 3 are needed, a checkpoint may be at most 1 generation old, and the name of the ledger. Names have up to 12 letters, digits, `-` or `_`, filled with spaces. The directory with the answers must hold plain files: a named pipe in it would make the check wait.

## What the answers mean

| Situation | Result of `ledgerbol-verify` |
|---|---|
| Enough witnesses signed this history | `PASS` |
| A signature is missing, wrong, expired or too old | It does not count. Too few of them is a `FAIL` |
| A valid signature is on another history, or on a generation this ledger does not have | `FAIL`, however many others agree |

The witness ends with exit code `0` when it signed, `1` when an input is not valid, `2` for wrong usage, `3` when it refuses, and `4` when it cannot write.

**When a witness says "fork", keep all files.** Two checkpoints with valid operator signatures and different histories prove that the operator signed both.

## State of the witness

- The new state is on disk before the signature is made. After a crash the same checkpoint can be signed again. Another history cannot.
- **Lost state:** `ledgerbol-witness INIT` with the last checkpoint this witness signed (`answers/W1.chk`) as an extra argument. Take that file from a place you trust, because the program believes it. Without it the witness trusts the first checkpoint it is shown, as at the very beginning.
- **Cut state:** the last line is not complete. A crash before signing does this, and so can later damage. The message says up to which generation the line before it goes, or that it accepted nothing. Compare that with the last checkpoint you signed. If you signed nothing newer, `ledgerbol-witness RESUME <state>` goes on. Otherwise treat the state as lost.
- **A state that lost whole lines at its end** looks like an older, complete one, and the program cannot notice it. Compare `STATUS` with your last checkpoint after a disk problem.
- **Damaged state:** it is refused. Move the file away and treat it as lost. Do not repair it by hand.
- **Never bring back an old copy of the `.state` file.** The witness would forget what it signed since, and could sign another history. The program cannot notice this. The same is true for the `.key` file, where a one-time leaf would be used twice.
- **New operator key:** `ledgerbol-witness OPERATOR-KEY <state> <value> <height>`. Be sure that the key really comes from the operator.

A key that cannot sign, a wrong date or a missing directory leaves the earlier answer as it was. If the machine stops between writing the signature and the checkpoint, the two files do not match and the answer does not count. Run `COSIGN` again.

## What this does not cover

- **All witnesses run by one person** are one witness. The program cannot see that.
- **The witness does not check the books.** It signs that a history has not changed, not that it is right. That is the job of `ledgerbol-verify`.
- **The time before the first signature.** What was changed before a witness saw it is not found.
- **The newest nights,** up to the age the policy allows. Until a witness signs, they can still be replaced.
- **Refusing to publish.** A witness cannot make an operator show anything. It can only stop being fresh, and then the check fails.
- **Files outside the manifest,** such as reports, schedules and metrics. The opening generation `g0000` has no manifest: its accounts are proved, but not text that somebody adds to its `holds`, `pending` or `rejects` file.

The formats are in [SPEC.md](../SPEC.md) section 8.
