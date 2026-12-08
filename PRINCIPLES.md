# Principles

## Goals

1. **Exact or stopped.** Money units are integer cents in packed decimal. Every rounding is named, single and documented. Any failed invariant stops the batch before anything is committed.
2. **The batch is the trust model.** Agents submit signed files; only the nightly batch posts. Nothing an agent does is real until the books balance and every cryptographic proof verifies.
3. **Post-quantum and auditable by a person.** Pure SHA-256 hash-based signatures (`L-LMS-SHA256`), Maxwell Merkle Sum Trees and 132-column greenbar reports allow humans and independent verifiers to audit any balance, inclusion proof or chain seal without opaque cryptography or external libraries.
4. **Idempotent, air-gapped and recoverable.** Re-running a batch posts nothing twice; a failed batch leaves yesterday's master current; zero network surface keeps the core settlement engine air-gapped by design.
5. **Pure COBOL, period patterns.** Sequential files, fixed-width records, packed decimal, control totals, master generations, 100% COBOL across product, auditor and tests.
6. **Phosphor green.** The inquiry screen is green (or amber where the terminal allows) on black. No neon, no magenta.

## Non-goals

- Real money, real bank data, fiat custody, payment rails or live production money transmission.
- A network service, an API, a web UI or an MCP server in the core engine. Signed files in, verified generations and proofs out.
- Real TN3270. The screen is 3270-style, drawn with curses.
- Indexed files, databases or any library outside the GnuCOBOL runtime.
- Financial, accounting, tax or legal guidance. See [DISCLAIMER.md](DISCLAIMER.md).
