# Principles

## Goals

1. **Exact or stopped.** Money is integer cents. Every rounding is named, single and documented. Any failed invariant stops the batch before anything is written.
2. **The batch is the trust model.** Agents submit; only the nightly batch posts. Nothing an agent does is real until the books balance.
3. **Auditable by a person.** The greenbar report shows every check with its numbers. A human can trace any balance back to the inbox records that made it.
4. **Idempotent and recoverable.** Re-running a batch posts nothing twice; a failed batch leaves yesterday's master current.
5. **Pure COBOL, period patterns.** Sequential files, fixed-width records, packed decimal, control totals, master generations.
6. **Phosphor green.** The inquiry screen is green (or amber where the terminal allows) on black. No neon, no magenta.

## Non-goals

- Real money, real bank data, payment rails or any connection to agent payment protocols.
- A network service, an API, a web UI or an MCP server. Files in, reports out.
- A currency for AgentCiv or any other project. ledgerbol is standalone.
- Real TN3270. The screen is 3270-style, drawn with curses.
- Indexed files, databases or any library outside the GnuCOBOL runtime.
- Financial, accounting or tax guidance. It is a game about bookkeeping.
