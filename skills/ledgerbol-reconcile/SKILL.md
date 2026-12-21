---
name: ledgerbol-reconcile
description: Inspect read-only synthetic close summaries and principal-scoped reconciliation receipts via the local pure-COBOL ledgerbol-mcp stdio server.
---

# ledgerbol Read-Only Reconciliation Skill

Use this skill only on **authorized synthetic ledgerbol snapshots**. Capability isolation is enforced by the COBOL binary (`bin/ledgerbol-mcp`) and OS filesystem permissions, not by prompt instructions.

## Hard Rules
- **Read-only only:** `ledgerbol-mcp` never mutates master, inbox, policy, or key files and never signs or posts transactions.
- **Synthetic units only:** Never supply real credentials, real bank files, wallets, or external network callbacks.
- **Principal scope:** Run `bin/ledgerbol-mcp --snapshot <dir> --principal <agent-id|AUDITOR>`. Non-auditor principals cannot read another agent's accounts (`-32003 SCOPE_DENIED`).

## Workflow (MCP 2026-07-28 stdio)
1. Launch `bin/ledgerbol-mcp --snapshot <snapshot-dir> --principal <principal>`.
2. Send no handshake. Put `_meta` in the `params` of every request, with `"io.modelcontextprotocol/protocolVersion": "2026-07-28"` and `"io.modelcontextprotocol/clientCapabilities": {}`. `server/discover` lists what the server supports. (Only a client limited to `2025-11-25` sends `initialize` first.)
3. Call `get_close_summary` to retrieve the exact generation, business date, `trialBalance`, `chainSeal`, `merkleSumRoot`, and `manifestSeal`.
4. Call `get_reconciliation_receipt` with the authorized account or principal to inspect exact decimal closing balance, credit limit, last sequence, and any structured exception code/detail (`E001`-`E047`, `H001`).
5. If a result has `isError: true` with an `evidenceState` other than `VERIFIED-MANIFEST`, stop. Report the state and reason, and do not infer balances, counts or zeros. `rejectRegister=PARTIAL` and `noticeCode=UNKNOWN` mean the answer is not complete.
6. Independently verify the snapshot with `bin/ledgerbol-verify` before relying on any receipt.
