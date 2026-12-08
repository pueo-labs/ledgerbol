# GnuCOBOL research

Facts read from the linked primary sources on Dec 7, 2026 (PT). Scratch checks ran the same day with GnuCOBOL 3.2.0 (Debian package `gnucobol3` 3.2-3) and ncurses.

## Release status

- "GnuCOBOL 3.2 -- Latest release. Released 28 July 2023." The project home calls 3.2 "the best version for all users". ([gnucobol.sourceforge.io](https://gnucobol.sourceforge.io/))
- The SourceForge file area lists release folders up to 3.2 and nothing newer. ([files](https://sourceforge.net/projects/gnucobol/files/gnucobol/))
- NEWS header: "GnuCOBOL 3.2 (20230728)". ([NEWS](https://sourceforge.net/p/gnucobol/code/HEAD/tree/tags/gnucobol-3.2/NEWS))
- Features listed on the home page include SCREEN SECTION, REPORT SECTION and passing over 9,740 NIST COBOL 85 tests.

## Runtime dependencies

From [DEPENDENCIES.md](https://sourceforge.net/p/gnucobol/code/HEAD/tree/tags/gnucobol-3.2/DEPENDENCIES.md):

- Definitely required: GNU MP (libgmp) 4.1.2 or later, or MPIR, "for decimal arithmetic".
- SCREEN SECTION and extended ACCEPT/DISPLAY: ncurses 5.2 or later, PDCurses/PDCursesMod, or the system curses.
- ISAM is optional (Berkeley DB, VBISAM or DISAM). ledgerbol uses no indexed files and needs none of them.

## Screen color

- NEWS for 3.2: "extended screen io with single-fields: runtime-adjustable attributes by support of extension clauses COLOR and CONTROL for ACCEPT and DISPLAY statements ... note: while COLOR and CONTROL are parsed for SCREEN SECTION they are ignored at runtime". It also notes color codes 8 to 15 with implied highlight, and blink and bold under PDCurses.
- **Scratch check:** a SCREEN SECTION field with `FOREGROUND-COLOR 2 HIGHLIGHT`, run under `TERM=xterm-256color`, emitted `ESC [32m` (green foreground) and `ESC [40m` (black background). Green works through the standard clause. Amber has no curses color of its own; the candidate is the yellow/brown color plus the terminal's palette, to be proven in Stage 1. The numeric color assignments beyond green are **[unverified]** against the GnuCOBOL manual.

## Arithmetic

- Decimal arithmetic is backed by GMP (above).
- NEWS documents COBOL 2014 rounding behavior: "ROUNDING MODE PROHIBITED ... changed to match the specification by doing that, raising EC-SIZE-TRUNCATION".
- **Scratch check:** see the rounding table in [math.md](math.md): plain `ROUNDED` is half away from zero, `ROUNDED MODE IS NEAREST-EVEN` is half-even, omitting `ROUNDED` truncates, and a 31-digit packed field round-trips.
- NEWS caution: PACKED-DECIMAL "may contain negative zero (x'0D') after arithmetic". Comparisons treat it as zero, but reports must format it as zero, which is a Stage 4 test.

## Files

- 3.2 supports LINE SEQUENTIAL per COBOL 2023, with validation on read and write by default (`COB_LS_VALIDATE`). ([NEWS](https://sourceforge.net/p/gnucobol/code/HEAD/tree/tags/gnucobol-3.2/NEWS))
- Variable-length RECORD SEQUENTIAL reads check stored record lengths in 3.2 (io status 04 or 39 on mismatch). Inbox files are fixed-length LINE SEQUENTIAL to avoid that class of surprise.
- Opening a missing file returns a status the batch treats as "no work from this agent today"; the exact status code is confirmed in Stage 3 **[unverified]**.

## Licenses

GnuCOBOL's compiler is GPL-3 and `libcob` is LGPL; GNU MP is LGPL ([DEPENDENCIES.md](https://sourceforge.net/p/gnucobol/code/HEAD/tree/tags/gnucobol-3.2/DEPENDENCIES.md)). ledgerbol source is Apache-2.0. Binary redistribution, if it ever happens, ships the runtime's license texts alongside.
