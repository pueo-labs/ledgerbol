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
- **Verified proof (`test/phosphor-proof.cob`, `test/test-phosphor.cob`):** under `TERM=xterm-256color` with ncursesw, `FOREGROUND-COLOR 2 BACKGROUND-COLOR 0` emits green (`32`) and black background (`40`), and `FOREGROUND-COLOR 6 HIGHLIGHT BACKGROUND-COLOR 0` emits yellow/amber candidate (`33`) with highlight on black (`40`). True amber hue depends on the terminal palette mapping ANSI color 3/11.

## Arithmetic and bitwise operations

- Decimal arithmetic is backed by GMP (above).
- **Verified behavior (`test/test-math.cob`):** `ROUNDED MODE IS NEAREST-EVEN`, `ROUNDED MODE IS NEAREST-AWAY-FROM-ZERO`, and `ROUNDED MODE IS TOWARD-GREATER` all match [math.md](math.md). `ROUNDED MODE IS PROHIBITED` in GnuCOBOL 3.2 raises `ON SIZE ERROR` (`EC-SIZE-TRUNCATION`) whenever the source operand has more declared decimal places than the destination (or on division by 100), even when the runtime fractional part is `.00`. Therefore exact scaling conversions (`* 100`, `* 1000000`, `/ 100`) use `ROUNDED MODE IS NEAREST-EVEN` with `ON SIZE ERROR`, while actual interest and basis-point rounding use explicit integer `DIVIDE ... GIVING ... REMAINDER`.
- **Verified behavior (`src/lib/sha256.cob`, `test/test-sha256.cob`):** GnuCOBOL 3.2 does not provide `B-XOR` or `B-AND` intrinsic functions (`cobc --list-intrinsics` lists `BIT-OF`, `BIT-TO-CHAR`, `HEX-OF`, `HEX-TO-CHAR`). `src/lib/sha256.cob` therefore implements 32-bit XOR and AND with pure ISO COBOL 16x16 nibble lookup tables and exact integer power-of-2 rotation, verified bit-for-bit against NIST FIPS 180-4 vectors.
- NEWS caution: PACKED-DECIMAL "may contain negative zero (x'0D') after arithmetic". Comparisons treat it as zero, and ledgerbol normalizes zero closing balances and tests report formatting in Wave 4.

## Files

- 3.2 supports LINE SEQUENTIAL per COBOL 2023, with validation on read and write by default (`COB_LS_VALIDATE`). ([NEWS](https://sourceforge.net/p/gnucobol/code/HEAD/tree/tags/gnucobol-3.2/NEWS))
- Variable-length RECORD SEQUENTIAL reads check stored record lengths in 3.2 (io status 04 or 39 on mismatch). Fixed-length RECORD SEQUENTIAL is used for packed-decimal master files, while inbox, schedule, journal, hold, pending, reject and report files use fixed-width LINE SEQUENTIAL.
- Opening a missing LINE SEQUENTIAL file returns ISO COBOL file status `35` ("file not found"), which `ledgerbol-batch` treats as "no work from this agent today".

## Licenses

GnuCOBOL's compiler is GPL-3 and `libcob` is LGPL; GNU MP is LGPL ([DEPENDENCIES.md](https://sourceforge.net/p/gnucobol/code/HEAD/tree/tags/gnucobol-3.2/DEPENDENCIES.md)). ledgerbol source is Apache-2.0. Binary redistribution, if it ever happens, ships the runtime's license texts alongside.

## Findings from Dec 21, 2026

- **Short final `READ` (scratch probes, GnuCOBOL 3.2.0).** On a fixed-length `RECORD SEQUENTIAL` file, a final `READ` that gets fewer bytes than the record returns status `00` and leaves the rest of the record area unchanged. The runtime then keeps the shorter size for that `FD`, even across `CLOSE`, `OPEN` and `CANCEL`, so the next file is read in short pieces. One full `WRITE` through the same `FD` restores it. `src/lib/file-block.cob` relies on both facts and proves the final length; `run_file_block_tests` compares 1,012 files with an independent SHA-256, SHA-512 and SHA3-512.
- **Long `LINE SEQUENTIAL` records.** A line longer than the record is returned in pieces with status `06`. `ledgerbol-mcp` treats all pieces as one refused frame.
- **MCP `2026-07-28`** removed the `initialize` handshake and sessions; each request carries its protocol version and client capabilities in `_meta`. ([specification](https://modelcontextprotocol.io/specification/2026-07-28))
- **Merkle sum trees.** Hashing only the total of two children lets a prover show different splits to different users; hashing each child's sum fixes it. ([Broken Proofs of Solvency](https://www.yji.me/publication/pol-attacks/pol-attacks.pdf), [Breaking the Binding](https://www.researchgate.net/publication/334815500), [formula comparison](https://github.com/summa-dev/summa-solvency/issues/166); read as search excerpts.)
- **Weak and strong scaling.** Fixed work per worker is weak scaling and says nothing about finishing one fixed job sooner. ([LLNL tutorial](https://hpc.llnl.gov/documentation/tutorials/introduction-parallel-computing-tutorial))
- **Witnessed logs.** A witness checks the log signature, the old size and a consistency proof, and stores its new state before it answers. ([C2SP tlog-witness](https://github.com/C2SP/C2SP/blob/main/tlog-witness.md), [tlog-cosignature](https://c2sp.org/tlog-cosignature@v1.1.0))
- **Agents and side effects.** Idempotent retries alone do not recover an interrupted agent ([arXiv 2611.23353](https://arxiv.org/abs/2611.23353)); actions differ in how far they can be undone ([arXiv 2611.22075](https://arxiv.org/abs/2611.22075)); approval helps when the approver sees the complete action ([arXiv 2612.05226](https://arxiv.org/abs/2612.05226)). No source found measures a settlement delay window itself as a control. That is the open question behind the next waves in [ROADMAP.md](../ROADMAP.md).
- **Standard LMS.** RFC 8554 includes a per-key identifier `I` and a message randomizer `C`; `L-LMS-SHA256` has neither and is not interoperable. New keys use the standard since v5.3.0. ([RFC 8554](https://www.rfc-editor.org/rfc/rfc8554.html))
- **Deterministic simulation.** TigerBeetle's VOPR replays a whole cluster with injected faults from one seed. ([VOPR](https://github.com/tigerbeetle/tigerbeetle/blob/main/docs/internals/vopr.md))
