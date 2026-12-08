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
- `bin/ledgerbol explain <code>`: plain-English explanation and next operator action for reason codes `E003`-`E047` and `H001`.
- `--json` mode emits exactly one valid JSON value on `stdout` with zero banners or color escape codes.

## Close-and-Reconcile 3270 Workbench (`bin/ledgerbol-inquiry`)
- **Close Cockpit (`M`) & Exception Cockpit (`X`):** displays generation, business date, honest evidence state (`VERIFIED-MANIFEST` vs `UNVERIFIED-NO-MANIFEST`), explicit `SYNTHETIC-ONLY READ-ONLY SNAPSHOT` indicator, and plain-English explanations before raw reject codes.
- **Plain Shift Receipt (`Y`):** exports zero-ANSI plain text to `reports/shift-receipt.gNNNN.txt`.
- **Three Palettes (`C` / `F2`):** cycles Phosphor Green (`G`), Amber (`A`), and Monochrome High-Contrast (`B`) with zero color-only meaning.
