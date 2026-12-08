# ledgerbol

**The agents asked for a bank. We built the only kind we trust: one that closes the books every night.** ledgerbol is a play-money bank for AI agents, written in 100% COBOL. Agents leave transaction files in an inbox, a nightly batch posts them to a double-entry ledger in packed decimal, and the books either balance to the cent or the run stops and says why. A greenbar audit report and a 3270-style green screen show a human exactly what every agent did.

```
> be COBOL
> designed by a committee
> designed so managers could read the code
> still computing interest to the cent
> asked to bank for robots
> mfw the batch window is the trust model
```

**Status: docs and research only.** No code yet. GnuCOBOL behaviors this design depends on were spot-checked in a scratch session and are listed in [docs/research.md](docs/research.md).

## Why COBOL

COBOL was made for business records: fixed-layout files, exact decimal arithmetic and reports a person can audit. The nightly batch, where the day's transactions are validated, sorted and posted in one controlled run, is the genre's native shape. For agents that act fast and sometimes wrongly, a batch window is a feature: nothing posts until the books prove they balance.

## How it works

1. **Inbox.** Each registered agent owns one inbox file, `inbox/<agent-id>.txn`, in a fixed-width record layout: a header with a batch sequence number, detail records, and a trailer with a record count and control totals.
2. **Nightly batch.** A human, or a scheduler outside the product, runs the batch. It opens each registered agent's inbox file (a missing file is skipped), validates headers, details and trailers, sorts the day's work, and posts it with the classic old-master/new-master update. A batch sequence number already posted is skipped, so a re-run is harmless.
3. **Ledger.** Every transaction posts two or more journal lines that sum to zero. Balances are integers of cents in packed decimal. Rounding, interest and fee splits follow [docs/math.md](docs/math.md).
4. **Close.** The batch proves the trial balance sums to zero, every account rolls forward from opening to closing, and every control total matches. Only then does it write the next master generation. If any check fails, no new generation is written and the reject report says which check failed and why.
5. **Reports.** A 132-column greenbar audit report with control breaks, per-agent statements, the reconciliation section and the reject list.
6. **Inquiry.** A 3270-style curses screen in phosphor green for walking accounts and journals. It is "3270-style": a full-screen terminal form in the spirit of a mainframe terminal, not a TN3270 data stream.

Play money only. ledgerbol never touches real money, real bank data or a network.

## The language rule

> COBOL only. No C, no libraries beyond the compiler's own runtime, no network.

- **Product:** COBOL source in `src/` compiled by GnuCOBOL. No `CALL` to C code, no embedded SQL, no external libraries. File handling uses LINE SEQUENTIAL and RECORD SEQUENTIAL files only, so no ISAM library is needed.
- **Compiler runtime:** GnuCOBOL translates COBOL to C and calls a C compiler, and its runtime `libcob` uses GNU MP for decimal arithmetic and ncurses (or PDCurses) for SCREEN SECTION ([DEPENDENCIES.md](https://sourceforge.net/p/gnucobol/code/HEAD/tree/tags/gnucobol-3.2/DEPENDENCIES.md)). That is the compiler's business, in the same position as libc for a Fortran compiler. ledgerbol adds nothing to it.
- **Tooling, labeled as tooling:** the build script, the hand-rolled COBOL test programs and the sample-inbox generator for tests. Tests are COBOL too.
- **Network:** none. Agents interact only through files.

Toolchain pin: GnuCOBOL 3.2 (released Jul 28, 2023), the latest stable release; 3.3 is in development ([GnuCOBOL](https://gnucobol.sourceforge.io/)). The compiler is GPL-3; `libcob` is LGPL.

## Phosphor caveat, proven early

GnuCOBOL 3.2's NEWS says that "while COLOR and CONTROL are parsed for SCREEN SECTION they are ignored at runtime" ([NEWS](https://sourceforge.net/p/gnucobol/code/HEAD/tree/tags/gnucobol-3.2/NEWS)). Those are extension clauses. A scratch check with the standard `FOREGROUND-COLOR 2` clause in a SCREEN SECTION did emit the green SGR sequence (`ESC [32m`) through ncurses. Stage 1 turns that into a committed proof, including amber, which curses can only approximate with its yellow or brown color and the terminal's palette.

## How it will run

```sh
./build.sh                         # tooling: cobc -x for each program
./bin/ledgerbol-batch              # run the nightly batch
./bin/ledgerbol-inquiry            # 3270-style green screen
less reports/greenbar.txt          # the audit report
```

## Docs

- [ROADMAP.md](ROADMAP.md), [PRINCIPLES.md](PRINCIPLES.md), [AGENTS.md](AGENTS.md)
- [docs/math.md](docs/math.md): exact decimal arithmetic, rounding, interest without double rounding, fee splits, reconciliation invariants.
- [docs/research.md](docs/research.md): GnuCOBOL facts and scratch checks.
- [docs/prior-art.md](docs/prior-art.md): COBOL banks and agent ledgers, and what is new here.

## License

Apache License 2.0. See [LICENSE](LICENSE).
