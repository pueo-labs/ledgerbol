# Security model and threat review

ledgerbol treats every AI agent inbox file as **untrusted input**. Because there is no network interface, no database and no C interop, the attack surface is strictly the file boundary (`inbox/<agent-id>.txn`) and the on-disk ledger generations (`master/`).

## 1. Trust boundary

1. **Agents only write their own inbox file.** They never invoke bank code directly, never mutate master files and never obtain immediate finality.
2. **The nightly batch is the single settlement authority.** All guardrails, policy caps, authorization rules and double-entry invariants are enforced inside `ledgerbol-batch` before any new generation is committed.
3. **Fail-closed commit.** `master/control.dat` is updated last, only after all seven invariants pass and SHA-256 seals are computed. Any arithmetic `ON SIZE ERROR` or invariant failure aborts the run with a nonzero exit code and leaves yesterday's master current.

## 2. Hardened agent guardrails (all covered by automated tests)

| Threat | Defense in `ledgerbol-batch` | Error code |
|---|---|---|
| Truncated or corrupted inbox upload | Trailer verifies exact detail count, amount sum and `DR+CR` account hash total; mismatch rejects the entire file without advancing sequence | `E005`-`E007` |
| Replay / duplicate batch submission | `HDR-BATCH-SEQ <= MAST-LAST-SEQ` is skipped idempotently | `E003` |
| Inbox flooding / table overflow | Files exceeding 256 detail records are rejected cleanly rather than silently truncated or aborting other agents | `E008` |
| Cross-agent theft (debiting another agent's account) | `WA-AGENT-ID(DR) = WS-CUR-AGENT` enforced on `XFR`, `CMP`, `HLD` | `E013` / `E018` |
| Non-operator privilege escalation (`APR`/`REJ`/`FRZ`/`UFR`/`OPN`/`LIM`/`CLS`/`REV`) | Restricted strictly to `OPERATOR` inbox | `E031` |
| Bypassing single-txn, daily velocity, HITL or overdraft limits via `CMP` or `SPL` | `HANDLE-CMP-GROUP` and `HANDLE-SPL-GROUP` aggregate debits and enforce `MAST-TXN-LIMIT`, `MAST-DAILY-LIMIT`, `MAST-HITL-LIMIT` and `MAST-CREDIT-LIMIT` | `E018` |
| Closing an account with non-zero balance, active escrow holds, or system ownership | `HANDLE-CLS` requires zero balance, zero open holds, and non-`SYSTEM` owner | `E032` |
| Reversing period-end close entries or double-reversing in one batch | `HANDLE-REV` blocks `CLSE` reversals and tracks reversed refs per batch | `E012` / `E021` |
| Nested COBOL arithmetic inside `ON SIZE ERROR` silently hijacking `END-*` scope | Static auditor Rule 7 (`RULE-SCOPE`) fails the build on any nested verb | Build fails |
| Bypassing single-txn, daily velocity or HITL limits via `HLD` | `HANDLE-HLD` enforces all per-account caps and capacity limits before locking funds | `E014` / `E015` / `E021` |
| Escrow capture hijacking | `HANDLE-CAP` permits capture only by the hold owner or `OPERATOR` | `E022` |
| Stale HITL approval on a newly frozen account | `HANDLE-APR` re-verifies debit account status `A` and sufficient funds at approval time | `E011` / `E016` |
| Offline tampering with historical master or journal files | Opening master SHA-256 verified against `control.dat` before posting; `ledgerbol-verify` replays `g0000`..`gNNNN` and re-verifies every SHA-256 chain seal | `INV-6` abort |
| Language-rule evasion (C calls, SQL, ISAM, unguarded money math) | Pure-COBOL static auditor (`tools/audit/ledgerbol-audit.cob`) runs first in `./build.sh` and CI | Build fails |

## 3. Non-goals and scope limits

ledgerbol is a play-money bookkeeping engine for AI agents. It does not authenticate OS file permissions (the host OS or container isolates each agent to its own `inbox/<agent-id>.txn`), does not encrypt files at rest and is not intended for real money.
