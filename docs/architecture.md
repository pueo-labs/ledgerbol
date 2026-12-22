# Architecture

This document specifies the design of ledgerbol: an air-gapped, post-quantum verifiable batch settlement framework and synthetic banking simulator for AI agents written in 100% pure COBOL. It combines classic tape-era batch architecture (sequential files, fixed-width records, packed decimal, control totals, old-master/new-master updates, 132-column greenbar reports, 3270-style phosphor inquiry screens) with modern safety controls built specifically for autonomous agents.

## 1. System overview

Agents never connect to a network service. Each registered agent communicates with the bank strictly through fixed-width sequential files:

```
  inbox/<agent-id>.txn        schedules/{rates,fees,standing}.dat
           |                                  |
           v                                  v
  +----------------------------------------------------------+
  |                  ledgerbol-batch (COBOL)                 |
  | 1. Verify previous master SHA-256 against control.dat    |
  | 2. Ingest & validate inbox files (H/D/T + control hash)  |
  | 3. Enforce policy guardrails (limits, freezes, HITL)     |
  | 4. SORT validated work & run old-master/new-master merge |
  | 5. Apply standing orders, tiered interest & fee splits   |
  | 6. Prove all 7 batch invariants (abort on any failure)   |
  | 7. Compute SHA-256 chain seal & commit next generation   |
  +----------------------------------------------------------+
           |                     |                    |
           v                     v                    v
  master/master.gNNNN     reports/greenbar.txt  reports/advice/
  master/journal.gNNNN    (132-col audit)       <agent>.gNNNN.txt
  master/holds.gNNNN             |
  master/pending.gNNNN           v
  master/rejects.gNNNN   ledgerbol-inquiry (3270-style curses)
  master/control.dat     ledgerbol-verify  (full genesis replay)
```

## 2. Modern controls in a retro batch model

1. **Per-account guardrails (policy limits):** Every account carries a single-transaction cap, a daily debit velocity limit, a credit/overdraft limit, and an account status (`A` Active, `F` Frozen, `S` Suspended, `C` Closed).
2. **Human-in-the-loop (HITL) approval suspense queue:** Any debit exceeding an account's `MAST-HITL-LIMIT` is neither posted nor discarded; it is routed into `pending.gNNNN` with code `H001`. An `OPERATOR` inbox batch later submits `APR` (approve, carrying the digest of the held item) or `REJ` (deny), or the item expires cleanly after its maturity window.
3. **Double-entry escrow holds (two-phase agent commitments):** Agents lock funds via `HLD` (moving funds on-ledger from the payer to `29000000` Escrow Liability while opening a tracked hold record), settle via `CAP` to the payee, or unwind via `REL` or expiry. Escrow funds are strictly conserved on the balance sheet.
4. **Atomic compound entries (`CMP`):** Multi-leg transactions sharing one `TXN-REF` (for example, one agent paying three collaborators in a single atomic batch action) must sum to zero across all legs or every leg rejects together.
5. **Data-driven rate, fee and standing-order schedules:** Interest tiers, flat + basis-point fees with largest-remainder revenue splits, and recurring stipends live in plain sequential data files under `schedules/`.
6. **Pure-COBOL SHA-256 tamper-evident chain:** Each generation hashes the previous chain seal together with the new master and journal files using a pure COBOL implementation of FIPS 180-4 SHA-256 (no C calls, no external crypto libraries). Any out-of-band edit to yesterday's master halts the batch before posting starts.
7. **Dry-run simulation and time-travel verification:** `ledgerbol-batch` supports a dry-run mode that proves every invariant and writes preview reports without advancing `control.dat`. `ledgerbol-verify` independently replays from genesis `master.g0000` through the latest generation, re-proving every trial balance, roll-forward and hash link.
8. **Per-agent settlement advice:** After every close, each agent receives `reports/advice/<agent-id>.gNNNN.txt` containing its opening balance, closing balance, available funds, accepted postings and rejected records with structured error codes so agents can inspect outcomes and self-correct.

## 3. Chart of accounts

All account numbers are 8-digit integers (`PIC 9(8)`). The leading digit identifies the accounting class. Under the bank's signed General Ledger convention, **debits are positive (`+`) and credits are negative (`-`)**.

| Range | Class | Normal side | Purpose |
|---|---|---|---|
| `10000000` | 1 Asset | Debit (`+`) | Vault Reserve Cash |
| `12000000` | 1 Asset | Debit (`+`) | Inter-Batch Clearing |
| `20000001`-`20999999` | 2 Liability | Credit (`-`) | Agent Operating Accounts |
| `21000001`-`21999999` | 2 Liability | Credit (`-`) | Agent Reserve Accounts (savings tier) |
| `29000000` | 2 Liability | Credit (`-`) | Escrow Holds Liability |
| `30000000` | 3 Equity | Credit (`-`) | Treasury Capital |
| `31000000` | 3 Equity | Credit (`-`) | Retained Earnings |
| `39990000` | 3 Equity | Credit (`-`) | Rounding Adjustment (`ROUNDING`) |
| `40000000` | 4 Revenue | Credit (`-`) | Transaction Fee Revenue |
| `41000000` | 4 Revenue | Credit (`-`) | Credit Line Interest Revenue |
| `42000000` | 4 Revenue | Credit (`-`) | Protocol Pool Revenue (split fee share) |
| `50000000` | 5 Expense | Debit (`+`) | Deposit Interest Expense |
| `51000000` | 5 Expense | Debit (`+`) | Agent Stipend Expense |

For an agent liability account (`2xxxxxxx`), a negative GL balance represents funds on deposit. On agent advice files and inquiry screens, spendable funds are displayed clearly alongside the signed GL balance:

```
Available Funds = (-GL_BALANCE) + CREDIT_LIMIT
```

(Because active escrow holds have already been moved on-ledger to `29000000`, `GL_BALANCE` already reflects locked funds.)

## 4. File formats and fixed-width layouts

Master accounts use fixed-length `RECORD SEQUENTIAL` files with `COMP-3` packed-decimal money fields. All human- and agent-facing files (inboxes, schedules, journals, holds, pending approvals, rejects, control file, reports and advice) use fixed-width `LINE SEQUENTIAL` ASCII records.

### 4.1 Control file (`master/control.dat`, 160 bytes, LINE SEQUENTIAL)

| Field | PIC | Bytes | Meaning |
|---|---|---|---|
| `CTRL-GEN-NUM` | `9(4)` | 1-4 | Current committed generation (`0000`..`9999`) |
| `CTRL-BUS-DATE` | `9(8)` | 5-12 | Business date `YYYYMMDD` of committed generation |
| `CTRL-MASTER-HASH` | `X(64)` | 13-76 | Hex SHA-256 of `master/master.gNNNN` |
| `CTRL-CHAIN-HASH` | `X(64)` | 77-140 | Cumulative chain SHA-256 linking genesis to `NNNN` |
| `CTRL-ACCT-COUNT` | `9(6)` | 141-146 | Number of accounts in current master |
| `CTRL-HOLD-COUNT` | `9(6)` | 147-152 | Number of open holds in `holds.gNNNN` |
| `CTRL-PEND-COUNT` | `9(6)` | 153-158 | Number of pending HITL approvals in `pending.gNNNN` |
| `CTRL-STATUS` | `X(2)` | 159-160 | `OK` on committed close |

### 4.2 Master account file (`master/master.gNNNN`, 115 bytes, RECORD SEQUENTIAL)

Sorted strictly ascending by `MAST-ACCT-ID`.

| Field | PIC | Storage | Meaning |
|---|---|---|---|
| `MAST-ACCT-ID` | `9(8)` | 8 | 8-digit account number (primary key) |
| `MAST-AGENT-ID` | `X(12)` | 12 | Owning agent ID (`SYSTEM` for bank accounts) |
| `MAST-ACCT-NAME` | `X(24)` | 24 | Human-readable account title |
| `MAST-CLASS` | `9(1)` | 1 | COA class `1`-`5` |
| `MAST-TIER` | `X(4)` | 4 | Rate tier (`OPER`, `RSRV`, `CRDT`, `SYST`) |
| `MAST-STATUS` | `X(1)` | 1 | `A` Active, `F` Frozen, `S` Suspended, `C` Closed |
| `MAST-BALANCE` | `S9(13)V99 COMP-3` | 8 | Signed GL balance in integer cents |
| `MAST-CREDIT-LIMIT` | `S9(13)V99 COMP-3` | 8 | Maximum permitted overdraft (positive cents) |
| `MAST-DAILY-LIMIT` | `S9(13)V99 COMP-3` | 8 | Maximum total debits per batch |
| `MAST-TXN-LIMIT` | `S9(13)V99 COMP-3` | 8 | Maximum single transaction amount |
| `MAST-HITL-LIMIT` | `S9(13)V99 COMP-3` | 8 | Debits above this route to HITL approval (`0` = off) |
| `MAST-LAST-SEQ` | `9(6) COMP-3` | 4 | Last posted inbox batch sequence number |
| `MAST-OPEN-DATE` | `9(8)` | 8 | Opening date `YYYYMMDD` |
| `MAST-LAST-POST-DATE` | `9(8)` | 8 | Last activity date `YYYYMMDD` |
| `MAST-POST-COUNT` | `9(9) COMP-3` | 5 | Cumulative count of posted journal lines |

### 4.3 Agent inbox file (`inbox/<agent-id>.txn`, 128 bytes, LINE SEQUENTIAL)

Each file consists of one `H` header record, zero or more `D` detail records, and one `T` trailer record.

- **Header (`H`):**
  `[1]` `H` | `[2-13]` `AGENT-ID` | `[14-19]` `BATCH-SEQ (9(6))` | `[20-27]` `BUS-DATE (YYYYMMDD)` | `[28-35]` `PRIMARY-ACCT (9(8))` | `[36-128]` filler/comment.
- **Detail (`D`):**
  `[1]` `D` | `[2-13]` `TXN-REF (X(12))` | `[14-16]` `TXN-CODE (X(3))` | `[17-24]` `DR-ACCT (9(8))` | `[25-32]` `CR-ACCT (9(8))` | `[33]` `DC-FLAG (X(1))` | `[34-48]` `AMOUNT (9(13)V99)` | `[49-56]` `EXPIRY-DATE (9(8))` | `[57-60]` `FEE-CODE (X(4))` | `[61-128]` `MEMO (X(68))`.
- **Trailer (`T`):**
  `[1]` `T` | `[2-7]` `DETAIL-COUNT (9(6))` | `[8-22]` `AMOUNT-SUM (9(13)V99)` | `[23-38]` `ACCT-HASH (9(16))` | `[39-128]` filler.

Where `ACCT-HASH = SUM(DR-ACCT + CR-ACCT)` over all `D` records in the file.

### 4.4 Supported transaction codes

| Code | Who can submit | Behavior |
|---|---|---|
| `XFR` | Account owner or `OPERATOR` | Standard 2-leg transfer: Debit `DR-ACCT`, Credit `CR-ACCT` by `AMOUNT`. Applies the fee schedule if configured. `OPERATOR` entries carry no fee; this holds for `HLD` too. |
| `CMP` | Account owner or `OPERATOR` | One leg of a multi-leg compound transaction (`DC-FLAG = D` uses `DR-ACCT`, `C` uses `CR-ACCT`). All legs sharing `TXN-REF` must sum to zero or the whole group rejects (`E018`). |
| `HLD` | Payer owner or `OPERATOR` | Opens an escrow hold: Debit `DR-ACCT`, Credit `29000000`, creates hold record naming payee `CR-ACCT` and `EXPIRY-DATE`. |
| `CAP` | Payer owner or `OPERATOR` | Captures an open hold (`TXN-REF` = hold ID): Debit `29000000`, Credit payee `CR-ACCT`. |
| `REL` | Payer, payee or `OPERATOR` | Releases an open hold (`TXN-REF` = hold ID): Debit `29000000`, Credit original payer `DR-ACCT`. |
| `APR` | `OPERATOR` only | Approves a pending HITL item (`TXN-REF` = pending ID) and posts it in the current batch. `MEMO` must hold the digest of the item (`E034` otherwise). The other fields are not used. |
| `REJ` | `OPERATOR` only | Denies a pending HITL item (`TXN-REF` = pending ID). |
| `FRZ` | `OPERATOR` only | Freezes `DR-ACCT` (`MAST-STATUS = F`; rejects future debits, still receives credits and interest). |
| `UFR` | `OPERATOR` only | Unfreezes `DR-ACCT` (`MAST-STATUS = A`; blocked on closed accounts). |
| `OPN` | `OPERATOR` only | Opens a new agent account (`20000001`-`21999999`) inserted in strictly sorted order with configured limits. |
| `LIM` | `OPERATOR` only | Dynamically updates `TXN`, `DAY`, `HITL`, or `CRDT` limit on `DR-ACCT` (selected by `FEE-CODE`). |
| `CLS` | `OPERATOR` only | Safely closes an agent account (`MAST-STATUS = C`) only when balance is `0.00` and zero open holds exist (`E032` otherwise). |
| `SPL` | Account owner or `OPERATOR` | Weighted multi-party exact split (`DC-FLAG = D` total + `C` recipients with integer weights) computed via `MATH-SPLIT` largest-remainder method. |
| `REV` | `OPERATOR` only | Immutable reversing entry offsetting all legs of a prior-generation `TXN-REF` (rejects missing `E033`, duplicate `E021`, or `CLSE` rows). If several agents used the reference, `E033` is given until `MEMO` begins with `AGENT=` and the name of the one that sent the payment, for example `AGENT=CODER PAID TWICE`. For an entry of the operator that is `AGENT=OPERATOR`. The other fields are not used. The entry is named `REV-` and the first 8 characters. A second one of the same night that would have the same name gets 4 characters, `#` and a number. An entry with a leg on `29000000`, or with more than 64 legs, is refused with `E033`: use `REL` for a hold. |

Rules that hold for every code:

- **Escrow is moved only by holds.** `XFR`, `HLD`, `CMP`, `SPL` and `APR` refuse `29000000` as either account (`E013`; `E018` for the whole `CMP` or `SPL` group). `HLD`, `CAP`, `REL` and expiry post the escrow leg themselves.
- **"Payer owner" means the agent that owns the payer account**, whoever opened the hold. An HTLC hold is captured by its preimage instead.
- **One agent cannot stop the close.** A bad record, or an amount too large to add up, refuses that file or transaction with a reason code. It never aborts the batch. Only the operator can: an operator entry, or a limit set by the operator, that takes a balance past 9,999,999,999,999.99 stops the batch with `F099`.
- **A file is accepted or refused as a whole** for `E001` to `E008`: one non-numeric field, blank transaction reference, unknown record type or detail after the trailer refuses the file, and each of its details counts as rejected. An unknown transaction code (`E008`) refuses only its own record. Control totals too large to hold give `E006`. A refused file gets one row on the reject register, for the first fault found.
- **Control characters are refused.** A byte below `x'20'` anywhere in a record, or a file with 1,000 lines or more, refuses the file (`E008`).
- **One file number per agent, not per account.** It is kept on the agent's lowest account and carried over when the operator opens a lower one. Before v5.2.0 it was not, and such an agent started again at 1. The first close after an upgrade uses the highest number of all its accounts, so its next file needs a number above that; a lower one is refused (`E003` or `E044`).
- **Business dates never go back.** A nightly or period close for a date before the committed one is refused (exit `2`) and changes nothing.
- **Registers keep the newest 256 holds and the newest 256 approvals.** When a register is full, the oldest item that is no longer open makes room. `E021` is given only when all 256 are open, or when this agent already has 64 open holds or 64 waiting approvals. So no agent can take the register from the others. `OPERATOR` has no such share for its holds. The ID of a dropped item can be used again.
- **An approval is bound to the item.** The digest is the SHA-256 of the open row in `master/pending.gNNNN`, without trailing spaces or line end. It covers the reference, agent, both accounts, amount, both dates and memo. `ledgerbol pending` and the cockpit show it with those fields. An item keeps the first 56 of the 68 memo characters, so nothing after them is approved or posted.
- **One reference, one payment (`E035`).** A reference that an agent used in a posted `XFR`, `CMP`, `SPL` or `HLD`, or in a held item that was approved, cannot be used by the same agent for another of these in the next 30 generations. The same holds while an item with this reference waits for approval, and for a second use in the same file. It does not matter whether amount or payee are the same: one of the two would be a mistake.
  - The check comes before every other check of the record. An agent that repeats a payment learns that it was already made, and not that its limit is used up.
  - A payment that was refused, denied or expired was never made, so `E035` does not apply to it. But hold and approval IDs are shared by all agents. A new hold gets `E021` while the register of holds still lists its reference, and so does a payment that needs approval while the register of approvals lists it, whoever used it and whether it is open or not. Use a new reference, best with the agent's name in front.
  - Legs of one `CMP` or `SPL` group share one reference and are one payment. `CAP` and `REL` name an existing hold and are not checked. For `E035` each agent has its own references, and `OPERATOR` is an agent here.
  - The close reads the journals of the last 30 generations. After that a reference can be used again. An agent that may retry later than that must ask with `ledgerbol lookup`, which reads the whole history.
- **Who comes first.** The close reads `OPERATOR` first, then the agents in the order of their lowest account number, and the records of each file from top to bottom. Expiry and interest come after all files. An approval and a payment in the same night therefore do not depend on when the files arrived.
- **Which refusal wins.** A record gets one code, for the first of these faults: used reference (`E035`), amount not positive (`E017`), duplicate hold ID (`E021`, `HLD` only), unknown account (`E010`), direct entry on escrow (`E013`), full register for a hold (`E021`), status of the accounts (`E011`, `E012`), foreign account (`E013`), single limit (`E014`), daily limit (`E015`), approval needed (`H001`, or `E021` when there is no place), funds (`E016`), hash lock (`E042`). A `CMP` or `SPL` group gets `E035` or `E018` for all its legs.
- **A limit of zero is no limit.** This holds for the single, daily and approval limits. `OPERATOR` is not bound by the three limits, only by funds.
- **The daily limit is per business date.** What earlier closes for the same date took counts too. Amounts under an approval do not count: a person decided on them.
- **An approval waits three days.** An item that is still open in the close for its date plus three days expires there. The approval must be in that close at the latest. When nights were skipped, a close after the last day gives `E030` for the approval, and `E020` for the capture of a hold after its expiry date.
- **An approved item carries no fee.** The fee schedule applies when a payment posts straight from an inbox. `NONE` in `FEE-CODE` posts an `XFR` or `HLD` without a fee, and any agent may write it: fees here are for study and are not a control.
- **`OPN` fields.** `AMOUNT` is the single limit. `MEMO` holds the agent in columns 1 to 12 (no space or `/` inside the name), the account name in 13 to 36, the tier in 37 to 40 (`RSRV`, anything else is `OPER`), and then three whole numbers of 8 digits: overdraft in 41 to 48, daily limit in 49 to 56, approval limit in 57 to 64. Blank is zero. Anything else that is not 8 digits is refused (`E008`).
- **A close serves 64 agents,** `OPERATOR` included. An `OPN` for one more agent is refused (`E008`). If an older ledger has more, each close names the agents whose files it does not read.
- **A hold's `EXPIRY-DATE`** is a calendar date or zeros for none (`E008` otherwise).
- **`SPL` weights.** Each `C` record holds the weight of its account in `EXPIRY-DATE`, as a whole number above zero. Its `AMOUNT` is not used.
- **A close starts only from proved files.** Holds, approvals, file numbers, rejects and the journal of the opening generation must match its manifest, or the close stops with exit `2` and changes nothing. The other journals of the last 30 generations must be there, balance, and have as many rows as their summary says. `ledgerbol-verify` proves them in full.
- **Schedules are read whole or not at all.** More rows than fit (64 keys, 64 standing orders, 32 rates, 32 revoked agents, 32 revoked roots, 16 fees, 16 quorum keys) stop the close with exit `2`. A key or revocation that was ignored would let the wrong file through. So does a row that cannot be read as meant: an amount with a decimal point, an unknown account, a rule other than `DAILY`, an unknown tier or transaction code, escrow as an account, weights that are all zero, or text beyond the end of the row.
- **A standing order obeys the credit limit** of the agent it debits. One that would go past it is not posted and gets `E016` on the reject register, under `SYSTEM`. It is not in the count of refused inbox records.

### 4.5 Auxiliary generation files

- `master/journal.gNNNN` (160 bytes, LINE SEQUENTIAL): Every posted journal leg, sorted by `(JRN-ACCT-ID, JRN-ENTRY-SEQ)`, carrying generation, date, entry sequence, txn ref, code, agent, account, counterparty, sign, amount, source tag (`INBX`/`INTR`/`FEE `/`STND`/`ESCR`/`HITL`/`RNDG`) and memo.
- `master/holds.gNNNN` (128 bytes, LINE SEQUENTIAL): Open and closed escrow holds carried forward each night.
- `master/pending.gNNNN` (128 bytes, LINE SEQUENTIAL): HITL pending approvals awaiting operator action or expiry.
- `master/rejects.gNNNN` (160 bytes, LINE SEQUENTIAL): Every file-level and record-level rejection with reason code and details. If the file had a usable number, the details end with `SEQ=nnnnnn` in columns 105 to 114, row columns 151 to 160.
- `master/replay.gNNNN` (LINE SEQUENTIAL): two lists of `AGENT(12)|FILE-NUMBER(6)|SHA-256(64)`. First the register of up to 256 recent files that recognizes a file sent again. A key rotation clears an agent's rows there. Then, from v5.2.0, the line `FILES-ACCEPTED|nnn` and the files this generation itself accepted. The second list is only ever read by `ledgerbol lookup`.

### 4.6 Data-driven schedules (`schedules/`)

- `schedules/rates.dat` (64 bytes): Tier code (`OPER`, `RSRV`, `CRDT`), balance side (`C` credit deposit or `D` debit overdraft), annual rate (`9V9(6)`), offset GL account (`50000000` expense or `41000000` revenue).
- `schedules/fees.dat` (96 bytes): Transaction code (`XFR`, `HLD`), flat fee cents, basis-point rate (`9(4)` in 1/10,000ths), min/max bounds, and up to 3 revenue split accounts with integer weights (distributed via the largest-remainder method).
- `schedules/standing.dat` (128 bytes): Recurring standing orders (e.g., daily agent compute stipend from `51000000` to active operating accounts).

## 5. Reason code catalog

| Code | Scope | Meaning |
|---|---|---|
| `E001` | File | Missing or malformed `H` header record |
| `E002` | File | Header agent ID does not match inbox file owner |
| `E003` | File | Batch sequence number `<= MAST-LAST-SEQ` (idempotent skip) |
| `E004` | File | Missing or malformed `T` trailer record |
| `E005` | File | Trailer detail count mismatch (entire file rejected) |
| `E006` | File | Trailer amount sum mismatch (entire file rejected) |
| `E007` | File | Trailer account hash total mismatch (entire file rejected) |
| `E008` | File or record | Invalid record type, non-numeric field, blank reference, control character or more than 256 details (entire file rejected); unknown transaction code (record) |
| `E010` | Record | Unknown debit or credit account |
| `E011` | Record | Debit account is frozen (`F`) |
| `E012` | Record | Debit or credit account is suspended (`S`) or closed (`C`) |
| `E013` | Record | Unauthorized debit account for submitting agent, or a direct entry on escrow account `29000000` |
| `E014` | Record | Single-transaction cap (`MAST-TXN-LIMIT`) exceeded |
| `E015` | Record | Daily velocity cap (`MAST-DAILY-LIMIT`) exceeded |
| `E016` | Record | Insufficient funds / credit limit exceeded |
| `E017` | Record | Amount must be strictly positive |
| `E018` | Group | Compound `CMP` legs for `TXN-REF` do not sum to zero |
| `E020` | Record | Escrow hold ID not found or not open |
| `E021` | Record | Duplicate escrow hold or approval ID, 64 of them already open for this agent, or 256 in all |
| `E022` | Record | Unauthorized escrow capture or release |
| `E030` | Record | Pending HITL approval ID not found or not pending |
| `E031` | Record | Operator-only code submitted by non-operator |
| `E032` | Record | Account cannot be closed (system account, non-zero balance, or active escrow holds) |
| `E033` | Record | Reversal target `TXN-REF` not found in previous generation journal, or it is an escrow entry or has more than 64 legs |
| `E034` | Record | Approval without the digest of the held item, or with the digest of other details |
| `E035` | Record | The agent already used this reference for a payment in the last 30 generations, or for one that waits for approval |
| `H001` | Record | Exceeds `MAST-HITL-LIMIT`; routed to pending approval queue |
| `F099` | Batch | `ON SIZE ERROR` or invariant failure; batch aborted |

## 6. The seven batch invariants

Every nightly run proves all seven invariants before writing `control.dat`. If any check fails, the batch exits nonzero and leaves yesterday's generation current.

1. **Transaction balance:** Sum of journal lines for every posted transaction equals `0.00`.
2. **Trial balance:** Sum of all account balances in `master.gNNNN` equals `0.00`.
3. **Roll-forward:** For every account, `opening_balance + sum(posted_lines) = closing_balance`.
4. **Control totals:** Every accepted inbox file matched detail count, amount sum and account hash total; batch-wide `records_read = posted + held + rejected + skipped`.
5. **Escrow conservation:** `(-GL_BALANCE(29000000)) = SUM(open hold amounts in holds.gNNNN)`.
6. **Hash chain continuity:** SHA-256 of the opening master equals `CTRL-MASTER-HASH` in `control.dat` before posting begins.
7. **Zero normalization:** No zero balance retains a packed negative-zero nibble (`x'0D'`) on commit or prints as `-0.00`.

## 7. 132-column greenbar audit report layout

`ledgerbol-report` reads a committed (or dry-run) generation and produces `reports/greenbar.gNNNN.txt` (copied to `reports/greenbar.txt`):

1. **Cover & Executive Control Summary** (generation, date, SHA-256 master & chain seals, file & record counts).
2. **Seven-Invariant Proof Scorecard** (expected, actual, delta, `PASS`/`FAIL` for every check).
3. **General Ledger Trial Balance & Balance Sheet** (control breaks by COA class `1`-`5`, class subtotals, grand total `0.00`).
4. **Per-Agent Statements** (opening, debits, credits, fees, interest, closing GL balance, available funds, last batch seq).
5. **Escrow Hold Register & HITL Pending Approvals Queue**.
6. **Reject & Exception Register** (file, record, agent, txn ref, code, explanation).
7. **Rounding Account (`39990000`) & Drift Summary**.

## 8. 3270-style inquiry screen map (`ledgerbol-inquiry`)

80x24 curses `SCREEN SECTION` application in phosphor green (`FOREGROUND-COLOR 2`) with an amber toggle (`FOREGROUND-COLOR 6 HIGHLIGHT`) on black background:

- **Line 1:** Top status bar (`LEDGERBOL/3270  GEN:NNNN  DATE:YYYY-MM-DD  TB:0.00  SEAL:OK`)
- **Lines 2-22:** Active screen viewport
- **Line 23:** Command / status message line (`==> `)
- **Line 24:** Function-key legend (`F1=HELP F2=PHOSPHOR F3=EXIT F4=TRIAL F5=ACCTS F6=JRNL F7=PREV F8=NEXT F9=HOLDS F10=REJECTS`)

Screens:
1. **Main Menu & Generation Health** (system summary, chain seal, quick jump)
2. **Account Directory & Lookup** (filter by account ID or agent ID, shows GL balance and available funds)
3. **Account Detail & Paged Journal Walk** (walks directly from selected account to its journal lines with F7/F8 paging)
4. **Trial Balance & Invariant Dashboard** (class totals and 7-check status)
5. **Escrow Holds & Pending HITL Queue**
6. **Reject Register Browser**
7. **Help & Reason Code Reference**
8. **Agent Policy Guardrails Matrix (`G`)** (per-account TXN/DAILY/HITL/CREDIT limits & status)
9. **Live Income Statement / P&L View (`I`)** (Class 4 Revenue, Class 5 Expense, Net Income)

## 9. Program inventory (100% COBOL)

| Program | Path | Role |
|---|---|---|
| `ledgerbol-audit` | `tools/audit/ledgerbol-audit.cob` | Static 7-rule COBOL language and math auditor |
| `math-interest` | `src/lib/math-interest.cob` | Exact integer quotient/remainder daily interest subprogram |
| `math-split` | `src/lib/math-split.cob` | Largest-remainder fee/payment splitter subprogram |
| `math-fee` | `src/lib/math-fee.cob` | Flat + basis-point single-rounded fee subprogram |
| `sha256` | `src/lib/sha256.cob` | Pure-COBOL FIPS 180-4 SHA-256 subprogram |
| `ledgerbol-init` | `src/ledgerbol-init.cob` | Genesis master (`g0000`), COA and agent initializer |
| `ledgerbol-inbox` | `src/ledgerbol-inbox.cob` | Agent inbox packager (`BUILD`) and pre-flight validator (`CHECK`) |
| `ledgerbol-batch` | `src/ledgerbol-batch.cob` | Nightly batch posting, guardrails, schedules, invariants, sealing |
| `ledgerbol-close` | `src/ledgerbol-close.cob` | Period-end P&L close into Retained Earnings + 132-col Income Statement |
| `ledgerbol-report` | `src/ledgerbol-report.cob` | 132-column greenbar audit report generator |
| `ledgerbol-export` | `src/ledgerbol-export.cob` | RFC-4180 CSV exporter (`accounts.csv`, `journal.csv`) |
| `ledgerbol-verify` | `src/ledgerbol-verify.cob` | Genesis-to-tip chain and invariant replay verifier |
| `ledgerbol-witness` | `src/ledgerbol-witness.cob` | Signs checkpoints for another party, and refuses forks and rollbacks ([witness.md](witness.md)) |
| `ledgerbol-recover` | `src/ledgerbol-recover.cob` | Finishes or rolls back an interrupted close ([recovery.md](recovery.md)) |
| `ledgerbol-inquiry` | `src/ledgerbol-inquiry.cob` | 3270-style phosphor green/amber inquiry terminal (9 screens) |
| `ledgerbol` | `src/ledgerbol.cob` | Safe front-door CLI (`status`, `receipt`, `explain`) |
| `ledgerbol-mcp` | `src/ledgerbol-mcp.cob` | Local read-only MCP stdio server |
| `ledgerbol-pq` | `src/ledgerbol-pq.cob` | Hash-based key generation, signing and verification |
| `ledgerbol-prove` | `src/ledgerbol-prove.cob` | Merkle Sum Root and inclusion proofs |
| `ledgerbol-reconcile` | `src/ledgerbol-reconcile.cob` | Offline two-ledger swap reconciler |
| `ledgerbol-lab` | `src/ledgerbol-lab.cob` | Money-mechanics experiments |
| `sha512`, `sha3-512` | `src/lib/sha512.cob`, `src/lib/sha3-512.cob` | FIPS 180-4 SHA-512 and FIPS 202 SHA3-512 subprograms |
| `file-block` | `src/lib/file-block.cob` | 4,096-byte block reader with a proven final length, used by all three file hashes |
| `file-proof` | `src/lib/file-proof.cob` | Syncs an output file and compares it with what was written |
| `commit-control` | `src/lib/commit-control.cob` | The one commit path for `control.dat`, by way of `control.next` |
| `lms` | `src/lib/lms.cob` | Standard LMS (RFC 8554) keys, signatures and verification |
| `lms-check` | `src/lib/lms-check.cob` | Checks a standard signature from an envelope against the registered value |
| `hex-codec` | `src/lib/hex-codec.cob` | Bytes to hex and back |
| `pq-custody` | `src/lib/pq-custody.cob` | Key files, leaf state and signing, shared by `ledgerbol-pq` and `ledgerbol-witness` |
| `envelope-check` | `src/lib/envelope-check.cob` | Checks one signature file for a given purpose, signer and ledger |
| `hist-link` | `src/lib/hist-link.cob` | History hash of one generation |
| `pq-lms` | `src/lib/pq-lms.cob` | Older research scheme `L-LMS-SHA256` |
| `merkle-sum` | `src/lib/merkle-sum.cob` | Signed-balance Merkle Sum Tree subprogram |
| `snap-check` | `src/lib/snap-check.cob` | Evidence state of one committed generation, shared by the CLI, MCP server and cockpit |
