# Disclaimer and Scope Notice

**ledgerbol is an experimental, open-source protocol specification, reference verifier and deterministic research simulator written in 100% COBOL.**

Read this notice before running, extending or referencing ledgerbol:

1. **Not a financial institution.** ledgerbol is not a bank, credit union, money transmitter, custodian, clearinghouse, broker, exchange or payment processor. It moves no real money, holds no deposits, connects to no payment rails and issues no legal tender or financial instrument.
2. **Research units only.** All ledger balances, accounts, interest schedules, fees and escrows represent synthetic, non-monetary accounting units intended strictly for protocol research, bookkeeping education, deterministic simulation and autonomous-agent guardrail experiments.
3. **No advice of any kind.** Nothing in this repository, its documentation, its reports or its terminal output constitutes financial, accounting, tax, audit, regulatory or legal advice.
4. **Experimental cryptography notice.** ledgerbol implements FIPS 180-4 SHA-256, hash-based post-quantum signatures (WOTS/LMS-style `L-LMS-SHA256`), Maxwell-style Merkle Sum Trees and Hash Time-Locked Escrows (HTLCs) in pure ISO COBOL for maximum transparency, determinism and educational/research auditability. These implementations:
   - are **not** FIPS 140-3 validated or independently security-audited cryptographic modules;
   - are **not** hardened against local side-channel attacks (timing, power, cache or memory remanence);
   - must **not** be used to custody real funds, real assets or production secrets without independent cryptographic review and hardware isolation.
5. **No warranty.** Provided strictly "AS IS", without warranty of any kind, express or implied, under the terms of the [Apache License 2.0](LICENSE).
