# Command-Line UX Contract & Exit Codes (Issue #8)

All ledgerbol CLI programs are 100% pure ISO COBOL, parse arguments via `ARGUMENT-NUMBER` / `ARGUMENT-VALUE` (supporting directory paths with spaces), fail closed on malformed or misspelled options before mutating state, and write diagnostics to `stderr` (`SYSERR`).

## Exit Code Convention

| Code | Meaning |
|---:|---|
| `0` | Success (or clean `FINAL` / `REFUNDED` reconciliation) |
| `1` | Verification failure, invariant failure, or test assertion failure |
| `2` | Usage error (unknown command/flag, misspelled `DRY-RUN`, invalid calendar date, duplicate flag) |
| `3` | Policy refusal, active writer lock, exhausted durable leaf budget, or `UNRESOLVED` dual-ledger state |
| `4` | Execution or I/O failure (missing snapshot, unreadable control file, commit I/O error) |

## Safe Front-Door (`bin/ledgerbol`)
- `bin/ledgerbol` (no args) or `bin/ledgerbol help`: prints safe help with zero workspace side effects.
- `bin/ledgerbol status [--workspace <dir>] [--json]`: read-only close cockpit summary (`evidenceState`, `trialBalance`, counts, `chainSeal`, `merkleSumRoot`, `manifestSeal`).
- `bin/ledgerbol receipt [--workspace <dir>] [--out <file>] [--json]`: writes a reproducible shift handoff receipt (exact decimal strings, schema `ledgerbol.receipt.v1`).
- `bin/ledgerbol explain <code>`: plain-English explanation and next operator action for every reason code the close can write (`E001`-`E047`, `H001`).
- `--json` mode emits exactly one valid JSON value on `stdout` with zero banners or color escape codes.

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

A genuine zero is shown as `0`. A value that could not be read is `null` in JSON, `?` or `UNKNOWN` on the cockpit, and is never shown as zero. Lists cut at 128 rejects are labeled `PARTIAL`.

## Local MCP server (`bin/ledgerbol-mcp`)

- Speaks MCP `2026-07-28` over stdio: stateless, no handshake, every request carries `_meta` with `io.modelcontextprotocol/protocolVersion` and `io.modelcontextprotocol/clientCapabilities`. Clients of the `2025-11-25` revision may still open with `initialize`.
- Two read-only tools: `get_close_summary` and `get_reconciliation_receipt`. Unless the snapshot is `VERIFIED-MANIFEST`, both return `isError: true` with the state and reason and no ledger value.
- One JSON object per line, at most 1,800 bytes. A longer line gets one error. Principals are at most 12 characters.

## Close-and-Reconcile 3270 Workbench (`bin/ledgerbol-inquiry`)
- **Close Cockpit (`M`) & Exception Cockpit (`X`):** displays generation, business date, evidence state, explicit `SYNTHETIC-ONLY READ-ONLY SNAPSHOT` indicator, and plain-English explanations before raw reject codes.
- **Plain Shift Receipt (`Y`):** exports zero-ANSI plain text to `reports/shift-receipt.gNNNN.txt`.
- **Three Palettes (`C` / `F2`):** cycles Phosphor Green (`G`), Amber (`A`), and Monochrome High-Contrast (`B`) with zero color-only meaning.

## Full Core Binary Reference

```sh
./build.sh                                                          # audit 7 COBOL rules, build all binaries
./build.sh test                                                     # run full unit, PQ, SHA-512, MCP, lab, UX, 7d & 30d suite
./bin/ledgerbol                                                     # safe front-door help (no side effects)
./bin/ledgerbol status --workspace ./bank --json                    # read-only close cockpit summary in strict JSON
./bin/ledgerbol receipt --workspace ./bank --out receipt.json --json
./bin/ledgerbol explain E044                                        # plain-English reason code lookup
./bin/ledgerbol-init 20261201                                       # initialize genesis master.g0000 and schedules
./bin/ledgerbol-pq KEYGEN-SAFE seed.txt key.state 02 agent.pub      # durable file-backed PQ keygen (no argv secrets)
./bin/ledgerbol-inbox BUILD a.pipe inbox/RESEARCHER.txn             # package 128-byte inbox with control totals
./bin/ledgerbol-inbox CHECK inbox/RESEARCHER.txn                    # pre-flight check trailer totals
./bin/ledgerbol-batch 20261202 DRY-RUN --out-dir ./preview          # isolated read-only preview (master/ untouched)
./bin/ledgerbol-batch 20261202                                      # commit next generation (single-writer locked)
./bin/ledgerbol-prove PROVE 20000001 proof.txt                      # new file only: emit O(log N) Merkle Sum inclusion proof
./bin/ledgerbol-prove VERIFY <mst-root> proof.txt                   # verify inclusion in a 0.00-sum root
./bin/ledgerbol-close 20261230                                      # period-end P&L close + 132-col income statement
./bin/ledgerbol-report                                              # generate 132-column greenbar audit report
./bin/ledgerbol-export                                              # export RFC-4180 accounts.csv and journal.csv
./bin/ledgerbol-verify --checkpoint ext.chk                         # genesis-to-tip replay + manifest + checkpoint check
./bin/ledgerbol-reconcile node-a SYN-USD node-b SYN-JOULE SWAP1 --json
./bin/ledgerbol-mcp --snapshot ./bank --principal RESEARCHER        # local read-only MCP 2026-07-28 stdio server
./bin/ledgerbol-lab LOAN-CREATION BASE                              # auditable money-mechanics lab
./bin/ledgerbol-inquiry                                             # 80x24 3270-style green/amber/mono workbench
```
