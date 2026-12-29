# Disclaimer and Scope Notice

**ledgerbol is an experimental, open-source protocol specification, reference verifier and deterministic research simulator written in 100% COBOL.**

Read this notice before running, extending or referencing ledgerbol:

1. **Not a financial institution.** ledgerbol is not a bank, credit union, money transmitter, custodian, clearinghouse, broker, exchange or payment processor. It moves no real money, holds no deposits, connects to no payment rails and issues no legal tender or financial instrument.
2. **Research units only.** All ledger balances, accounts, interest schedules, fees and escrows represent synthetic, non-monetary accounting units intended strictly for protocol research, bookkeeping education, deterministic simulation and autonomous-agent guardrail experiments.
3. **No advice of any kind.** Nothing in this repository, its documentation, its reports or its terminal output constitutes financial, accounting, tax, audit, regulatory or legal advice.
4. **Experimental cryptography notice.** ledgerbol implements FIPS 180-4 SHA-256, hash-based post-quantum signatures (LMS of RFC 8554 and the research scheme `L-LMS-SHA256`), Maxwell-style Merkle Sum Trees and Hash Time-Locked Escrows (HTLCs) in pure ISO COBOL for maximum transparency, determinism and educational/research auditability. These implementations:
   - are **not** FIPS 140-3 validated or independently security-audited cryptographic modules;
   - are **not** hardened against local side-channel attacks (timing, power, cache or memory remanence);
   - must **not** be used to custody real funds or assets or to protect production secrets. An independent review or hardware isolation alone is not authorization to change the research scope.
5. **No warranty.** Provided strictly "AS IS", without warranty of any kind, express or implied, under the terms of the [Apache License 2.0](LICENSE).
6. **Interop and examples are not services.** Skill, MCP, A2A, crypto-style settlement and reporting examples are for synthetic data. Do not provide real credentials, bank records, wallets or access to live rails. The default ledger is offline. A passing test, simulated review, standards reference or benchmark does not imply endorsement, compliance, certification or suitability for deployment.
7. **Sealed inbox history.** When opt-in sealed agent inputs (`--seal-inputs` / `MF-VER|4`) are enabled, verbatim synthetic inbox records and memos are copied into `master/inbox.gNNNN` and bound by the manifest. Keep only synthetic test data in inbox records and memos.
