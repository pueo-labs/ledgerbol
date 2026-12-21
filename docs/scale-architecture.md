# Scaling Architecture: What Is Measured, What Is Not

ledgerbol scales by running more small ledgers, not by making one ledger bigger. This page separates three things that are easy to mix up:

| Claim | Status |
|---|---|
| Independent local closes run side by side on one host, at 1, 2, 4 and 8 workers | **Measured** ([benchmarks.md](benchmarks.md)) |
| More than 8 workers, more than one host, other storage | **Not measured.** No number is given |
| Two ledgers settle a swap after a delay, offline | **Tested separately** for correctness in Wave 19 (`ledgerbol-reconcile`), not timed together with the closes |

The parallel closes share nothing and exchange nothing. Their combined rate is not a cross-ledger settlement rate.

## 1. Small deterministic shards

- Each shard is a single-writer ledger in its own directory (`inbox/`, `master/`, `schedules/`, `reports/`), with at most 256 accounts.
- Shards share no lock, no database and no clock. They do share the host: CPU, memory bandwidth, page cache and storage.
- Distinct synthetic units (for example `SYN-USD` and `SYN-JOULE`) live on separate ledgers and are never netted against each other.

## 2. One host, several workers

Measured on one 32-thread host with 1,000 posts per ledger ([benchmarks.md](benchmarks.md), section 3):

- **Same work per worker:** eight workers finish in 1.8 times the time of one, not in the same time.
- **Same total work:** eight ledgers finish 4.4 times sooner with eight at once than one after another, not 8 times.

So adding workers helps and is not linear. Results at higher worker counts cannot be read off these numbers.

## 3. Delay-tolerant settlement between ledgers

When ledgers cannot reach each other in time for a shared commit, they settle asynchronously:

```mermaid
flowchart LR
    S1["Ledger A (SYN-USD, local close)"] -->|"HTLC lock H(s), expiry T+5"| R["Offline reconciler"]
    S2["Ledger B (SYN-JOULE, local close)"] -->|"HTLC lock H(s), expiry T+3"| R
    R -->|"Both captured, both 0.00"| F["FINAL"]
    R -->|"Both expired or released"| RF["REFUNDED"]
    R -->|"Anything else"| U["UNRESOLVED (rc=3)"]
```

1. **Local closes continue under partition.** Each ledger closes on its own schedule from offline inboxes.
2. **Staggered timeouts.** Ledger A locks for longer than ledger B under the same hashlock. The preimage settles both legs, or expiry refunds both. A state in between is reported as `UNRESOLVED` and never credited.
3. **Checkpoints are compared, not trusted.** Each ledger can hand out its checkpoint. A holder can later detect a rewritten history with `ledgerbol-verify --checkpoint`.
4. **Transport is out of scope.** If files cross a network, protect them there; see [pq-profile.md](pq-profile.md).

## 4. Balanced is not funded

A `0.00` root per ledger says that ledger's books add up. Adding roots or checkpoints together does not show that anyone could pay.

| Synthetic ledger | Reserves | Loans | Deposits | Equity | Immediate payment of 20 from reserves |
|---|---:|---:|---:|---:|---|
| A | 100 | 0 | 90 | 10 | Can pay |
| B | 0 | 100 | 90 | 10 | Cannot pay |

Both balance and both have equity of 10. With no credit and no netting, only A can make the payment. B's shortfall is a funding problem. By itself it does not make B insolvent: its assets still exceed what it owes. The [money lab](money-lab.md) runs the same distinction as an experiment.

Local roots also cannot show that assets exist, that every liability was entered, or that funds were available at the moment of settlement.

## 5. Limits and a larger single ledger

Hard caps are listed in [benchmarks.md](benchmarks.md). To lift the 256-account cap inside one ledger, the candidate designs are a sequential old-master and new-master merge in place of the in-memory table, and Merkle subtrees per page of accounts. Neither is built or measured.

Full replay grows with history. For a ledger that closes every night, that cost overtakes the cost of the close itself long before a single night becomes large; the growth table in [benchmarks.md](benchmarks.md) shows where. A held checkpoint proves that history was not swapped. It does not shorten the replay.
