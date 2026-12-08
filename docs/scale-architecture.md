# Scaling Architecture: From Single PC to Massive Federated Clearinghouses

This document explains how ledgerbol runs comfortably on a single consumer PC while scaling horizontally to very high throughput and high-latency (inter-regional or delay-tolerant orbital/space-link) topologies without breaking determinism, exact packed-decimal arithmetic, or air-gapped verifiability.

## 1. Design Principle: Small Deterministic Shards Beat Giant Shared-State Monoliths

Traditional payment cores scale vertically until lock contention, global consensus latency, or floating-point drift forces compromises. ledgerbol takes the opposite approach:

- **Every shard is a tiny, self-contained, single-writer COBOL clearinghouse** (`< 20 MB` RSS, bounded `256`-account master, `O(log N)` binary-search lookup, `0.00` trial balance proven every generation).
- **Zero shared mutable state between shards.** Two shards never share a lock, never share a database, and never require synchronous global consensus to close their books.
- **Per-unit conservation:** Distinct synthetic units (e.g., `SYN-USD`, `SYN-JOULE`, `SYN-COMPUTE`) live on separate ledgers and are never netted against each other.

## 2. Tier 1: Single PC / Developer Workstation

On a single laptop or desktop running native local storage (Linux ext4 / NVMe):

- **Footprint:** All binaries compile cleanly with GnuCOBOL 3.2 in ~35 seconds; each batch close uses single-digit megabytes of RAM and zero background daemons.
- **Measured speed (`./build.sh bench`):**
  - 200-txn close (424 double-entry legs + Merkle Sum Root + 10-artifact manifest): **`105 ms`** (`1,902 txns/s`), replay verify **`82 ms`**.
  - 1,000-txn multi-agent close (2,024 legs): **`323 ms`** (`3,100 txns/s`), replay verify **`231 ms`**.
  - Full `L-LMS-SHA256` PQ keygen + sign + 7 verify/tamper checks: **`649 ms`**.
- **Operational ergonomics:** Operators can inspect closes through the read-only `ledgerbol status --json` CLI, the 3270-style phosphor workbench (`ledgerbol-inquiry`), or a local principal-scoped MCP server (`ledgerbol-mcp`).

## 3. Tier 2: Multi-Core Server (Shared-Nothing Parallel Shards)

Because each shard owns its own directory (`shard-k/inbox/`, `shard-k/master/`, `shard-k/schedules/`, `shard-k/reports/`), throughput scales linearly across CPU cores and NVMe namespaces with **zero inter-shard lock contention**:

- **Measured on 8 parallel shards (`./build.sh bench`):**
  - **8,000 verified posted transactions** (`16,192` double-entry legs, 8 independent Maxwell Merkle Sum Trees, 8 self-sealing 10-artifact manifests) closed in **`0.452 s` wall time** (**`17,695 txns/sec`**, **`35,389 legs/sec`**).
  - Independent genesis-to-tip replay across all 8 shards completed in **`0.267 s`** (**`29,984 txns/sec` replayed**).
- **Extrapolation rule (honest scaling math):** Because shards share zero locks and zero memory, a 64-core server running 64 independent NVMe-backed shards with the same COBOL binaries executes 64 independent closes concurrently. Adding more shards requires zero changes to the COBOL accounting kernel.

## 4. Tier 3: Planetary & Delay-Tolerant / Orbital Federated Clearing

At continental, inter-organizational, or high-latency orbital/deep-space scales (minutes to hours of light-time delay), synchronous two-phase commit across nodes is physically impossible. ledgerbol handles cross-shard settlement asynchronously:

```mermaid
flowchart LR
    S1["Shard A (SYN-USD, Local Close)"] -->|"HTLC Lock H(s), Expiry T+5"| R["Offline Reconciler (ledgerbol-reconcile)"]
    S2["Shard B (SYN-JOULE, Local Close)"] -->|"HTLC Lock H(s), Expiry T+3"| R
    R -->|"Both Captured + TB=0.00"| F["FINAL Dual Receipt"]
    R -->|"Both Expired / Released"| RF["REFUNDED Dual Receipt"]
    R -->|"Asymmetric / In-Flight"| U["UNRESOLVED (rc=3, Never Auto-Credit)"]
    S1 -->|"MST Root + Manifest Seal"| W["External Checkpoint Witness (--checkpoint)"]
    S2 -->|"MST Root + Manifest Seal"| W
```

1. **Local autonomy under partition:** Each shard closes its local generation on schedule using signed offline inboxes (`SIG-VER|2`, triple-hash `SHA-256` + `SHA-512` + `SHA3-512`), even during prolonged link blackouts.
2. **Staggered-timeout HTLC atomic swaps:** Cross-shard or cross-unit exchanges lock funds on Shard A (longer timelock `T_A`) and Shard B (shorter timelock `T_B < T_A`) under the same SHA-256 hashlock `H(s)`. Either preimage `s` settles both legs (`FINAL`), or timeout expiry automatically refunds both legs (`REFUNDED`). Asymmetric mid-flight states strictly return `UNRESOLVED` (`rc=3`), never silently crediting an unverified leg.
3. **Hierarchical solvency rollup:** Each shard publishes a compact 1-line Maxwell Merkle Sum Root (`master/merkle.gNNNN`) proving that all accounts inside the shard sum to exactly `+0.00`. A higher-tier auditor or federation aggregator can verify global solvency by checking each shard's `MST-ROOT` and external `--checkpoint` anchor without needing to see individual agent balances inside other shards.
4. **Outer transport security:** Whenever signed `.txn`/`.sig` envelopes, HTLC receipts, or checkpoint anchors traverse a network between air-gapped enclaves, stage them over **TLS 1.3 (RFC 8446)** with **PQ hybrid key exchange** (`X25519MLKEM768` / CNSA 2.0 `ML-KEM-1024`) and mTLS, as specified in [docs/pq-profile.md](pq-profile.md).

## 5. Honest Limits & Future Vertical Scaling Path

If a single shard ever needs more than 256 accounts or 256 details per agent inbox (rather than sharding across multiple 256-account instances), the clean pure-COBOL path is:

1. **Streaming sequential master merge:** Replace the in-memory 256-account `WS-ACCT-TBL` in `ledgerbol-batch.cob` with classic mainframe sorted-transaction vs. sorted-master sequential tape merge (constant `O(1)` memory for millions of accounts).
2. **Hierarchical Merkle paging:** Compute Maxwell Merkle Sum subtrees per 256-account page and fold page roots into a top-level root.
3. **Batch signature verification sharding:** Partition agent `.sig` verifications across worker processes before the deterministic single-writer posting step.
