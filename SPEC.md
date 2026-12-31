# ledgerbol Protocol Specification (v5.0)

This document defines the canonical, implementation-independent protocol rules for **ledgerbol**: an air-gapped, post-quantum verifiable double-entry batch settlement framework. Any conforming implementation (whether in COBOL, Rust, Go or Python) that processes the same genesis state, schedules and signed batch envelopes MUST produce identical state roots, Merkle Sum Roots, chain seals and rejection outcomes.

See [DISCLAIMER.md](DISCLAIMER.md) for research scope and experimental cryptography notices.

## 1. Deterministic State Transition Model

The ledger evolves in discrete, immutable **generations** `g = 0, 1, 2, ...`:

```
S_{g+1}, R_{g+1}, J_{g+1}, P_{g+1} = F(S_g, Envelopes_{g+1}, Schedules_{g+1}, Date_{g+1})
```

Where:
- `S_g` is the committed state at generation `g`:
  - `master.gNNNN`: sorted fixed-length `RECORD SEQUENTIAL` account master (`MAST-ACCT-ID` strictly ascending, `COMP-3` integer-cent balances).
  - `holds.gNNNN`: escrow and HTLC hold register (`LINE SEQUENTIAL`).
  - `pending.gNNNN`: HITL suspense approval queue (`LINE SEQUENTIAL`).
  - `control.dat`: atomic commit pointer holding generation number, business date, master SHA-256, and cumulative chain seal (`CHAIN-HASH`).
  - `merkle.gNNNN`: Merkle Sum Root (`MST-RTV2`, depth, leaf count, and `+0.00` global trial-balance proof).
- `Envelopes_{g+1}` are fixed-width inbox files `inbox/<agent-id>.txn` plus optional post-quantum signature envelopes `inbox/<agent-id>.sig`.
- `J_{g+1}` is `journal.gNNNN`, sorted ascending by `(JRN-ACCT-ID, JRN-ENTRY-SEQ)`.
- `R_{g+1}` is `rejects.gNNNN` (structured reason codes `E001`-`E049`, `H001`, `H002`, `F099`).
- `P_{g+1}` are per-agent settlement advice files (`reports/advice/<agent>.gNNNN.txt`) carrying `CHAIN-SEAL` and `MERKLE-SUM-ROOT`, paired with on-demand `O(log N)` Merkle Sum Inclusion Proofs from `ledgerbol-prove`.

**Fail-closed finality:** `F` must prove all batch invariants before committing `control.dat`. Any violation aborts the transition and leaves `S_g` authoritative.

## 2. Exact Decimal Arithmetic Rules

All monetary values are signed integer cents stored in `S9(13)V99 COMP-3` (8 bytes, range `+-9,999,999,999,999.99`).
- Addition and subtraction are exact integer cent operations.
- Daily interest (`actual/365`) and basis-point fees (`1/10,000`) use single-step integer quotient-and-remainder (`DIVIDE N BY D GIVING q REMAINDER rem`) with exact half-even tie breaking (`2 * rem > D` rounds up; `2 * rem = D` rounds to even `q`). No intermediate value is ever rounded.
- Multi-party splits (`FEE`, `SPL`) use the deterministic Largest-Remainder Method with ties broken by ascending `ACCT-ID`.
- Every arithmetic statement on money carries `ON SIZE ERROR`; any overflow aborts the batch (`F099`).
- Zero closing balances are normalized to positive zero (`+0.00`, never `x'0D'`).

See [docs/math.md](docs/math.md) for full proofs.

## 3. Post-Quantum Hash-Based Signatures

New keys use standard LMS (section 3.4). Sections 3.1 to 3.3 describe the older research scheme `L-LMS-SHA256`, which stays valid for registered keys.

To eliminate reliance on elliptic-curve or integer-factorization assumptions (broken by Shor's algorithm) while remaining 100% pure SHA-256, ledgerbol defines **`L-LMS-SHA256`**, a stateful Merkle hash-based signature scheme modeled on **NIST SP 800-208 / RFC 8554 (`LMS_SHA256_M32` + `LMOTS_SHA256_N32_W2`)**.

### 3.1 Parameters
- Hash function: FIPS 180-4 `SHA-256` (`n = 32` bytes, 64 lowercase hex characters).
- Winternitz parameter: `w = 4` (2 bits per digit, base-4).
- Message digest chains: `len1 = 128` (256 bits / 2 bits per chain).
- Checksum chains: `len2 = 5` (checksum `C = sum_{i=0}^{127} (3 - d_i) <= 384 < 4^5`).
- Total one-time chains per leaf: `p = len1 + len2 = 133`, maximum chain length `w - 1 = 3`.
- Tree height: `h in {1..10}` (`2^h` one-time leaves per keypair; `h=10` yields `1,024` signed batches; `h=3..5` supported for research simulations and fast key rotation).

### 3.2 Domain-Separated Key & Chain Derivation
All inputs to `SHA-256` use explicit ASCII domain prefixes:
- One-time chain secret `sk[q, i]` for leaf index `q` (`0 <= q < 2^h`) and chain `i` (`0 <= i < 133`):
  `sk[q, i] = SHA256("LMS-SK|" || SEED-HEX || "|" || Q4 || "|" || I3)`
- Chain step function `chain(x, start, steps, q, i)`:
  For `k = start .. start + steps - 1`:
  `x = SHA256("LMS-CH|" || x || "|" || Q4 || "|" || I3 || "|" || K1)`
- One-time public key `ots_pk[q]`:
  `y_i = chain(sk[q, i], 0, 3, q, i)` for `i = 0..132`
  Starting from `h_acc = "0" * 64`, fold incrementally for `i = 0..132`:
  `h_acc = SHA256("LMS-PKSTEP|" || h_acc || "|" || I3 || "|" || y_i)`
  Set `ots_pk[q] = h_acc` (incremental folding keeps memory strictly bounded inside ISO COBOL working storage).
- Merkle tree leaves and internal nodes:
  `leaf[q] = SHA256("LMS-LEAF|" || Q4 || "|" || ots_pk[q])`
  `node[level, idx] = SHA256("LMS-NODE|" || L2 || "|" || IDX4 || "|" || left || "|" || right)`
- Public key root: `PQ-PUBKEY = node[h, 0]` (64 lowercase hex characters).

### 3.3 Signing & Ledger-Enforced Non-Reuse
- An agent signs the SHA-256 digest `M` of its canonical inbox file `inbox/<agent>.txn` using leaf index `q = HDR-BATCH-SEQ - 1` (or explicit `SIG-LEAF-IDX` strictly increasing per `MAST-PQ-SEQ`).
- For each base-4 digit `d_i in {0,1,2,3}` of `(M || checksum)`:
  `sig_i = chain(sk[q, i], 0, d_i, q, i)`.
- Signature envelope `inbox/<agent>.sig` contains: `SIG-AGENT`, `SIG-HEIGHT`, `SIG-LEAF-IDX`, `SIG-MSG-HASH`, 133 hex `sig_i` lines, and `h` sibling `auth_path` lines.
- **Verification:** Recompute `d_i`, advance each `sig_i` by `(3 - d_i)` steps to recover `y_i`, fold into `ots_pk[q]`, compute `leaf[q]`, fold up `h` sibling hashes using the parity bits of `q`, and assert `recovered_root == MAST-PQ-PUBKEY`.
- **State safety:** Because the ledger rejects any batch whose sequence `<= MAST-LAST-SEQ`, one-time leaf reuse is structurally prevented on-ledger. Key rotation (`ROT`) commits a new 64-hex `PQ-PUBKEY` before `q` reaches `2^h - 1`.

### 3.4 Standard LMS (RFC 8554)

- **Parameters:** `LMS_SHA256_M32_H5` (type 5, 32 files) or `LMS_SHA256_M32_H10` (type 6, 1,024 files), each with `LMOTS_SHA256_N32_W4` (type 3). A public key has 56 bytes and a signature 2,348 or 2,508 bytes, both exactly as in [RFC 8554](https://www.rfc-editor.org/rfc/rfc8554.html). One tree, no HSS.
- **Registered value:** key registry, quorum file, revocation list and `ROT` hold 64 hex digits per key. For a standard key they are `SHA256("LMS-PUB|" || public key as 112 lowercase hex digits)`. An `L-LMS` root is a hash of other text, so a value fits one scheme only.
- **Signed message:** these 379 ASCII bytes, not their hash. `LEDGER-ID` is padded with spaces to 24 characters and `PURPOSE` to 16. The hashes are over the bytes of the signed file, in lowercase hex.
  `"PQ-V2|" || LEDGER-ID || "|" || PURPOSE || "|" || EXPIRY || "|" || SHA-256 || "|" || SHA-512 || "|" || SHA3-512`
- **Envelope:** one line per field.

| Line | Content |
|---|---|
| `SIG-VER\|2` | Required for this scheme |
| `SIG-META\|` | `LEDGER-ID(24)\|PURPOSE(16)\|ALGORITHM(21)\|EXPIRY(8)`, algorithm `LMS-SHA256-M32-H5-W4` or `LMS-SHA256-M32-H10-W4` |
| `SIG-SHA512\|`, `SIG-SHA3\|`, `SIG-MSG\|` | The three hashes. `SIG-MSG` is SHA-256 and is not used for the check |
| `SIG-HDR\|` | `SIGNER(12)\|HEIGHT(2)\|LEAF(4)\|REGISTERED-VALUE(64)` |
| `SIG-PUB\|` | Public key, 112 lowercase hex digits |
| `SIG-LMS\|` | Signature in lowercase hex, up to 128 digits per line, in order |
| `SIG-END` | End of this signature. A quorum file has several signatures |

- **Verification:** the algorithm name must be one of the known ones, the public key must have the registered value and the types of the registered height, the signature must have the exact length, its leaf number must be `HDR-BATCH-SEQ - 1` for an agent, and it must verify as in RFC 8554 section 5.4. Otherwise the file gets `E040`. In a quorum such a signature does not count.
- **Private key:** derived from the seed file, with the height in the hashed text. One-time elements as in RFC 8554 Appendix A. The randomizer uses the same formula with index `0xFFFD`. A seed file is one line. A key generator MUST refuse a seed of fewer than 32 or more than 256 characters, with control characters, or followed by other text. A signer MUST refuse a blank first line. Each empty line at the end of the state file counts as one used leaf.
- **Leaf state:** a signer adds a line with the next leaf number to the state file, syncs it, and reads the file back. It releases the signature only if its line is there, has the highest number, and is the only one with that number. Lines are never removed. This holds for two signers on one file, also through a link.
- **Limit of the sync:** GnuCOBOL does not report an error of the sync itself. If the disk fails at that moment and power is lost afterwards, the line can be missing although a signature was released. Replace a key (`ROT`) after a disk error on the machine that signs.

## 4. Signed-Balance Merkle Sum Tree (`MST-SHA256`, node format 2)

At every close, the bank constructs a complete binary Merkle Sum Tree over all `N` accounts in `master.gNNNN` (padded to next power of 2 with zero-balance sentinel leaves):

- Real leaf `i` (`1 <= i <= N`):
  - `L_sum = MAST-BALANCE` (signed integer cents)
  - `L_hash = SHA256("MST-LEAF|" || MAST-ACCT-ID || "|" || SIGNED-BAL-16 || "|" || MAST-STATUS || "|" || MAST-AGENT-ID)`
- Padding leaf (`i > N`):
  - `L_sum = 0`, `L_hash = SHA256("MST-PAD|" || IDX4)`, with the leaf number `i` in 4 digits
- `SIGNED-...-16` is `+` or `-` and 15 digits of cents, zero always with `+`. `MAST-AGENT-ID` keeps its spaces (12 characters). There is always at least one level of inner nodes, so one account gives depth 1.
- Internal node from children `(L_hash, L_sum)` and `(R_hash, R_sum)`:
  - `P_sum = L_sum + R_sum` (exact packed-decimal `ADD ... ON SIZE ERROR`)
  - `P_hash = SHA256("MST-NODE2|" || L_hash || "|" || SIGNED-LSUM-16 || "|" || R_hash || "|" || SIGNED-RSUM-16)`
- **Zero-sum invariant:** At the root, `ROOT_SUM` MUST equal `0.00`, and `ROOT_HASH` is published as an `MST-RTV2` record in `master/merkle.gNNNN`. Advice files carry the same hash as `MERKLE-SUM-ROOT=`.
- **Inclusion proof (`O(log N)`):** An agent receives its leaf data plus sibling `(DIR, SIB_HASH, SIB_SUM)` entries from leaf to root. An independent verifier (`ledgerbol-prove`) folds the path upward and proves:
  1. Recomputed root hash equals the published `MST-RTV2` root.
  2. Recomputed root sum equals `0.00`.
- **Why both child sums are hashed.** Format 1 (`MST-ROOT`, used through v4.0.0) hashed `"MST-NODE|" || L_hash || "|" || R_hash || "|" || SIGNED-PSUM-16`, with the same leaves and padding: only the total was bound. With a vault of 400.00 and two depositors owed 400.00 each, one root could prove to each depositor that the other held 0.00. This is the known summation flaw in sum trees ([docs/research.md](docs/research.md)). Format 2 commits to each child's sum, so at most one of the two stories verifies.
- **Format 1 history.** `ledgerbol-verify` still replays a generation that published an `MST-ROOT` record, because replay rebuilds the whole tree from the master and never relied on the split. Such a generation cannot issue inclusion proofs, and an `MST-ROOT` record after an `MST-RTV2` record is a verification failure, as is a missing root or manifest once an earlier generation had one. Proof files start with `PRF-HD2`; `PRF-HDR` files are refused. The generation number in that header is a label and is not hashed: the root passed to `VERIFY` decides which generation is proved.
- **What a proof does not show.** Balances are signed, so a `0.00` root says that the books add up. It does not say that assets exist, that every liability was entered, or that payments can be funded. Omitted accounts surface only through replay or when their owners check.

## 5. Hash Time-Locked Escrows (HTLCs) & Air-Gapped Atomic Swaps

An escrow hold (`HLD`) may optionally carry a 64-hex `HOLD-HASHLOCK` (`SHA256(preimage)`) stored in `master/htlc.gNNNN` (sidecar keyed by `HOLD-ID` to preserve 100% compatibility with fixed 128-byte `holds.gNNNN` records):
- **Hash-locked capture (`CAP`):** Any party (including the payee!) presenting the exact ASCII preimage in `DTL-MEMO` such that `SHA256(preimage) == HOLD-HASHLOCK` captures the hold directly to `HOLD-PAYEE-ACCT`. An incorrect preimage rejects with `E042`.
- **Early-cancel protection:** While an HTLC hold is open and unexpired, the payer cannot unilaterally release (`REL`) it; only the payee or `OPERATOR` may release it early, preserving cross-bank swap atomicity until `HOLD-EXPIRY-DATE`.
- **Timeout refund:** If no valid preimage is presented by `HOLD-EXPIRY-DATE`, the batch automatically unwinds the hold back to `HOLD-PAYER-ACCT` on-ledger.
- **Cross-bank atomic swaps:** Two independent air-gapped ledgerbol instances (Bank A and Bank B) can settle an atomic swap using the same `H = SHA256(S)` with staggered expiry windows (`T_A > T_B`). When Agent B claims on Bank B by revealing `S` in Bank B's journal, Agent A reads `S` and claims on Bank A before `T_A`. Zero network connection between banks is required.
- **Swap receipt:** a swap is `FINAL` or `REFUNDED` only if the newest generation of both ledgers is verified against its manifest, the ledgers have different chain seals at the newest generation that both have, and each has exactly one hold and one hashlock of 64 lowercase hexadecimal digits with the swap ID, the hashlocks being equal.

## 6. M-of-N Post-Quantum Quorum Governance

`schedules/quorum.dat` holds `Q-HDR|MM|NN` with `1 <= M <= N` and exactly `N` rows `Q-KEY|SIGNER(12)|HEIGHT(2)|VALUE(64)`. No signer and no value may appear twice, because one operator would count as two. A file that breaks one of these rules stops the close. When it is present, privileged operator actions (`APR`, `REJ`, `FRZ`, `UFR`, `OPN`, `LIM`, `CLS`, `REV`, `ROT`) in `inbox/OPERATOR.txn` MUST be accompanied by at least `M` valid, distinct signatures of either scheme in `inbox/OPERATOR.sig` matching `N` registered operator public keys in `schedules/quorum.dat`. Fewer than `M` valid distinct signatures rejects the entire operator batch with `E041`.

### 6.1 Approval digest

An `APR` record MUST carry in `DTL-MEMO` the 64-digit hexadecimal SHA-256 of the open row in the previous generation's `pending.gNNNN` with the same `PEND-ID`, taken as raw bytes without trailing spaces and without the line end. A record that names an open item with any other memo is refused with `E034` and changes nothing.

When optional `schedules/repeat-hold.dat` specifies `REPEAT-HOLD|<K>` (`1 <= K <= 255`), the close counts candidate non-operator `XFR` payments per `(agent, DR, CR, amount)` across earlier closes of the same business date plus the current inbox file before posting. Any group whose count exceeds `K` has all of its members in the current file held together under code `H002` as a single pending row `GRP-GGGG-NNN` in `pending.gNNNN` (total group amount, `PEND-MEMO = "RPTGRP|CNT=NNNN|K=KKK|DIG=<30-hex>"`) paired with its full member list and 64-hex incremental SHA-256 digest in `master/groups.gNNNN`. One `REJ` record denies the whole group; one `APR` record with the matching `PEND-DIGEST` verifies the sealed member list and digest in `master/groups.gNNNN`, checks funds atomically for the full group total, and posts every member's legs under its original reference.

### 6.2 One payment per reference

An agent's `XFR`, `CMP`, `SPL` or `HLD` with reference `R` in generation `g` MUST be refused with `E035`, before any other check of the record, if one of these holds:
- a journal of the generations `g-30` to `g-1` has a row of this agent with reference `R` and one of the codes `XFR`, `CMP`, `SPL`, `HLD` or `APR`, or generation `g` has already posted one;
- an item or repeating group member of this agent with reference `R` waits for approval.

All legs of a `CMP` or `SPL` group in one file are one payment. References of other agents do not count, and neither do payments that were refused, denied or expired: they were never made.

This rule is not the only one about references. The reference of an `HLD` is the ID of the hold, and that of a payment that waits for approval is the ID of the item. These IDs are shared by all agents. As long as `holds` or `pending` of the previous generation lists an ID, open or not, a new one with the same ID is refused with `E021`. An agent SHOULD use references that no other agent uses, for example with its own name in front.

A close that finds one of these journals missing, not balanced or with another number of rows than its summary says MUST stop.

## 7. Conformance & Security Reason Codes (v3.0 Extensions)

| Code | Scope | Meaning |
|---|---|---|
| `E034` | Record | Approval without the digest of the held item, or with the digest of other details |
| `E035` | Record | Reference already used by this agent for a payment (section 6.2) |
| `E040` | File | Missing or invalid post-quantum signature for a registered key, or an unknown algorithm name |
| `E041` | File | Insufficient valid distinct signatures for M-of-N operator quorum |
| `E042` | Record | HTLC preimage does not match `HOLD-HASHLOCK` (`SHA256(preimage) != lock`) |
| `E043` | Record | PQ key leaf index exhausted or invalid key rotation (`ROT`) |
| `H002` | Record | Repeating payment group held for approval (same payee/amount count exceeded `K`); one pending group row `GRP-GGGG-NNN` |

## 8. History, Checkpoints and Witnesses

- **History hash.** With 64 zeros before `g0000`, each generation gives
  `H(g) = SHA256("HIST|" || H(g-1) || "|" || GEN(4) || "|" || BUS-DATE(8) || "|" || CHAIN-SEAL(64) || "|" || MANIFEST-SEAL(64))`.
  A generation without a manifest (`g0000`, or one from before manifests) has 64 zeros in place of the seal. The hash covers every artifact in every manifest, so a changed list of refusals changes it even when its manifest is sealed again. The chain seal alone covers only accounts and journal.
- **Checkpoint, version 2.** One line: `CHK-V2|GEN(4)|BUS-DATE(8)|CHAIN-SEAL(64)|HISTORY-HASH(64)`. `ledgerbol-verify --checkpoint` also accepts `CHK-V1|GEN(4)|CHAIN-SEAL(64)` from before v5.4.0 and says what it does not cover.
- **History file.** The line `HIST-V1`, then `HIST|GEN|BUS-DATE|CHAIN-SEAL|MANIFEST-SEAL` for every generation from `0000` without gaps and with dates that never go down, then `HIST-END|GEN`.
- **Operator signature.** A standard LMS envelope (section 3.4) over the 150 characters of the checkpoint and one line feed, with purpose `CHECKPOINT`, signer `OPERATOR`, and the ledger ID.
- **Witness signature.** The same with purpose `WITNESS-COSIGN` and the witness name as signer. A file holds exactly one signature.
- **Witness rule.** A witness MUST sign only if the operator signature is valid, the history file leads to the checkpoint, and the history hash at the last generation it signed is the one it signed. It MUST store the new state before it signs.
- **Witness state.** Lines `WIT-V1|NUMBER(6)|SEEN(1)|GEN(4)|HISTORY-HASH(64)|HEIGHT(2)|OPERATOR-VALUE(64)|LEDGER-ID(24)|END`, only ever added, numbered from 1 without gaps. Each line is written after an empty one. The last complete line counts. If the beginning of the next line or only an empty line follows it, the state is cut: the witness signs nothing and takes no new operator key until a person has confirmed the state, which adds a new complete line. Anything else that does not fit is refused.
- **Policy.** `W-HDR|K(2)|N(2)|MAX-AGE(4)|LEDGER-ID(24)`, then `N` rows `W-KEY|NAME(12)|HEIGHT(2)|VALUE(64)`, `1 <= K <= N <= 16`. No name and no value may appear twice. A verifier MUST fail if fewer than `K` witnesses have a valid signature that is not expired at the date of the newest generation, not older than `MAX-AGE` generations, and on this history. A valid signature on another history, or on a later generation, MUST fail the check.

## 9. Verifying a Ledger

A verifier reads only the files in `master/` and answers `PASS` or `FAIL`. It MUST answer `FAIL` if any rule below is broken, or if it cannot evaluate one, for example because a file is missing or unreadable. One change can break several rules, and a wrong column of the summary breaks the rule that compares it. The ledgers in [vectors/ledgers/](vectors/ledgers/) have the expected answer and one broken rule for each. For worked values, `valid-with-checkpoint` holds a history hash and `valid-old-merkle-format` a root of format 1.

### 9.1 Reading the files

- **Digests** are SHA-256 over the raw bytes of a file, written as 64 lowercase hexadecimal digits.
- **`g`** is the number of a generation. In file names, lines and hashed text it always has 4 digits.
- **`master.gNNNN`** has records of 115 bytes without separators. A file size that is not a multiple of 115, or zero, breaks rule 2 or 5. `S9(13)V99 COMP-3` is 8 bytes: 15 decimal digits in 15 half bytes, most significant first, then a sign half byte. `C` is positive, `D` is negative, anything else is a failure. The value counts cents. Zero with the sign `D` is a failure.
- **All other files** are lines that end with one line feed, the last line too. Spaces at the end of a line are not written, so a short line stands for one filled with spaces. A verifier accepts such spaces if they are there. Column numbers begin at 1. `journal`, `holds`, `rates`, `fees`, `standing` and `htlc` have no carriage return, no zero byte and no line of spaces only, and an empty file is allowed.
- **Files that only have a digest.** The rules look into `pending` only for the count of rule 9, and into `htlc` only for hold IDs in rule 11. `rejects`, `pq-keys`, `replay` and all other uses of `pending` and `htlc` are covered by the digest in the manifest alone.
- **Signed amounts in text** are 16 characters: `+` or `-` and 15 digits of cents. Zero has `+` in every hashed text and in `merkle.g`. A close writes no other zero either, but a verifier takes `-` before fifteen zeros as zero in a journal row and in the summary.
- **Files with one form only.** `control.dat`, `summary.g`, `merkle.g` and `manifest.g` must be, byte for byte, the lines described here, without spaces at the end, carriage returns or further lines. The simplest check is to build the text from values the verifier has computed and to compare.

| File | Columns that the rules use |
|---|---|
| `control.dat` | 1-4 generation, 5-12 business date, 13-76 digest of the master, 77-140 chain seal, 141-146 accounts, 147-152 open holds, 153-158 waiting approvals, 159-160 `OK` |
| `master.gNNNN` | bytes 1-8 account, 9-20 agent, 45 class, 46-49 tier, 50 status, 51-58 balance, 59-66 credit limit, 95-102 opening date |
| `journal.gNNNN` | 1-4 generation, 5-12 business date, 13-18 entry number, 19-30 reference, 31-33 transaction code, 34-45 agent, 46-53 account, 54-61 counter-account, 62 sign, 63-77 amount in cents, 78-81 source |
| `holds.gNNNN` | 29-43 amount in cents, 60 status (`O` is open) |
| `pending.gNNNN` | 72 status (`P` waits for approval) |
| `htlc.gNNNN` | 1-12 hold ID (followed by 64 lowercase hex digits in columns 13-76) |
| `rates.gNNNN` | 1-4 tier (`OPER`, `RSRV`, `SYST`), 5 balance side (`C` or `D`), 6-12 annual rate (7 digits, `r * 10^6`), 13-20 offset account |
| `fees.gNNNN` | 1-3 transaction code (`XFR` or `HLD`), 4-18 flat fee cents, 19-22 basis points, 23-37 minimum fee cents, 38-52 maximum fee cents, 53 split count (`1`-`3`), 54-89 three pairs of 8-digit split account and 4-digit weight |
| `standing.gNNNN` | 1-12 standing order ID, 13-20 rule (`DAILY` padded with spaces), 21-28 debit account, 29-36 credit account, 37-51 amount in cents |
| `summary.gNNNN` | one line of 400: 1-4 generation, 5-12 business date, 13 dry run, 14-73 ten counts of 6 digits (the tenth, 68-73, is the number of journal rows), 74-80 seven invariant flags, 81-96 trial balance, 97-112 escrow balance with its sign turned around, 113-128 sum of open holds, 129-144 balance of the rounding account `39990000`, 145-208 `CHAIN(g-1)`, 209-272 digest of the master, 273-336 digest of the journal, 337-400 `CHAIN(g)` |
| `merkle.gNNNN` | one line of 103: `MST-RTV2\|` or `MST-ROOT\|`, generation, `\|`, depth (2 digits), `\|`, number of accounts (4 digits), `\|`, sum (16, always `+000000000000000`), `\|`, root |

The first nine counts in the summary must be digits (rule 3), but no rule compares them with anything. Dates are 8 digits and are not looked up in a calendar.

### 9.2 Rules

`CHAIN(g)` is the chain seal of generation `g`. `DATE` is the business date in `summary.g`.

1. **Control.** `control.dat` is one line of 160 characters with digits in the generation, the date and the three counts, and `OK` at the end. Its generation is the tip `G`.
2. **Opening generation.** `master.g0000` has 1 to 256 records with digits as account, strictly ascending, and its balances add up to zero. The business date of `g0000` is the opening date of the first record, 8 digits. `CHAIN(0)` is `SHA256("GENESIS|0000|" || OPENING-DATE || "|" || MASTER-DIGEST)`. There is no `summary.g0000`: the seal is in `control.dat` while `G` is 0, and after that in `summary.g0001` and `manifest.g0001`.

   Rules 3 to 8 hold for every generation `g` from 1 to `G`.
3. **Files and summary.** `master.g`, `journal.g`, `holds.g` and `summary.g` exist. `summary.g` has its fixed form, with the generation `g`, `N` as dry run, seven times `Y` and a trial balance of zero. `DATE` is 8 digits and not before the date of `g-1`.
4. **Journal.** Every row has the generation `g` and the business date `DATE`, digits in the entry number, the account and the amount, and `+` or `-` as its sign. Rows are strictly ascending by account and then entry number. Gaps in the entry numbers are not a failure. The number of rows is the tenth count in the summary. All amounts with their signs add up to zero.
5. **Balances.** For every account, the balance in `master.g-1` plus its journal rows gives the balance in `master.g`. An account that was not there before begins at zero, and none disappears. Every account in the journal is in `master.g`. Records have digits as account and are strictly ascending by account, at most 256, and all balances add up to zero. The balance of account `39990000`, or zero if there is no such account, is the one in the summary.
6. **Escrow.** The balance of account `29000000` with its sign turned around, or zero if there is no such account, is the sum of all open holds in `holds.g`. Both are the values in the summary.
7. **Chain seal.** `CHAIN(g)` is `SHA256(CHAIN(g-1) || "|" || g || "|" || DATE || "|" || MASTER-DIGEST || "|" || JOURNAL-DIGEST)`. The summary has this seal, `CHAIN(g-1)` and both digests.
8. **Merkle root and manifest.**
   - `merkle.g` has its fixed form with the root, depth and number of accounts that section 4 gives for `master.g`. Format 1 (`MST-ROOT`) differs only in its inner nodes and is allowed only if no earlier generation had format 2.
   - `manifest.g` has version 1, version 2, version 3, or version 4:
     - **Version 1 (17 lines):** `MF-VER|1`, `MF-LEDGER|LEDGERBOL-SYNTHETIC-V3`, `MF-GEN|g`, `MF-DATE|DATE`, `MF-PARENT|CHAIN(g-1)`, ten lines `MF-SHA|NAME|DIGEST`, `MF-CHAIN|CHAIN(g)` and `MF-SEAL|SEAL`. The names are, in this order, `MASTER`, `JOURNAL`, `HOLDS`, `PENDING`, `REJECTS`, `HTLC`, `MERKLE`, `PQKEYS`, `REPLAY`, `SUMMARY`, for the files `master`, `journal`, `holds`, `pending`, `rejects`, `htlc`, `merkle`, `pq-keys`, `replay` and `summary` of `g`. Each file exists and has this digest. The seal is `SHA256("MF-V1|LEDGERBOL-SYNTHETIC-V3|" || g || "|" || DATE || "|" || CHAIN(g-1) || "|" || DIGEST-1 || "|" || ... || DIGEST-10 || "|" || CHAIN(g))`.
     - **Version 2 (20 lines):** `MF-VER|2`, the same header lines, the same ten `MF-SHA` lines followed by three more in this order: `RATES`, `FEES`, `STANDING` for `rates.g`, `fees.g` and `standing.g`, then `MF-CHAIN|CHAIN(g)` and `MF-SEAL|SEAL`. Each of the thirteen files exists and has its digest. The seal is `SHA256("MF-V2|LEDGERBOL-SYNTHETIC-V3|" || g || "|" || DATE || "|" || CHAIN(g-1) || "|" || DIGEST-1 || "|" || ... || DIGEST-13 || "|" || CHAIN(g))`.
     - **Version 3 (22 lines, emitted when `schedules/repeat-hold.dat` is active or a prior generation used version 3):** `MF-VER|3`, the same header and thirteen `MF-SHA` lines followed by `REPEAT` and `GROUPS` for `repeat.g` and `groups.g`, then `MF-CHAIN|CHAIN(g)` and `MF-SEAL|SEAL`. Each of the fifteen files exists and has its digest. The seal is `SHA256("MF-V3|LEDGERBOL-SYNTHETIC-V3|" || g || "|" || DATE || "|" || CHAIN(g-1) || "|" || DIGEST-1 || "|" || ... || DIGEST-15 || "|" || CHAIN(g))`.
     - **Version 4 (23 lines, emitted when `--seal-inputs` is passed, `schedules/seal-inputs.dat` contains `SEAL-INPUTS|1`, or a prior generation used version 4):** `MF-VER|4`, the same header and fifteen `MF-SHA` lines followed by `INBOX` for `inbox.g`, then `MF-CHAIN|CHAIN(g)` and `MF-SEAL|SEAL`. Each of the sixteen files exists and has its digest. The seal is `SHA256("MF-V4|LEDGERBOL-SYNTHETIC-V3|" || g || "|" || DATE || "|" || CHAIN(g-1) || "|" || DIGEST-1 || "|" || ... || DIGEST-16 || "|" || CHAIN(g))`.
   - A generation without `merkle.g` or without `manifest.g` is allowed only if no earlier generation had that file. Manifest versions are monotonic (`1 <= 2 <= 3 <= 4`); stepping back to a lower version is a verification failure. The verifier SHOULD name the generations without a manifest. A generation with a manifest has a `merkle.g`, because the manifest lists it.
9. **Tip.** The master digest, the chain seal and the business date of `G` are those in `control.dat`. If `G` is greater than 0, so are the numbers of accounts and open holds, and if `G` has a manifest, the number of waiting approvals (`P`).
10. **Checkpoint.** With a checkpoint from outside (section 8) for generation `c`: it is exactly one well-formed line, with or without the line feed at its end, `c` is not greater than `G`, and the chain seal of `c`, for version 2 also the date and the history hash, are the same.
11. **Sealed schedules.** For every generation `g` whose manifest is version 2, the journal MUST match the sealed snapshots `rates.g`, `fees.g` and `standing.g` of that same generation (so legitimate schedule edits between nights pass because each night is checked against its own snapshot; a period-end close writes empty schedule snapshots):
   - **Schedule syntax.** `rates.g` (0 to 32 rows), `fees.g` (0 to 16 rows) and `standing.g` (0 to 64 rows) have valid lines (no carriage return, zero byte, blank line or comment), valid field domains, accounts that exist in `master.g` and are not `29000000`, and for every fee row `1 <= split_count <= 3` with a positive weight sum. Every account in `master.g` has numeric class and valid packed-decimal credit limit.
   - **Standing orders.** Start each account in `master.g` from its balance in `master.g-1` (0 for accounts opened in `g`) plus all `journal.g` legs except `source = STND`, `source = INTR`, and `(source = ESCR and code = EXP)`. Process `standing.g` in row order: for each row with `rule = DAILY`, `amount > 0`, both `DR` and `CR` having status `A` in `master.g`, and (if `class(DR) = 2`) `bal(DR) + amount <= credit_limit(DR)` (treating packed-decimal overflow as exceeding the limit), expect two legs `(REF = id, CODE = STD, AGENT = SYSTEM, ACCT = DR, COUNTER = CR, SIGN = +, AMT = amount)` and `(REF = id, CODE = STD, AGENT = SYSTEM, ACCT = CR, COUNTER = DR, SIGN = -, AMT = amount)`, and update `bal(DR) += amount`, `bal(CR) -= amount`. Every `journal.g` row with `source = STND` or `code = STD` MUST have both `source = STND` and `code = STD`, and the multiset of actual standing-order legs MUST match the expected legs 1-to-1.
   - **Fees.** Every `journal.g` row with `source = FEE ` or `code = FEE` MUST have both `source = FEE ` and `code = FEE`. Every fee debit leg (`+`) on account `DR` at entry number `s + 2` MUST match an immediately preceding `XFR` (`source = INBX`) or `HLD` (`source = ESCR`, whose `REF` is not in `htlc.g`) debit leg (`+`) on the same account `DR` at entry number `s`, with the same `REF` and `AGENT` (`AGENT != OPERATOR`), at most one fee debit leg per such transaction. Using the first row in `fees.g` matching that transaction code, compute `F` per [docs/math.md](docs/math.md) section 4.1 (`F > 0`), verify the debit leg has `amount = F` and `counter = split_acct[1]`, and split `F` per section 4.2 into `share[1..k]`. For each `m` in `1..k` with `share[m] > 0`, expect a fee credit leg (`-`) with consecutive entry number `s + 2 + j`, `ACCT = split_acct[m]`, `COUNTER = DR`, `REF`, `AGENT`, and `AMT = share[m]`. All actual fee credit legs in `journal.g` MUST match the expected fee credit legs 1-to-1.
   - **Interest.** Start each account in `master.g` from its balance in `master.g-1` (0 for accounts opened in `g`) plus all `journal.g` legs except `source = INTR`. Process `master.g` in ascending account order: for each account with status `A` or `F` and nonzero balance `B`, find the first row in `rates.g` matching `tier` and side (`C` if `B < 0`, `D` if `B > 0`), and compute daily interest `I` (`d = 1`) per [docs/math.md](docs/math.md) section 3. If `I < 0` (`A = -I`), expect `(REF = INT-ACCRUAL, CODE = INT, AGENT = SYSTEM, ACCT = offset, COUNTER = acct, SIGN = +, AMT = A)` and `(ACCT = acct, COUNTER = offset, SIGN = -, AMT = A)` and update `bal(offset) += A`, `bal(acct) -= A`. If `I > 0`, expect `(ACCT = acct, COUNTER = offset, SIGN = +, AMT = I)` and `(ACCT = offset, COUNTER = acct, SIGN = -, AMT = I)` and update `bal(acct) += I`, `bal(offset) -= I`. Every `journal.g` row with `source = INTR` or `code = INT` MUST have both `source = INTR` and `code = INT`, and the multiset of actual interest legs MUST match the expected legs 1-to-1.

### 9.3 What `PASS` does not say

- **Limits, inbox exemptions and pre-v2 schedules.** Per-account caps and inbox fee-exemption flags (`FEE-CODE = NONE`) are not sealed in `master/`. With manifest version 2, a wrong interest amount, wrong posted fee or left-out standing order fails without a checkpoint; in older manifest version 1 ledgers, rates, fees and standing orders were not sealed and a wrong interest amount posted to both sides passes.
- **Journal metadata on non-scheduled entries.** Under manifest version 2, rule 11 binds reference, transaction code, agent, counter-account, source and fee entry sequence on `STND`, `INTR`, `FEE` and fee-bearing `XFR`/`HLD` debit legs. On all other journal rows (`XFR` without fee, credit legs of `XFR`/`HLD`, `CMP`, `SPL`, `CAP`, `REL`, `OPN`, `CLS`, `REV`, `APR`), on `memo` in every row, and on non-decreasing `entry_seq` gaps in non-fee rows, a writer who seals the ledger again can change who paid whom, under which reference, code, agent, source or memo and still `PASS`. Even a leg-pairing rule would pass if both legs are edited together.
- **Unchecked metadata and non-binding parameters.** Columns outside section 9.1 (account name, per-account daily/txn/HITL limits, last sequence, last post date, post count, non-first or post-genesis open date, hold IDs/parties/dates/memos and non-open hold amounts or non-open status changes, schedule descriptions/memos and unused fee split slots, and the first nine summary counts while they remain digits, plus `-0` on zero summary amounts) pass when sealed again. So do `master` agent IDs (bound only by the recomputable Merkle root), syntactically valid changes to `master` class/tier/status/credit limit that do not alter rule 11 outcomes, unused schedule rows, and rate, fee or split-weight changes absorbed by integer-cent rounding or non-binding `[min, max]` clamps.
- **Digest-only sidecars.** `rejects`, `pq-keys`, `replay`, non-tip `pending`, non-status columns of tip `pending`, `htlc` hashlocks, and `htlc` hold IDs that do not collide with a fee-bearing `HLD` are covered by their manifest digest alone, so resealed edits pass without a checkpoint or witness.
- **Schedule authorization.** A writer who controls every file can change a sealed schedule between nights and seal matching entries. External comparison or a checkpoint/witness shows which schedule was committed.
- **Evidence may have been removed.** A ledger from before v4.0.0 has no manifests, and one whose manifests and Merkle roots were all deleted looks the same. Approvals, refusals and keys are then not proved.
- **The ledger may have been longer.** A control file that was set back to an earlier generation passes. Files of a later generation are not judged, because an interrupted close leaves some. The verifier SHOULD name them.
- **It may be another ledger.** Whoever can write every file can write a whole new one.

Only a checkpoint or a witness from before the change finds these. The measured field-forgery map from `tools/forge.sh` is published in [vectors/ledgers/README.md](vectors/ledgers/README.md).

### 9.4 Incremental verifier verdict (`--verdict`)

A verifier that checks the same ledger night after night MAY keep a local verdict file of its own (`ledgerbol-verify --verdict <file>`) so that verifying one additional night replays only the new generations instead of re-hashing history from `g0000`.

- **Format.** Exactly two lines ending with line feeds (378 bytes total), fixed width:
  - Line 1 (303 characters): `VERDICT-V1|GEN(4)|DATE(8)|CHAIN(64)|HIST(64)|MASTER(64)|SEAL(64)|FLAGS(4)|NOMANIF(4)|VER(8)`. `SEAL` is the manifest self-seal at `GEN` (64 zeros if `GEN` had no manifest). `FLAGS` holds four one-way digits in order: `MANIF-SEEN` (`0`/`1`), `MERK-SEEN` (`0`/`1`), `MST-V2-SEEN` (`0`/`1`), and `MF-VER-SEEN` (`0` = pre-v2, `1` = `MF-VER|2`, `2` = `MF-VER|3`, `3` = `MF-VER|4`). `NOMANIF` is the highest generation without a manifest (`0000` if none). `VER` is the 8-character verifier version (for example `05.06.00`).
  - Line 2 (73 characters): `VRD-SEAL|<64-hex>`, where the seal is `SHA256("VRD-SEAL|" || Line1)`.
- **Trust boundary and refusal rules.** A verdict file belongs strictly to the verifier that wrote it; a local edit by another party is a local trust failure, not a ledger property. On startup, the verifier authenticates the exact 378-byte file against `VRD-SEAL` and refuses any malformed or hand-edited file without overwriting it. When `VER` differs from the running verifier version, the old verdict MUST NOT skip any generation; the verifier falls back to a full replay from `g0000` while still checking fork and rollback against the old verdict's anchor.
- **Resume checks.** When resuming at `k = GEN`:
  - `control.dat` tip `G < k` MUST fail as a rollback.
  - `master.g<k>` MUST match `MASTER` by SHA-256 and pass record/size/trial-balance checks; `summary.g<k>` MUST match `GEN`, `DATE`, `MASTER` and `CHAIN`; `manifest.g<k>` MUST match `SEAL`, `MF-VER` monotonicity and canonical form (or be absent when `MANIF-SEEN = 0`). Any disagreement fails as a fork/rewrite.
  - Generations `k+1..G` are replayed with full rules 3 to 11. The updated verdict is written ONLY on `PASS`.
- **Honest scope.** Resuming from a verdict detects any rollback and any resealed rewrite of an earlier night (because `CHAIN`, `MASTER`, `SEAL` or `HIST` at `k` no longer match). An unresealed single-byte corruption of an artifact older than `k` is not re-hashed in verdict mode and is caught only by a full replay; the verifier MUST state this in its output whenever it resumes from a verdict.

### 9.5 Sealed agent inputs (`MF-VER|4`) and independent decision replay (`--decisions`)

An operator MAY opt in to sealing every present agent inbox file into `master/inbox.gNNNN` by passing `--seal-inputs` to `ledgerbol-batch` or creating `schedules/seal-inputs.dat` with `SEAL-INPUTS|1`. Once a ledger enters `MF-VER|4`, every subsequent `ledgerbol-batch` and `ledgerbol-close` generation continues emitting `MF-VER|4` (`1 <= 2 <= 3 <= 4` monotonic).

- **Bundle format (`master/inbox.gNNNN`).** Pure printable ASCII, `LINE SEQUENTIAL`:
  - Header: `INBOX-V1|GEN=NNNN|DATE=YYYYMMDD|FILES=CCCC` for nightly closes, or `INBOX-V1|GEN=NNNN|DATE=YYYYMMDD|FILES=0000|MODE=CLOSE` for period-end closes (`ledgerbol-close`).
  - Optional opening post-quantum configuration sections (present on nightly closes only when the corresponding file existed in `schedules/`, emitted before any `INBOX-FILE|` in strict canonical order `PQ-KEYS`, `QUORUM`, `PQ-POLICY`, `REVOKED`):
    - `INBOX-CFG|<KIND-12>|<SHA256-64>` (87 characters; `<KIND-12>` is space-padded to 12 bytes).
    - Payload records using the same lossless encoding with tags `C|<RAW-LINE>|` and `Z|<LEN-4>|<HEX>`.
    - `INBOX-CFG-END|<KIND-12>|<RECS-6>` (33 characters).
  - For each present agent in canonical registered-agent order (`OPERATOR` first, then distinct non-`SYSTEM` agents in ascending first-account order):
    - `INBOX-FILE|<AGENT-12>|<TXN-SHA256-64>|<HAS-SIG-1>|<SIG-SHA256-64>` (155 characters; `SIG-SHA256` is 64 zeros when `HAS-SIG = 0`).
    - Payload records for `inbox/<agent>.txn`: printable ASCII LF-terminated lines up to 200 bytes are stored verbatim as `T|<RAW-LINE>|` (the trailing `|` preserves trailing spaces); lines containing control characters, exceeding 200 bytes, or lacking a trailing LF are stored losslessly in 1-to-64-byte lowercase hex chunks as `X|<LEN-4>|<HEX>`. Optional `inbox/<agent>.sig` bytes follow the same encoding using `S|<RAW-LINE>|` and `Y|<LEN-4>|<HEX>`.
    - `INBOX-FILE-END|<AGENT-12>|<TXN-RECS-6>|<SIG-RECS-6>` (41 characters).
  - Trailer: `INBOX-END|<FILES-4>` (14 characters), followed immediately by EOF.
- **Decision replay (`ledgerbol-verify --decisions`).** For every generation `1..G`, the verifier MUST refuse any pre-v4 generation fail-closed, then invoke the independent pure-COBOL decision model (`src/lib/decide-gen.cob`) using ONLY sealed `master/` artifacts (`master.g<g-1>`, `holds.g<g-1>`, `htlc.g<g-1>`, `pending.g<g-1>`, `groups.g<g-1>`, `replay.g<g-1>`, `pq-keys.g<g-1>` for period-end closes, prior journals for `E035` and same-day daily velocity/repeat counts, `rates.g<g>`, `fees.g<g>`, `standing.g<g>`, `repeat.g<g>`, and `inbox.g<g>`). It recomputes streaming SHA-256 (plus SHA-512 and SHA3-512 when a `.sig` is present) over every bundled config, `.txn`, and `.sig` file, verifies canonical order and bundle framing, re-decides every PQ signature/quorum/policy/revocation check, repeating-group hold, transaction, key rotation (`ROT`), standing order, expiry, interest accrual, or period-end close, and asserts exact agreement with `master.g<g>`, `holds.g<g>`, `pending.g<g>`, `groups.g<g>`, `pq-keys.g<g>`, `rejects.g<g>`, `journal.g<g>`, and `summary.g<g>`. When combined with `--verdict`, `--decisions` replays every generation from genesis rather than skipping earlier nights.
- **Honest scope.** `--decisions` independently recomputes all 34 of 34 `E0xx` refusal codes plus both `H001` and `H002` hold codes (including `L-LMS-SHA256`, RFC 8554 `LMS_SHA256_M32_H5`/`_H10`, M-of-N operator quorums `E041`, `POLICY|STRICT` dual-family v2 envelopes `E046`/`E047`, principal/root revocations `E045`, key rotations `ROT`/`E043`, repeating-group holds `H002` and atomic group `APR`/`REJ`, real SHA-256 HTLC preimages `E042`, real `PEND-DIGEST` approvals `E034`, real SHA-256 replay/conflict detection `E003`/`E044`, 30-generation `E035`, and same-day daily caps `E015`), catching resealed decision forgeries without a checkpoint. Sealed inputs remain synthetic data inside `master/inbox.gNNNN`, and an author who controls every file can still fabricate new unsigned inbox files unless PQ signatures or external checkpoints/witnesses bind them; an independent verifier outside this repository (#18) remains the stronger check against shared-specification misreadings.
