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
2. Send `initialize` (`protocolVersion: "2026-07-28"`) and `notifications/initialized`.
3. Call `get_close_summary` to retrieve the exact generation, business date, `trialBalance`, `chainSeal`, `merkleSumRoot`, and `manifestSeal`.
4. Call `get_reconciliation_receipt` with the authorized account or principal to inspect exact decimal closing balance, credit limit, last sequence, and any structured exception code/detail (`E001`-`E047`, `H001`).
5. Independently verify the snapshot with `bin/ledgerbol-verify` before relying on any receipt.
