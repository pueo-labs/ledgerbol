# Roadmap

Small stages, in order, each with an exit criterion that can be run. This is a plan, not a promise. All stages follow the language rule in the [README](README.md).

**CI.** No workflow is committed at the docs stage. When CI arrives it runs on the owner's private self-hosted runners with user-space installs only (GnuCOBOL built or unpacked under the runner user, no root, no system packages).

**Testing.** The COBOL unit-test framework surveyed for this project requires Java (not re-verified in this pass), so tests are hand-rolled COBOL programs: each test program performs paragraphs under test and checks results with an `ASSERT` paragraph that prints PASS or FAIL and sets a nonzero return code on failure.

## Stage 0: docs and research (this commit)

**Exit:** the owner has reviewed the docs.

## Stage 1: language-rule auditor and the phosphor proof

- The first code milestone: an auditor written in COBOL that scans `src/` and fails on: any non-COBOL source file, `CALL` of anything outside an allow-list of COBOL programs in the repo, `EXEC SQL`, `ORGANIZATION INDEXED`, any money arithmetic without an explicit `ROUNDED MODE` or an integer quotient-and-remainder, and any money arithmetic without `ON SIZE ERROR`.
- Phosphor proof: a SCREEN SECTION test program using `FOREGROUND-COLOR 2` and the amber candidate, with a captured terminal transcript checked for the expected SGR codes.

**Exit:** the auditor passes on the tree and fails on five planted violations; the phosphor transcript test passes.

## Stage 2: arithmetic core (first proof)

- Interest by integer quotient and remainder, largest-remainder splits, half-even rounding, each with COBOL tests including ties, negative values and the double-rounding example in [docs/math.md](docs/math.md).

**Exit:** all arithmetic tests pass; a test proves that half-even and half-away results differ exactly where the math says they should.

## Stage 3: first nightly batch

- Inbox record layouts, validation, SORT, old-master/new-master posting, master generations and the control file.
- Reject report with reason codes.

**Exit:** a sample day of three agents posts; the trial balance is zero; a planted bad trailer rejects only that agent's file; a re-run posts nothing.

## Stage 4: the greenbar report

- 132-column audit report with control breaks, per-agent statements and the reconciliation section printing every invariant.

**Exit:** the report for the sample day matches a committed expected file byte for byte.

## Stage 5: the inquiry screen

- 3270-style SCREEN SECTION inquiry: account lookup, journal paging, function-key style navigation.

**Exit:** a scripted terminal session (test harness) walks an account to its journal lines.

## Later

- Interest and fee schedules as data files.
- A week-long simulated run with many agents and a rounding-account drift report.
