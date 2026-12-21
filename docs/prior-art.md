# Prior art

Checked Dec 7, 2026 (PT) through the GitHub API and READMEs. Stars and dates are context only.

| project | what it is | how ledgerbol differs |
|---|---|---|
| [albertdobmeyer/cobol-legacy-ledger](https://github.com/albertdobmeyer/cobol-legacy-ledger) (MIT, 3 stars) | A COBOL teaching bank with a 6-node settlement network, a Python bridge, SHA-256 tamper detection and an LLM tutor | Python and web layers around the COBOL; ledgerbol is COBOL only, with agents as customers |
| [LoicRU/cobol-bank](https://github.com/LoicRU/cobol-bank) (MIT, 0 stars) | GnuCOBOL core banking with a monthly interest and fee batch and a thin Python web UI | Human customers and a web UI; ledgerbol has no web layer and settles only in a nightly batch |
| [roberjo/mainframe-frontier](https://github.com/roberjo/mainframe-frontier) (Apache-2.0, 1 star) | "A realistic COBOL batch shop that runs without a mainframe, plus tooling" | A modern-tooling showcase; ledgerbol is a small, self-contained game about trusting agents |
| [revengerrr/LedgerCOBOL](https://github.com/revengerrr/LedgerCOBOL) (MIT, 0 stars) | "A COBOL banking system with AI integration" | AI integration layer; ledgerbol's agents never call into the bank, they only drop files |
| [axisvela/praxo-core-cobol](https://github.com/axisvela/praxo-core-cobol) (MIT, 3 stars) | An AI agent framework written in COBOL | Agents built in COBOL; ledgerbol is a bank that agents written in anything can use |
| [moshix/BRICKS_TS](https://github.com/moshix/BRICKS_TS) (41 stars) | "A CICS compatible transaction server", written in Go, with a real TN3270 listener | Shows real 3270 needs a non-COBOL host; ledgerbol promises only a 3270-style curses screen |

## What is new here

1. **Agents as the bank's customers, files as the only interface.** No posting API and no chat layer; the MCP server only reads. Agents submit batches like a branch office in 1979.
2. **The nightly batch as the trust boundary.** Balances move only after every invariant is proven, and a failed proof writes nothing.
3. **Correct rounding, documented and tested.** Integer quotient-and-remainder interest with no double rounding, largest-remainder splits, explicit rounding modes everywhere.
4. **COBOL all the way down.** Product, auditor and tests in COBOL; no indexed-file library, no Python wrapper.
