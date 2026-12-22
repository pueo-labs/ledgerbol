# Post-Quantum Verification, Beyond-CNSA Hardening & 5-Stage Security Profile

This document defines the honest cryptographic boundaries of ledgerbol's post-quantum profile (Issue #2), its hardened `POLICY|STRICT` configuration, and how security is enforced across every operational stage from outer transport to offline archival verification. See [DISCLAIMER.md](../DISCLAIMER.md).

## 1. Threat Model & Why Hash-Only + Dual-Family Hashing

In late 2026, coordinated advisories from NSA, CISA, and allied agencies accelerated CNSA 2.0 migration timelines as AI-assisted cryptanalysis shortened discovery horizons and theoretical quantum algorithms targeting even structured lattice schemes (ML-KEM / ML-DSA) were published.

ledgerbol takes the most conservative cryptographic posture available in 100% pure ISO COBOL:

- **Zero classical asymmetric cryptography:** No RSA, no ECC, no Diffie-Hellman.
- **Zero structured lattice assumptions:** No ML-KEM or ML-DSA inside the ledger core.
- **Standard hash-based signatures (LMS, RFC 8554):** the default for new keys, with heights 5 and 10 and `w=4` in RFC notation ([SPEC.md](../SPEC.md) section 3.4). Checked with the test cases of [RFC 8554](https://www.rfc-editor.org/rfc/rfc8554.html), [NIST ACVP](https://github.com/usnistgov/ACVP-Server) samples and a second verifier written from the RFC. Other LMS software can check the signatures.
- **Older research scheme (`L-LMS-SHA256`):** still accepted for registered keys, and made only with `KEYGEN-SAFE ... L-LMS`. Modeled on NIST SP 800-208 / RFC 8554 stateful Merkle hash-based signatures (`w=4`, 133 Winternitz chains, `h=1..10`) using custom ASCII domain separators ([SPEC.md](../SPEC.md) section 3). Security reduces solely to hash collision and second-preimage resistance.
- **Dual independent 512-bit NIST hash families:**
  - `src/lib/sha256.cob`: FIPS 180-4 SHA-256 (Merkle-Damgard ARX, 128-bit quantum Grover preimage margin).
  - `src/lib/sha512.cob`: FIPS 180-4 SHA-512 (Merkle-Damgard 64-bit ARX, CNSA 2.0 256-bit quantum Grover preimage margin).
  - `src/lib/sha3-512.cob`: FIPS 202 SHA3-512 (Keccak-f[1600] sponge construction, completely independent mathematical family from SHA-2, 256-bit quantum Grover preimage margin).
  - All three primitives are implemented in 100% pure ISO COBOL with zero C calls and verified against official NIST test vectors (`test-sha256`, `test-sha512`, `test-sha3-512`).
- **Honest scope boundary:** both schemes are experimental, **not** FIPS 140-3 validated, and **not** constant-time / side-channel hardened. NIST SP 800-208 asks for keys that never leave a hardware module; here the seed is a file. `L-LMS-SHA256` is **not** RFC 8554 LMS, and no other software can check it.

## 2. End-to-End 5-Stage Security Architecture (TLS 1.3 Outer Wire + Pure-COBOL Core)

Per repository policy (`AGENTS.md`), ledgerbol itself is strictly **air-gapped with zero TCP sockets and zero HTTP code** inside COBOL. Security is enforced across all five lifecycle stages so that even a compromise of the outer network wire cannot forge ledger state:

| Stage | Boundary | Required Controls | Implementation |
|---|---|---|---|
| **Stage 0: Outer Transit (Outside Air-Gap)** | Moving signed `.txn` / `.sig` / snapshot bundles across networks between staging hosts | **TLS 1.3 (RFC 8446)** with **PQ hybrid key exchange** (`X25519MLKEM768` or CNSA 2.0 `ML-KEM-1024`), **mTLS** client/server authentication, AEAD ciphers (`AES-256-GCM` / `ChaCha20-Poly1305`), and zero TLS 1.2 fallback | Outer OS/proxy transport outside the air-gap; COBOL core never opens a socket |
| **Stage 1: Offline Key Custody** | Seed storage and one-time leaf allocation | Isolated seed file (zero argv secret exposure); leaf counter (`PQ-STATE-V2`) written, synced and read back before a signature is released; no leaf for two signers; refusal (`rc=3`) on a used-up key, a wrong seed or height, or an existing state file | `ledgerbol-pq KEYGEN-SAFE` / `SIGN-SAFE` |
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
| Secret exposure in process argv or leaf reuse | `KEYGEN-SAFE` / `SIGN-SAFE` reads seed from file, checks that the seed gives the key in the state file, and syncs the next leaf number before the signature is released | Signer `rc=3` |

The close stops with exit `2` when a row in `pq-policy.dat`, `quorum.dat`, `revoked.dat` or `pq-keys.dat` is not valid, or the file cannot be read. Before v5.3.0 such a row was skipped, so a spelling mistake could switch a rule off without a message. Lines that start with `#` and empty lines are allowed.

Not valid are also:

- An operator or a key that is listed twice in `quorum.dat`. One person would count as two. Earlier versions accepted this, so check the file.
- An agent that is listed twice in `pq-keys.dat`.
- An agent name with a control character such as a tab, or with other upper and lower case than its account.

An agent name that no account has gives a `BATCH NOTE` and the close goes on, because the account may be opened later.

### Key and state files

- **Seed file:** one line of random text that nobody can guess, for example from `head -c 32 /dev/urandom | base64`. Use a new one for every key. `KEYGEN-SAFE` wants 32 to 256 characters without control characters and no other text in the file. The length is no proof of a good seed: a long sentence can be guessed too.
- **Weak seeds of older keys:** `SIGN-SAFE` and `ledgerbol-witness COSIGN` still use them and print a `PQ-SAFE NOTE`. Change to a key with a better seed, with `ROT` while the old key still signs. A seed file whose first line is blank is always refused, because everybody can make that key. It cannot sign its own `ROT`, so the operator must replace it in `pq-keys.dat`, `quorum.dat` or the witness policy.
- **State file:** one line for each signature. A line cut off by a crash costs one leaf, and so does each empty line at the end, because the number that followed it is lost. Never copy it back from a backup, and never use the same seed with a second state file: both would use a leaf twice, and that can let others forge signatures.
- **`<state>.leaves`:** public values that make signing fast. It can be deleted, and the next signature makes it again.
- **`<state>.lock`:** held while a process signs, so that a second one is refused at once. It has the name of the state file, so a link gets past it. Then the state file itself decides: if two signers wrote the same number, at least the later one releases nothing. An empty lock file that stays behind is harmless.
- **Disk errors:** GnuCOBOL does not report a failed sync ([SPEC.md](../SPEC.md) section 3.4). Replace the key after a disk error on this machine.
- **Paths:** at most 240 characters. An output path that holds another kind of file, such as the seed or a payment file, is refused.
- **Exit codes of `SIGN-SAFE`:** `1` input cannot be used, `3` refused and no leaf used, `4` the state or the signature could not be written. After `4` a leaf may be used.
- **File numbers:** an agent's file must have the number `NEXT-LEAF + 1`, with `NEXT-LEAF` from the last line of the state file. When a leaf was lost, skip that file number too.

**Keys from before v5.3.0.** `SIGN-SAFE` did not sync its counter and did not stop a second signer, and `KEYGEN-SAFE` could start a key again at leaf 0. If any of that may have happened to a key, replace it with `ROT`. The first signature after the upgrade marks the state file, and `SIGN-SAFE` of older versions then refuses it. **`KEYGEN-SAFE` of older versions does not look at the file.** It starts the same key again at leaf 0, so remove old binaries from the machine that holds the keys.

### Check a signature with other software

The envelope has everything except the signed file and the registered value:

```sh
grep '^SIG-PUB|' f.sig | cut -d'|' -f2 | xxd -r -p > key.bin        # RFC 8554 LMS public key
grep '^SIG-LMS|' f.sig | cut -d'|' -f2 | xxd -r -p > signature.bin  # RFC 8554 LMS signature
```

Hash the file yourself, build the 379-byte message as in SPEC 3.4, and compare the registered value with the public key. The test in `build.sh` (`run_lms_tests`) does this in about 40 lines of Python.

## 4. Archival Verification & Key Sunset

Every generation snapshots active PQ public roots to immutable `master/pq-keys.gNNNN` (bound into `master/manifest.gNNNN`), so historical signatures remain independently verifiable after key rotation (`ROT`) or revocation without resetting trust. Standalone `ledgerbol-pq VERIFY` validates envelopes of both schemes, and legacy v1 envelopes, directly.
