# Post-Quantum Verification, Beyond-CNSA Hardening & Key-Custody Profile

This document defines the honest boundaries of ledgerbol's post-quantum cryptography (Issue #2) and its hardened `POLICY|STRICT` research profile. See [DISCLAIMER.md](../DISCLAIMER.md).

## 1. What v3 / Wave 17 Actually Does (and Does Not Claim)

- **Pure-COBOL hash primitives:** `src/lib/sha256.cob` and `src/lib/sha512.cob` implement FIPS 180-4 SHA-256 and SHA-512 in 100% pure ISO COBOL, verified against official NIST test vectors.
- **Research signature scheme (`L-LMS-SHA256`):** Modeled on NIST SP 800-208 / RFC 8554 stateful Merkle hash-based signatures (`w=4`, 133 Winternitz chains, `h=1..10`) using custom ASCII domain separators (`SPEC.md` section 3). It is **not** wire-interoperable RFC 8554 LMS, **not** FIPS 140-3 validated, **not** side-channel hardened, and **not** an encryption mechanism.
- **Why hash-only + dual-hash (`SHA-256` + `SHA-512`):** Under NSA CNSA 2.0, RSA/ECC are deprecated and SHA-384/SHA-512 are required for quantum Grover margins (256-bit preimage security for SHA-512). Even under a super-paranoid assumption that structured lattice assumptions (ML-KEM/ML-DSA) could face future algebraic attacks, hash-based signatures + dual-hash bindings rely exclusively on hash collision and preimage resistance with zero classical or lattice public-key assumptions.

## 2. Hardened `POLICY|STRICT` Profile (`schedules/pq-policy.dat`)

When `schedules/pq-policy.dat` sets `POLICY|STRICT`, `REQUIRE-V2|Y`, `REQUIRE-DUAL-HASH|Y`, and `LEDGER-ID|<id>`, `ledgerbol-batch` enforces fail-closed controls:

| Attack / Threat | Hardened Control | Reason Code |
|---|---|---|
| Unsigned or unregistered principal | Fail-closed rejection under `POLICY|STRICT` | `E047` |
| Algorithm / envelope downgrade (`v1` instead of `v2`) | `REQUIRE-V2|Y` rejects `SIG-VER < 2` | `E047` |
| Cross-ledger signature replay | `SIG-META` `LEDGER-ID` bound into signed 250-byte `PQ-V2|` digest | `E046` |
| Cross-purpose replay (e.g., quorum sig replayed as inbox) | `SIG-META` `PURPOSE` bound into signed digest | `E046` |
| Stale / expired signature envelope | `EXPIRY < WS-BUS-DATE` rejected | `E046` |
| SHA-256 weakness or dual-hash tamper | Recomputes FIPS 180-4 `SHA-512` independently and checks `SIG-SHA512|` | `E047` |
| Compromised agent or key root | `schedules/revoked.dat` (`REV-AGENT|` / `REV-ROOT|`) blocks immediately | `E045` |
| Secret exposure in process argv or leaf reuse | `ledgerbol-pq KEYGEN-SAFE` / `SIGN-SAFE` reads seed from isolated file and durably increments `NEXT-LEAF` on disk BEFORE emitting any signature; refuses exhausted tree (`rc=3`) | Signer `rc=3` |

## 3. Archival Verification & Key Sunset

Every generation snapshots active PQ public roots to immutable `master/pq-keys.gNNNN` (bound into `master/manifest.gNNNN`), so historical signatures remain independently auditable after key rotation (`ROT`) or revocation without resetting trust.
