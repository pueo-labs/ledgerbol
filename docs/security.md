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
| Reversing period-end close entries or double-reversing in one batch | `HANDLE-REV` blocks `CLSE` reversals and tracks reversed payments per batch | `E012` / `E021` |
| Reversal that takes in the payment of another agent with the same reference | `HANDLE-REV` reverses the entries of one agent, and asks for the name of the agent if there are several | `E033` |
| References chosen so that every lookup of a close crawls | The table of used references is keyed with the chain seal of the last close and the clock | None needed |
| Capture or approval after the last day, when nights were skipped | `HANDLE-CAP` and `HANDLE-APR` compare the dates themselves | `E020` / `E030` |
| Emptied or shortened journal that would make its references free again | Every close compares the last 30 journals with the row count in their summary | Exit `2` |
| Nested COBOL arithmetic inside `ON SIZE ERROR` silently hijacking `END-*` scope | Static auditor Rule 7 (`RULE-SCOPE`) fails the build on any nested verb | Build fails |
| Bypassing single-txn, daily velocity or HITL limits via `HLD` | `HANDLE-HLD` enforces all per-account caps and capacity limits before locking funds | `E014` / `E015` / `E021` |
| Escrow capture hijacking | `HANDLE-CAP` permits capture only by the hold owner or `OPERATOR` | `E022` |
| Stale HITL approval on a newly frozen account | `HANDLE-APR` re-verifies debit account status `A` and sufficient funds at approval time | `E011` / `E016` |
| Approval given for other details than the held item, or reused for a later item with the same reference | `HANDLE-APR` requires the SHA-256 of the exact held row, dates included | `E034` |
| Restarted agent that sends its payments again under a new file number | `CHECK-REFERENCE` refuses a reference the agent used in the last 30 generations, or that waits for approval. An item that waited since before v5.5.0 is covered from its approval on. The search for `E035` ends after 30 generations. An agent that makes up a new reference each time is not covered, only its limits stop it | `E035` |
| One agent filling the register of holds or approvals for everyone | 64 open items per agent, of 256 | `E021` |
| Holds, approvals or file numbers changed between two closes | The opening generation must match its manifest | Exit `2` |
| Two programs writing at the same time | One lock, held by the process until it ends | Exit `3` |
| Missing, forged, truncated, or leaf-replayed PQ signature, or one of another algorithm | `VERIFY-AGENT-PQ-SIG` enforces a known algorithm name, exact length, monotonic leaf binding (`leaf = seq - 1`), and a match with the registered value against `schedules/pq-keys.dat` | `E040` |
| Single compromised operator key or duplicate-signer replay | `VERIFY-OPERATOR-QUORUM` requires `M` distinct valid operator signatures matching `schedules/quorum.dat`, where no operator and no key may be listed twice | `E041` |
| Spelling mistake or unreadable file switching off a quorum, policy, key or revocation | Every row must be valid, and only a file that does not exist may be left out | Exit `2` |
| One-time leaf used twice after a crash, by two signers, or by a second key generation | `ledgerbol-pq` writes, syncs and reads back the leaf state before it releases a signature, and gives up if another signer took the same leaf; tested at every call that changes a file. A sync error that the runtime does not report is not covered ([SPEC.md](../SPEC.md) 3.4) | Signer exit `3` |
| HTLC preimage forgery or malformed hashlock | `HANDLE-HLD` validates 64 lowercase hex chars; `HANDLE-CAP` verifies `SHA256(preimage) == HOLD-HASHLOCK` | `E042` |
| Payer unilaterally cancelling an active HTLC hold mid-swap | `HANDLE-REL` blocks payer early release on HTLC holds until `HOLD-EXPIRY-DATE` (only payee or `OPERATOR` may release early) | `E022` |
| Invalid PQ key rotation height or non-hex root | `HANDLE-ROT` validates height `1..10`, 64 lowercase hex chars, and non-`SYSTEM` ownership before resetting agent seq to `0` | `E043` / `E013` |
| 1-cent balance lie or unbalanced Merkle Sum Root | `MERKLE-SUM` hashes both child sums at every internal node; `ledgerbol-prove VERIFY` and `ledgerbol-verify` require the root hash AND `root_sum == 0.00` | Verify fails |
| One root telling two depositors different stories | Node format 2 binds each child's own sum. Through v4.0.0 only the total was bound and this forgery verified; `test/test-merkle.cob` now builds it both ways and requires refusal | Verify fails |
| Snapshot with missing, cut-off, mixed-generation or resealed files shown as verified | `SNAP-CHECK` re-hashes all 10 artifacts and re-derives the ledger rules; `ledgerbol-mcp` withholds every figure, the CLI and cockpit label the state | Evidence error |
| Hostile MCP input (smuggled frames, duplicate or space-padded keys, quoted ledger text) | Strict bounded JSON recognizer, one error for an oversized line, all ledger text escaped | JSON-RPC error |
| Offline tampering with historical master, journal, or merkle files | Opening master SHA-256 verified against `control.dat` before posting; `ledgerbol-verify` replays `g0000`..`gNNNN` and re-verifies every SHA-256 chain seal and `merkle.gNNNN` | `INV-6` abort |
| Whole history replaced by another consistent one, by the operator or by anyone who can write every file | `ledgerbol-verify --witness-policy` needs k of n witnesses that saw this history; `ledgerbol-witness` refuses forks and rollbacks ([witness.md](witness.md)) | Verify fails |
| Damage chosen so that the number of errors wraps the counter of the verifier to 0 | The result of `ledgerbol-verify` is a flag that is never cleared. Through v5.3.0 exactly 10,000 errors gave `PASS` | Verify fails |
| Close interrupted by a kill or a full disk | Files proved before the commit, `control.next` written first, `ledgerbol-recover` afterwards; tested at every write ([recovery.md](recovery.md)) | Exit `3` or `4`, lock held |
| One agent stopping everyone's close with a crafted file | Escrow accepts no direct entries, refused records stay counted, and overflow refuses the transaction. Through v5.0.0 any agent could abort the batch in these ways; a seeded generator now sends them every run | `E013` / `E008` / `E006` |
| Language-rule evasion (C calls, SQL, ISAM, unguarded money math) | Pure-COBOL static auditor (`tools/audit/ledgerbol-audit.cob`) runs first in `./build.sh` and CI | Build fails |

## 3. What a verified snapshot does not prove

The digests and seals are unkeyed. They show that the files of a generation agree with each other and with the ledger rules. Anyone who can write every file can build a different, equally consistent history. Only a checkpoint that was copied out earlier and held elsewhere exposes that: `ledgerbol-verify --checkpoint <file>` refuses a substituted history, and `tools/bench.sh smoke` tests this on every CI run. Signed checkpoints from independent witnesses do the same without a trusted copy on paper ([witness.md](witness.md)), as long as the witnesses are really different people.

A checkpoint from before v5.4.0 covers accounts and journals only. A list of refusals that was changed and sealed again got past it. Write a new one.

## 4. Non-goals and scope limits

ledgerbol is an experimental research framework and deterministic batch settlement simulator using non-monetary units. Its pure-COBOL `SHA-256`, LMS and `L-LMS-SHA256` implementations are not FIPS-140 validated, are not hardened against timing or power side channels, do not encrypt files at rest, and must never be used to custody real funds or protect regulated assets. See [DISCLAIMER.md](../DISCLAIMER.md).
