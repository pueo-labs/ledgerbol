# Ledgers with a known verdict

Small complete ledgers for testing a verifier. [SPEC.md](../../SPEC.md), section 9, has the rules. Synthetic units only.

- Each archive holds one ledger: `NAME/master/` with its files, and sometimes `NAME/checkpoint`. If that file is there, the ledger must be judged against it.
- [expected.txt](expected.txt) has one line for each ledger: `NAME|VERDICT|RULE|TEXT`. `RULE` is the number in SPEC 9.2 that is broken. Other rules may be broken as well. `TEXT` is a part of what `ledgerbol-verify` prints, or for `PASS` a description. Another verifier needs only the first three.
- In most `FAIL` cases somebody changed one thing and then made all later roots, chain seals and manifests again. A verifier that only compares digests accepts those.
- `valid-wrong-interest` shows a limit of manifest version 1: it is wrong and passes. `checkpoint-wrong-interest` is the same ledger with a checkpoint from before the change, and fails.
- With manifest version 2 (sealed schedules, SPEC section 9.2 rule 11), `schedule-wrong-interest`, `schedule-wrong-fee`, `schedule-wrong-fee-split` and `schedule-omitted-standing` all fail without a checkpoint, `manifest-version-downgrade` and `schedule-rates-tampered` fail rule 8, and `valid-v2-schedule-change` passes across intentional schedule changes between nights and a period close.

The ledgers were made with `tools/ledgers.sh`. They do not change: every later release must judge them the same way. `./build.sh test` checks that.
