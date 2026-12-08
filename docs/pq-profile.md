# Post-Quantum Verification, Beyond-CNSA Hardening & 5-Stage Security Profile

This document defines the honest cryptographic boundaries of ledgerbol's post-quantum profile (Issue #2), its hardened `POLICY|STRICT` configuration, and how security is enforced across every operational stage from outer transport to offline archival verification. See [DISCLAIMER.md](../DISCLAIMER.md).

## 1. Threat Model & Why Hash-Only + Dual-Family Hashing

In late 2026, coordinated advisories from NSA, CISA, and allied agencies accelerated CNSA 2.0 migration timelines as AI-assisted cryptanalysis shortened discovery horizons and theoretical quantum algorithms targeting even structured lattice schemes (ML-KEM / ML-DSA) were published.

ledgerbol takes the most conservative cryptographic posture available in 100% pure ISO COBOL:

- **Zero classical asymmetric cryptography:** No RSA, no ECC, no Diffie-Hellman.
- **Zero structured lattice assumptions:** No ML-KEM or ML-DSA inside the ledger core.
- **Pure hash-based signatures (`L-LMS-SHA256`):** Modeled on NIST SP 800-208 / RFC 8554 stateful Merkle hash-based signatures (`w=4`, 133 Winternitz chains, `h=1..10`) using custom ASCII domain separators ([SPEC.md](../SPEC.md) section 3). Security reduces solely to hash collision and second-preimage resistance.
- **Dual independent 512-bit NIST hash families:**
  - `src/lib/sha256.cob`: FIPS 180-4 SHA-256 (Merkle-Damgard ARX, 128-bit quantum Grover preimage margin).
  - `src/lib/sha512.cob`: FIPS 180-4 SHA-512 (Merkle-Damgard 64-bit ARX, CNSA 2.0 256-bit quantum Grover preimage margin).
  - `src/lib/sha3-512.cob`: FIPS 202 SHA3-512 (Keccak-f[1600] sponge construction, completely independent mathematical family from SHA-2, 256-bit quantum Grover preimage margin).
  - All three primitives are implemented in 100% pure ISO COBOL with zero C calls and verified against official NIST test vectors (`test-sha256`, `test-sha512`, `test-sha3-512`).
- **Honest scope boundary:** `L-LMS-SHA256` is a research signature profile, **not** wire-interoperable RFC 8554 LMS, **not** FIPS 140-3 validated, and **not** constant-time / side-channel hardened.

## 2. End-to-End 5-Stage Security Architecture (TLS 1.3 Outer Wire + Pure-COBOL Core)

Per repository policy (`AGENTS.md`), ledgerbol itself is strictly **air-gapped with zero TCP sockets and zero HTTP code** inside COBOL. Security is enforced across all five lifecycle stages so that even a compromise of the outer network wire cannot forge ledger state:

| Stage | Boundary | Required Controls | Implementation |
|---|---|---|---|
| **Stage 0: Outer Transit (Outside Air-Gap)** | Moving signed `.txn` / `.sig` / snapshot bundles across networks between staging hosts | **TLS 1.3 (RFC 8446)** with **PQ hybrid key exchange** (`X25519MLKEM768` or CNSA 2.0 `ML-KEM-1024`), **mTLS** client/server authentication, AEAD ciphers (`AES-256-GCM` / `ChaCha20-Poly1305`), and zero TLS 1.2 fallback | Outer OS/proxy transport outside the air-gap; COBOL core never opens a socket |
| **Stage 1: Offline Key Custody** | Seed storage and one-time leaf allocation | Isolated seed file (zero argv secret exposure); durable `PQ-STATE-V1` monotonic leaf counter persisted on disk BEFORE signature emission; fail-closed refusal (`rc=3`) on leaf exhaustion or height mismatch | `ledgerbol-pq KEYGEN-SAFE` / `SIGN-SAFE` |
| **Stage 2: Inbox Ingestion & Quorum** | Authorizing agent and operator batches | `POLICY|STRICT`, `REQUIRE-V2|Y`, `REQUIRE-DUAL-HASH|Y` / `REQUIRE-TRIPLE-HASH|Y`; `SIG-VER|2` envelopes bind `LEDGER-ID`, `PURPOSE`, `EXPIRY`, `SHA-256`, `SHA-512`, and `SHA3-512` (379-byte domain-separated `PQ-V2|` payload); M-of-N PQ operator quorum; explicit principal & root revocation | `ledgerbol-batch`, `schedules/pq-policy.dat`, `schedules/revoked.dat`, `schedules/quorum.dat` |
| **Stage 3: Nightly Batch & Close** | Authoritative state transition | Single-writer `master/batch.lock` (released cleanly on pre-commit abort); 7 double-entry/escrow/control invariants; Maxwell Signed-Balance Merkle Sum Root (`MST-SHA256`); self-sealing 10-artifact `master/manifest.gNNNN` written before atomic `control.dat` cutover | `ledgerbol-batch`, `ledgerbol-close` |
| **Stage 4: Audit, Archival & Read-Only AI Access** | Independent replay and agent inspection | Genesis-to-tip replay (`g0000..gNNNN`) with external rollback/fork checkpoint anchoring (`--checkpoint`); immutable per-generation key snapshots (`master/pq-keys.gNNNN`); read-only principal-scoped MCP 2026-07-28 stdio server (`SCOPE_DENIED` fail-closed) | `ledgerbol-verify`, `ledgerbol-mcp`, `ledgerbol` |

## 3. Hardened `POLICY|STRICT` Enforcement Matrix (`schedules/pq-policy.dat`)

When `schedules/pq-policy.dat` sets `POLICY|STRICT`, `REQUIRE-V2|Y`, `REQUIRE-TRIPLE-HASH|Y` (or `REQUIRE-DUAL-HASH|Y`), and `LEDGER-ID|<id>`, `ledgerbol-batch` enforces fail-closed controls across both single-agent inboxes and M-of-N operator quorums:

| Attack / Threat | Hardened Control | Reason Code |
|---|---|---|
| Unsigned or unregistered principal | Fail-closed rejection under `POLICY|STRICT` | `E047` |
| Algorithm / envelope downgrade (`v1` instead of `v2`) | `REQUIRE-V2|Y` rejects `SIG-VER < 2` for agents and quorum signers | `E047` / `E041` |
| Cross-ledger signature replay | `SIG-META` `LEDGER-ID` bound into 379-byte `PQ-V2|` digest | `E046` |
| Cross-purpose replay (e.g., quorum sig replayed as inbox) | `SIG-META` `PURPOSE` bound into signed digest | `E046` |
| Stale / expired signature envelope | `EXPIRY < WS-BUS-DATE` rejected | `E046` |
| SHA-256 / SHA-512 weakness or tamper | Recomputes FIPS 180-4 `SHA-512` independently and checks `SIG-SHA512|` | `E047` |
| SHA-2 family weakness or Keccak tamper | Recomputes FIPS 202 `SHA3-512` independently and checks `SIG-SHA3|` | `E047` |
| Compromised agent, quorum operator, or key root | `schedules/revoked.dat` (`REV-AGENT|` / `REV-ROOT|`) blocks ingestion, quorum participation, and `ROT` reuse | `E045` / `E041` |
| Secret exposure in process argv or leaf reuse | `KEYGEN-SAFE` / `SIGN-SAFE` reads seed from file, validates height against state file, preserves root, and increments `NEXT-LEAF` before signing (`rc=3` on exhaustion) | Signer `rc=3` |

## 4. Archival Verification & Key Sunset

Every generation snapshots active PQ public roots to immutable `master/pq-keys.gNNNN` (bound into `master/manifest.gNNNN`), so historical signatures remain independently verifiable after key rotation (`ROT`) or revocation without resetting trust. Standalone `ledgerbol-pq VERIFY` validates both legacy v1 and triple-hash v2 (`SHA-256` + `SHA-512` + `SHA3-512`) envelopes directly.
