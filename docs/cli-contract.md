# Command-Line UX Contract & Exit Codes (Issue #8)

All ledgerbol CLI programs are 100% pure ISO COBOL, parse arguments via `ARGUMENT-NUMBER` / `ARGUMENT-VALUE` (supporting directory paths with spaces), fail closed on malformed or misspelled options before mutating state, and write diagnostics to `stderr` (`SYSERR`).

## Exit Code Convention

| Code | Meaning |
|---:|---|
| `0` | Success (or clean `FINAL` / `REFUNDED` reconciliation) |
| `1` | Verification failure, invariant failure, or test assertion failure |
| `2` | Usage error (unknown command/flag, misspelled `DRY-RUN`, invalid calendar date, duplicate flag) |
| `3` | Policy refusal, active writer lock, exhausted durable leaf budget, or `UNRESOLVED` dual-ledger state |
| `4` | Execution or I/O failure (missing snapshot, unreadable control file, a file that could not be written completely) |

Where a tool needs more than the table says:

| Tool | Exit codes |
|---|---|
| `ledgerbol-init` | `3` when the directory already holds a ledger, which stays as it is. `2` for an invalid date or an extra argument |
| `ledgerbol-inbox` | `1` when the content is refused, by `BUILD` or `CHECK`. `4` when a file cannot be read or written, or when the output is an existing file that is not an inbox file |
| `ledgerbol status`, `ledgerbol receipt` | Exit `0` whatever the evidence state is. They answer the question what state the ledger is in, and `INVALID` is an answer. A script must read `evidenceState`. For an exit code, use `ledgerbol-verify` |
| `ledgerbol-report`, `ledgerbol-export` | `1` when the files were written, but the newest generation is `INVALID` or `INCOMPLETE`. The reason is on `stderr` |
| `ledgerbol-inquiry` | `4` when there is no ledger, or no terminal to read from |

## Safe Front-Door (`bin/ledgerbol`)
- `bin/ledgerbol` (no args) or `bin/ledgerbol help`: prints safe help with zero workspace side effects.
- `bin/ledgerbol status [--workspace <dir>] [--json]`: read-only close cockpit summary (`evidenceState`, `trialBalance`, counts, `chainSeal`, `merkleSumRoot`, `manifestSeal`).
- `bin/ledgerbol receipt [--workspace <dir>] [--out <file>] [--json]`: writes a reproducible shift handoff receipt (exact decimal strings, schema `ledgerbol.receipt.v1`).
- `bin/ledgerbol explain <code>`: plain-English explanation and next operator action for every reason code the close can write (`E001`-`E047`, `H001`).
- `bin/ledgerbol pending [--workspace <dir>]`: every item awaiting approval with all its fields, the payer's balance now and after, the digest, and a line for `ledgerbol-inbox BUILD` that approves exactly that item.
- `bin/ledgerbol lookup --agent <id> --seq <file-number> --ref <ref> [--workspace <dir>] [--json]`: what became of one payment. See below.
- `--out` replaces an earlier receipt or an empty file, nothing else, and never an empty file with the name of a ledger file (`holds.g0001`). The file is read back, so a full disk gives exit `4`. A device such as `/dev/stdout` cannot be read back.
- A workspace path has at most 192 characters and an output path 256. A longer one is refused.
- `--json` mode emits exactly one valid JSON value on `stdout` with zero banners or color escape codes.

## What became of a payment (`ledgerbol lookup`)

The first line is the answer, the generation it is based on, and the reason code if there is one:

| Answer | Meaning |
|---|---|
| `POSTED` | In the journal of that generation |
| `HELD` | Waiting for a person |
| `REFUSED` | Not posted: the item or its whole file was refused, or a held item was denied or expired. The note says which |
| `SKIPPED` | The file number was not above the last processed one, and this file was never processed |
| `NOT-SEEN` | No trace of it in any generation up to the current one. A file still in the inbox is not seen yet |
| `UNKNOWN` | The evidence does not allow an answer. Exit `1` |
| `WITHHELD` | The current generation is not `VERIFIED-MANIFEST`. Exit `1` |

- The file number is part of the question, because the same reference can be used in two files.
- The agent and the reference must be spelled exactly as in the ledger. An agent without an account gives `UNKNOWN`, so a typing error is not taken for a missing payment.
- It reads every generation from the newest back until it finds the payment. Going back 200 generations took about 4.5 seconds on the development machine. Each file it uses must match the manifest of its generation, or the answer is `UNKNOWN`. If somebody replaced the manifest too, no check inside the ledger can tell. Only a checkpoint or a [witness](witness.md) held outside can.
- Generations from before v5.2.0 do not say which file an item came from. If the agent used the reference there, the answer is `UNKNOWN`.
- An operator action without a journal or reject row, such as `FRZ` or `REJ`, is `UNKNOWN` too.
- The question is about payments. An agent's own key rotation (`ROT`) is not one and leaves no row, so `NOT-SEEN` or `REFUSED` does not say whether it took effect. Its root is in `schedules/pq-keys.dat` when it did.
- A file refused because of its header (`E001`, `E002`) leaves no usable number. It is `NOT-SEEN`, and nothing in it posted.
- A reference or a file number can occur more than once, for example after a key rotation, which starts again at 1. The newest `POSTED` or `HELD` then wins, `POSTED` first within one file, and both win over `REFUSED`. The note says when a newer file with this number was refused or its payment did not post, so read it before you rely on the answer.
- An agent that sends a payment again without asking gets `E035` for the next 30 generations ([architecture.md](architecture.md), section 4.4). That protects against paying twice. It does not replace the question: only the lookup tells whether the first payment posted.
- `ledgerbol.lookup.v1` has the fields `answer`, `generation`, `checkedUpTo`, `reasonCode` and `note`.

## Inbox files (`bin/ledgerbol-inbox`)

`BUILD` reads a text file with one header line and at most 256 detail lines. Lines that are empty or start with `#` are left out:

```text
H|<agent>|<file number>|<date>|<primary account>
D|<reference>|<code>|<debit account>|<credit account>|<D, C or empty>|<amount>|<expiry date or 0>|<fee code>|<memo>
```

- An amount is digits with at most two decimals after a point: `1250`, `1250.5` or `1250.00`. `1,250.00` and `12.345` are refused.
- No value is cut or guessed. The longest are: agent 12, reference 12, file number 6, code 3, account 8, fee code 4 and memo 68 characters. A memo cannot contain a `|`. An empty number is 0, and an account number can be written without its leading zeros.
- Nothing is written unless every line is right. The output replaces an earlier inbox file or an empty `.txn` file, and no other file.
- `CHECK` applies the rules the close has for a whole file: control totals, at most 256 details, nothing after the trailer, and lines of 128 characters. In a directory `inbox/` it also compares the agent with the file name. Rules that need the ledger, such as limits and balances, are left to the close.

## Report and CSV files

- `ledgerbol-report` writes the newest generation, `ledgerbol-report 0001` an older one. Only the newest one is checked against its manifest. For older ones, run `ledgerbol-verify`.
- A generation without a readable summary shows `UNKNOWN` for its checks and counts, never `PASS` or zero.
- `ledgerbol-export` stops with exit `4` when a journal is missing.
- In the report and the CSV files, each byte that is not printable ASCII is shown as `?`, because it could control the reader's terminal. An accented letter becomes two. The journal keeps the original text.

## Recovery (`bin/ledgerbol-recover`)
- `bin/ledgerbol-recover`: reports what an interrupted close left behind and changes nothing. Exit `0` when there is nothing to do, `3` when recovery is needed.
- `bin/ledgerbol-recover --writer-stopped`: recovers and releases the lock. Exit `1` when the evidence does not allow it, `4` on an I/O failure.
- A close refuses to start (exit `3`) while the lock is held or `master/control.next` exists. See [recovery.md](recovery.md).
- A close for a business date before the committed one exits `2` and changes nothing. The same date can be closed again.

## Evidence states

`ledgerbol status`, `ledgerbol-mcp` and the cockpit share one checker (`src/lib/snap-check.cob`), which recomputes everything on each load:

| State | Meaning |
|---|---|
| `VERIFIED-MANIFEST` | All 10 artifacts re-hash to the manifest, both seals recompute, the summary reports all invariants, the master balances to `0.00`, and the Merkle root and open item counts match |
| `UNVERIFIED-NO-MANIFEST` | The generation has no manifest |
| `INCOMPLETE` | A bound artifact is missing, or the master holds more than 256 accounts |
| `INVALID` | Anything malformed or inconsistent; `evidenceReason` names the check, for example `DIGEST_MISMATCH_SUMMARY` |

These states cover one generation. History, including a fall back to an older Merkle format, is checked only by `ledgerbol-verify`.

A genuine zero is shown as `0`. A value that could not be read is `null` in JSON, `?` or `UNKNOWN` on the cockpit, and is never shown as zero. Lists cut at 128 rejects are labeled `PARTIAL`. An amount too wide for its column on the cockpit is `*TOO LARGE*`, never cut.

## Local MCP server (`bin/ledgerbol-mcp`)

- Speaks MCP `2026-07-28` over stdio: stateless, no handshake, every request carries `_meta` with `io.modelcontextprotocol/protocolVersion` and `io.modelcontextprotocol/clientCapabilities`. Clients of the `2025-11-25` revision may still open with `initialize`.
- Two read-only tools: `get_close_summary` and `get_reconciliation_receipt`. Unless the snapshot is `VERIFIED-MANIFEST`, both return `isError: true` with the state and reason and no ledger value.
- One JSON object per line, at most 1,800 bytes. A longer line gets one error. Principals are at most 12 characters, and the snapshot path at most 192: a longer argument is a usage error (exit 2).

## Swap receipts (`bin/ledgerbol-reconcile`)

`ledgerbol-reconcile <node-a> <unit-a> <node-b> <unit-b> <swap-id> [--json]` judges one swap from two ledgers. It only reads.

| Exit | Verdict | Meaning |
|---|---|---|
| `0` | `FINAL` | Both holds are captured, under the same hashlock |
| `0` | `REFUNDED` | Both holds are expired or released, under the same hashlock |
| `3` | `UNRESOLVED` | Everything else, with the reason. The figures of a node that is not verified are not evidence |
| `2` | none | Wrong usage |

`FINAL` and `REFUNDED` also need all of this:

- The newest generation of each node is `VERIFIED-MANIFEST`.
- The nodes are two ledgers. A ledger and its copy, also an older copy, have the same chain seal at the newest generation that both have.
- Each node has exactly one hold and one hashlock of 64 lowercase hex digits with this swap ID.
- Paths have 1 to 192 characters, units 1 to 16 and the swap ID 1 to 12. Units and swap IDs are plain ASCII without quotes and backslashes. Nothing is cut.

Only the newest generation is checked. Run `ledgerbol-verify` on both nodes before you rely on a receipt. Digests have no key, so somebody who can write all files of a ledger can make evidence that fits.

## Close-and-Reconcile 3270 Workbench (`bin/ledgerbol-inquiry`)
- **Close Cockpit (`M`) & Exception Cockpit (`X`):** displays generation, business date, evidence state, explicit `SYNTHETIC-ONLY READ-ONLY SNAPSHOT` indicator, and plain-English explanations before raw reject codes.
- **Review for approval (`V`):** one held item per page with every field its digest covers, the payer's balance now and after, and the digest. Nothing is shown unless the snapshot is `VERIFIED-MANIFEST`. The cockpit only reads: approving is done with a line in the operator file.
- **Pages (`N` and `P`):** accounts (`A`), journal (`J`), holds and pending items (`E`), rejects (`R`), exceptions (`X`) and guardrails (`G`) show `PAGE n OF m`. The journal holds the newest 1,024 rows of the ledger, and says so when there are more.
- **Plain Shift Receipt (`Y`):** exports zero-ANSI plain text to `reports/shift-receipt.gNNNN.txt`.
- **Three Palettes (`C` / `F2`):** cycles Phosphor Green (`G`), Amber (`A`), and Monochrome High-Contrast (`B`) with zero color-only meaning.

## Full Core Binary Reference

`./bank` in these examples is a directory that holds a ledger, that is `master/`, `schedules/` and the rest. `a.pipe` is a text file in the format above. `ledgerbol-lab` takes `LOAN-CREATION` with `BASE`, `STRESS`, `BAD-POST`, `MERCHANT-SHORT` or `RESERVE-SHORT`, `ILLIQUIDITY` with `BASE` or `STRESS`, and `AUDIT-SCOPE` with `BASE`.

```sh
mkdir -p inbox master schedules reports/advice                      # the directories of a new ledger
./build.sh                                                          # audit 7 COBOL rules, build all binaries
./build.sh test                                                     # run full unit, PQ, SHA-512, MCP, lab, UX, 7d & 30d suite
./bin/ledgerbol                                                     # safe front-door help (no side effects)
./bin/ledgerbol status --workspace ./bank --json                    # read-only close cockpit summary in strict JSON
./bin/ledgerbol receipt --workspace ./bank --out receipt.json --json
./bin/ledgerbol explain E044                                        # plain-English reason code lookup
./bin/ledgerbol pending --workspace ./bank                          # items awaiting approval, with digests
./bin/ledgerbol lookup --agent CODER --seq 4 --ref PAY-17           # what became of one payment
./bin/ledgerbol-init 20261201                                       # new ledger with this opening date; exit 3 if one is there
./bin/ledgerbol-pq KEYGEN-SAFE seed.txt key.state 05 agent.pub      # standard LMS key for 32 files; 10 = 1,024 files, takes over a minute
./bin/ledgerbol-inbox BUILD a.pipe inbox/RESEARCHER.txn             # package 128-byte inbox with control totals
./bin/ledgerbol-inbox CHECK inbox/RESEARCHER.txn                    # pre-flight check trailer totals
mkdir -p preview                                                    # a dry run does not make its directory
./bin/ledgerbol-batch 20261202 DRY-RUN --out-dir ./preview          # isolated read-only preview (master/ untouched)
./bin/ledgerbol-batch 20261202                                      # commit next generation (single-writer locked)
./bin/ledgerbol-prove PROVE 20000001 proof.txt                      # new file only: emit O(log N) Merkle Sum inclusion proof
./bin/ledgerbol-prove VERIFY <mst-root> proof.txt                   # verify inclusion in a 0.00-sum root
./bin/ledgerbol-close 20261230                                      # period-end P&L close + 132-col income statement
./bin/ledgerbol-report                                              # generate 132-column greenbar audit report
./bin/ledgerbol-report 0001                                         # the same for an older generation
./bin/ledgerbol-export                                              # export RFC-4180 accounts.csv and journal.csv
./bin/ledgerbol-verify --checkpoint ext.chk                         # genesis-to-tip replay + manifest + checkpoint check
./bin/ledgerbol-verify --write-checkpoint t.chk --write-history t.hist  # what a witness needs (docs/witness.md)
./bin/ledgerbol-verify --witness-policy w.dat --witness-dir answers # k of n witnesses must stand behind this history
./bin/ledgerbol-witness COSIGN w1.state t.hist t.chk t.sig w1.seed w1.key 05 W1 20261231 answers
./bin/ledgerbol-reconcile node-a SYN-USD node-b SYN-JOULE SWAP1 --json
./bin/ledgerbol-mcp --snapshot ./bank --principal RESEARCHER        # local read-only MCP 2026-07-28 stdio server
./bin/ledgerbol-lab LOAN-CREATION BASE                              # auditable money-mechanics lab
./bin/ledgerbol-inquiry                                             # 80x24 3270-style green/amber/mono workbench
```
