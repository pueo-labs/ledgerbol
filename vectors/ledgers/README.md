# Ledgers with a known verdict

Small complete ledgers for testing a verifier. [SPEC.md](../../SPEC.md), section 9, has the rules. Synthetic units only.

- Each archive holds one ledger: `NAME/master/` with its files, and sometimes `NAME/checkpoint`. If that file is there, the ledger must be judged against it.
- [expected.txt](expected.txt) has one line for each ledger: `NAME|VERDICT|RULE|TEXT`. `RULE` is the number in SPEC 9.2 that is broken. Other rules may be broken as well. `TEXT` is a part of what `ledgerbol-verify` prints, or for `PASS` a description. Another verifier needs only the first three.
- In most `FAIL` cases somebody changed one thing and then made all later roots, chain seals and manifests again. A verifier that only compares digests accepts those.
- `valid-wrong-interest` shows a limit of manifest version 1: it is wrong and passes. `checkpoint-wrong-interest` is the same ledger with a checkpoint from before the change, and fails.
- With manifest version 2 (sealed schedules, SPEC section 9.2 rule 11), `schedule-wrong-interest`, `schedule-wrong-fee`, `schedule-wrong-fee-split` and `schedule-omitted-standing` all fail without a checkpoint, `manifest-version-downgrade` and `schedule-rates-tampered` fail rule 8, and `valid-v2-schedule-change` passes across intentional schedule changes between nights and a period close.

The ledgers were made with `tools/ledgers.sh`. They do not change: every later release must judge them the same way. `./build.sh test` checks that.

## Field-forgery sweep (`tools/forge.sh`)

To verify that every check in `ledgerbol-verify` can fail and to map the exact boundary of SPEC section 9.3, `tools/forge.sh` builds a fresh 4-generation `MF-VER|2` ledger in a temporary directory, mutates every fixed-width field and applies line operators (`delete`, `duplicate`, `swap`, `inject_cr`) across all 15 sealed artifact types, reseals downstream roots, digests, chain seals and manifests as an attacker who controls every file would, and runs `bin/ledgerbol-verify`.

Every forgery that still passes is classified into one of three buckets:

- `column_not_read_by_spec`: column or non-binding value change documented as unread or non-binding in SPEC 9.1 and 9.3.
- `digest_only_file`: sidecar file or column covered by the manifest digest alone per SPEC 9.1 (`rejects`, `pq-keys`, `replay`, non-tip `pending`, non-status columns of tip `pending`, `htlc` hashlocks and non-fee-conflicting `htlc` hold IDs).
- `unexpected_survivor`: any other survivor; a nonzero count fails the sweep.

`./build.sh test` runs the deterministic seeded stratified sample (`bash tools/forge.sh --sample --seed 42 --jobs 4`, 305 forgeries covering every file, column and line operator in ~12 s), so any verifier check that stops firing breaks the build.

### Measured full sweep

Command (GnuCOBOL 3.2.0, `ledgerbol-ci:local` Linux container, 16 workers, 93.9 s):

```sh
bash tools/forge.sh --all --markdown --jobs 16
```

| File | Forgeries | Refused | Share refused | `column_not_read_by_spec` | `digest_only_file` | `unexpected_survivor` |
|---|---:|---:|---:|---:|---:|---:|
| `control` | 18 | 18 | 100.0% | 0 | 0 | 0 |
| `manifest` | 48 | 48 | 100.0% | 0 | 0 | 0 |
| `merkle` | 28 | 28 | 100.0% | 0 | 0 | 0 |
| `summary` | 94 | 72 | 76.6% | 22 | 0 | 0 |
| `master` | 1139 | 262 | 23.0% | 877 | 0 | 0 |
| `journal` | 1395 | 1152 | 82.6% | 243 | 0 | 0 |
| `holds` | 93 | 20 | 21.5% | 73 | 0 | 0 |
| `rates` | 34 | 23 | 67.6% | 11 | 0 | 0 |
| `fees` | 54 | 39 | 72.2% | 15 | 0 | 0 |
| `standing` | 31 | 27 | 87.1% | 4 | 0 | 0 |
| `pending` | 34 | 4 | 11.8% | 0 | 30 | 0 |
| `htlc` | 6 | 2 | 33.3% | 0 | 4 | 0 |
| `rejects` | 18 | 0 | 0.0% | 0 | 18 | 0 |
| `pq-keys` | 6 | 0 | 0.0% | 0 | 6 | 0 |
| `replay` | 11 | 0 | 0.0% | 0 | 11 | 0 |
| **Total** | **3009** | **1695** | **56.3%** | **1245** | **69** | **0** |

Under manifest version 2 (rule 11), journal refusal rose from 41.8% (154/368 on pre-v2 `journal.g0002`) to 82.6% (1152/1395 across `journal.g0001` and `journal.g0002`), because `STND`, `INTR`, `FEE` and fee-bearing `XFR`/`HLD` debit legs now bind reference, code, agent, counter-account, source and fee entry sequence.

<details>
<summary>Full per-column breakdown (3009 forgeries, 0 unexpected survivors)</summary>

| File | Column / operator | Forgeries | Refused | `column_not_read_by_spec` | `digest_only_file` | `unexpected_survivor` |
|---|---|---:|---:|---:|---:|---:|
| `control` | `__line__` | 3 | 3 | 0 | 0 | 0 |
| `control` | `acct_count` | 2 | 2 | 0 | 0 | 0 |
| `control` | `bus_date` | 2 | 2 | 0 | 0 | 0 |
| `control` | `chain_hash` | 2 | 2 | 0 | 0 | 0 |
| `control` | `gen_num` | 2 | 2 | 0 | 0 | 0 |
| `control` | `hold_count` | 2 | 2 | 0 | 0 | 0 |
| `control` | `master_hash` | 2 | 2 | 0 | 0 | 0 |
| `control` | `pend_count` | 2 | 2 | 0 | 0 | 0 |
| `control` | `status` | 1 | 1 | 0 | 0 | 0 |
| `manifest` | `MF-CHAIN` | 2 | 2 | 0 | 0 | 0 |
| `manifest` | `MF-DATE` | 2 | 2 | 0 | 0 | 0 |
| `manifest` | `MF-GEN` | 2 | 2 | 0 | 0 | 0 |
| `manifest` | `MF-LEDGER` | 2 | 2 | 0 | 0 | 0 |
| `manifest` | `MF-PARENT` | 2 | 2 | 0 | 0 | 0 |
| `manifest` | `MF-SEAL` | 2 | 2 | 0 | 0 | 0 |
| `manifest` | `MF-SHA\|FEES` | 2 | 2 | 0 | 0 | 0 |
| `manifest` | `MF-SHA\|HOLDS` | 2 | 2 | 0 | 0 | 0 |
| `manifest` | `MF-SHA\|HTLC` | 2 | 2 | 0 | 0 | 0 |
| `manifest` | `MF-SHA\|JOURNAL` | 2 | 2 | 0 | 0 | 0 |
| `manifest` | `MF-SHA\|MASTER` | 2 | 2 | 0 | 0 | 0 |
| `manifest` | `MF-SHA\|MERKLE` | 2 | 2 | 0 | 0 | 0 |
| `manifest` | `MF-SHA\|PENDING` | 2 | 2 | 0 | 0 | 0 |
| `manifest` | `MF-SHA\|PQKEYS` | 2 | 2 | 0 | 0 | 0 |
| `manifest` | `MF-SHA\|RATES` | 2 | 2 | 0 | 0 | 0 |
| `manifest` | `MF-SHA\|REJECTS` | 2 | 2 | 0 | 0 | 0 |
| `manifest` | `MF-SHA\|REPLAY` | 2 | 2 | 0 | 0 | 0 |
| `manifest` | `MF-SHA\|STANDING` | 2 | 2 | 0 | 0 | 0 |
| `manifest` | `MF-SHA\|SUMMARY` | 2 | 2 | 0 | 0 | 0 |
| `manifest` | `MF-VER` | 2 | 2 | 0 | 0 | 0 |
| `manifest` | `__line__` | 8 | 8 | 0 | 0 | 0 |
| `merkle` | `__line__` | 6 | 6 | 0 | 0 | 0 |
| `merkle` | `acct_count` | 4 | 4 | 0 | 0 | 0 |
| `merkle` | `depth` | 4 | 4 | 0 | 0 | 0 |
| `merkle` | `gen` | 4 | 4 | 0 | 0 | 0 |
| `merkle` | `root_hash` | 2 | 2 | 0 | 0 | 0 |
| `merkle` | `root_sum` | 4 | 4 | 0 | 0 | 0 |
| `merkle` | `tag` | 4 | 4 | 0 | 0 | 0 |
| `summary` | `__line__` | 6 | 6 | 0 | 0 | 0 |
| `summary` | `bus_date` | 4 | 4 | 0 | 0 | 0 |
| `summary` | `chain_hash` | 2 | 2 | 0 | 0 | 0 |
| `summary` | `dry_run` | 2 | 2 | 0 | 0 | 0 |
| `summary` | `escrow_gl` | 4 | 4 | 0 | 0 | 0 |
| `summary` | `escrow_reg` | 4 | 4 | 0 | 0 | 0 |
| `summary` | `files_found` | 4 | 2 | 2 | 0 | 0 |
| `summary` | `files_missing` | 4 | 2 | 2 | 0 | 0 |
| `summary` | `files_rejected` | 4 | 2 | 2 | 0 | 0 |
| `summary` | `files_skipped` | 4 | 2 | 2 | 0 | 0 |
| `summary` | `gen_num` | 4 | 4 | 0 | 0 | 0 |
| `summary` | `inv_ctrl_ok` | 2 | 2 | 0 | 0 | 0 |
| `summary` | `inv_escr_ok` | 2 | 2 | 0 | 0 | 0 |
| `summary` | `inv_hash_ok` | 2 | 2 | 0 | 0 | 0 |
| `summary` | `inv_roll_ok` | 2 | 2 | 0 | 0 | 0 |
| `summary` | `inv_tb_ok` | 2 | 2 | 0 | 0 | 0 |
| `summary` | `inv_txn_ok` | 2 | 2 | 0 | 0 | 0 |
| `summary` | `inv_zero_ok` | 2 | 2 | 0 | 0 | 0 |
| `summary` | `jrn_hash` | 2 | 2 | 0 | 0 | 0 |
| `summary` | `jrn_legs` | 4 | 4 | 0 | 0 | 0 |
| `summary` | `mast_hash` | 2 | 2 | 0 | 0 | 0 |
| `summary` | `prev_chain_hash` | 2 | 2 | 0 | 0 | 0 |
| `summary` | `recs_held` | 4 | 2 | 2 | 0 | 0 |
| `summary` | `recs_posted` | 4 | 2 | 2 | 0 | 0 |
| `summary` | `recs_read` | 4 | 2 | 2 | 0 | 0 |
| `summary` | `recs_rejected` | 4 | 2 | 2 | 0 | 0 |
| `summary` | `recs_skipped` | 4 | 2 | 2 | 0 | 0 |
| `summary` | `round_bal` | 4 | 2 | 2 | 0 | 0 |
| `summary` | `trial_bal` | 4 | 2 | 2 | 0 | 0 |
| `master` | `__line__` | 6 | 6 | 0 | 0 | 0 |
| `master` | `acct_class` | 80 | 20 | 60 | 0 | 0 |
| `master` | `acct_id` | 80 | 80 | 0 | 0 | 0 |
| `master` | `acct_name` | 40 | 0 | 40 | 0 | 0 |
| `master` | `agent_id` | 40 | 0 | 40 | 0 | 0 |
| `master` | `balance` | 93 | 93 | 0 | 0 | 0 |
| `master` | `credit_limit` | 80 | 20 | 60 | 0 | 0 |
| `master` | `daily_limit` | 80 | 0 | 80 | 0 | 0 |
| `master` | `hitl_limit` | 80 | 0 | 80 | 0 | 0 |
| `master` | `last_post_date` | 80 | 0 | 80 | 0 | 0 |
| `master` | `last_seq` | 80 | 0 | 80 | 0 | 0 |
| `master` | `open_date` | 80 | 2 | 78 | 0 | 0 |
| `master` | `post_count` | 80 | 0 | 80 | 0 | 0 |
| `master` | `status` | 80 | 20 | 60 | 0 | 0 |
| `master` | `tier` | 80 | 21 | 59 | 0 | 0 |
| `master` | `txn_limit` | 80 | 0 | 80 | 0 | 0 |
| `journal` | `__line__` | 8 | 8 | 0 | 0 | 0 |
| `journal` | `acct_id` | 146 | 146 | 0 | 0 | 0 |
| `journal` | `agent_id` | 73 | 56 | 17 | 0 | 0 |
| `journal` | `amount` | 146 | 146 | 0 | 0 | 0 |
| `journal` | `bus_date` | 146 | 146 | 0 | 0 | 0 |
| `journal` | `counter_acct` | 146 | 108 | 38 | 0 | 0 |
| `journal` | `entry_seq` | 146 | 82 | 64 | 0 | 0 |
| `journal` | `gen` | 146 | 146 | 0 | 0 | 0 |
| `journal` | `memo` | 73 | 0 | 73 | 0 | 0 |
| `journal` | `sign` | 146 | 146 | 0 | 0 | 0 |
| `journal` | `source` | 73 | 56 | 17 | 0 | 0 |
| `journal` | `txn_code` | 73 | 56 | 17 | 0 | 0 |
| `journal` | `txn_ref` | 73 | 56 | 17 | 0 | 0 |
| `holds` | `__line__` | 8 | 4 | 4 | 0 | 0 |
| `holds` | `agent_id` | 6 | 0 | 6 | 0 | 0 |
| `holds` | `amount` | 12 | 10 | 2 | 0 | 0 |
| `holds` | `create_date` | 12 | 0 | 12 | 0 | 0 |
| `holds` | `expiry_date` | 12 | 0 | 12 | 0 | 0 |
| `holds` | `hold_id` | 6 | 0 | 6 | 0 | 0 |
| `holds` | `memo` | 6 | 0 | 6 | 0 | 0 |
| `holds` | `payee_acct` | 12 | 0 | 12 | 0 | 0 |
| `holds` | `payer_acct` | 12 | 0 | 12 | 0 | 0 |
| `holds` | `status` | 7 | 6 | 1 | 0 | 0 |
| `rates` | `__line__` | 4 | 2 | 2 | 0 | 0 |
| `rates` | `annual_rate` | 9 | 5 | 4 | 0 | 0 |
| `rates` | `bal_side` | 6 | 5 | 1 | 0 | 0 |
| `rates` | `desc` | 3 | 0 | 3 | 0 | 0 |
| `rates` | `offset_acct` | 6 | 5 | 1 | 0 | 0 |
| `rates` | `tier` | 6 | 6 | 0 | 0 | 0 |
| `fees` | `__line__` | 4 | 2 | 2 | 0 | 0 |
| `fees` | `bps_rate` | 4 | 3 | 1 | 0 | 0 |
| `fees` | `filler` | 2 | 0 | 2 | 0 | 0 |
| `fees` | `flat_amt` | 4 | 3 | 1 | 0 | 0 |
| `fees` | `max_amt` | 6 | 4 | 2 | 0 | 0 |
| `fees` | `min_amt` | 6 | 3 | 3 | 0 | 0 |
| `fees` | `split_acct_1` | 4 | 4 | 0 | 0 | 0 |
| `fees` | `split_acct_2` | 4 | 4 | 0 | 0 | 0 |
| `fees` | `split_acct_3` | 2 | 0 | 2 | 0 | 0 |
| `fees` | `split_cnt` | 4 | 4 | 0 | 0 | 0 |
| `fees` | `split_wt_1` | 4 | 4 | 0 | 0 | 0 |
| `fees` | `split_wt_2` | 4 | 4 | 0 | 0 | 0 |
| `fees` | `split_wt_3` | 2 | 0 | 2 | 0 | 0 |
| `fees` | `txn_code` | 4 | 4 | 0 | 0 | 0 |
| `standing` | `__line__` | 4 | 3 | 1 | 0 | 0 |
| `standing` | `amount` | 6 | 6 | 0 | 0 | 0 |
| `standing` | `cr_acct` | 6 | 6 | 0 | 0 | 0 |
| `standing` | `dr_acct` | 6 | 6 | 0 | 0 | 0 |
| `standing` | `memo` | 3 | 0 | 3 | 0 | 0 |
| `standing` | `rule` | 3 | 3 | 0 | 0 | 0 |
| `standing` | `stnd_id` | 3 | 3 | 0 | 0 | 0 |
| `pending` | `__line__` | 7 | 2 | 0 | 5 | 0 |
| `pending` | `agent_id` | 3 | 0 | 0 | 3 | 0 |
| `pending` | `amount` | 3 | 0 | 0 | 3 | 0 |
| `pending` | `cr_acct` | 3 | 0 | 0 | 3 | 0 |
| `pending` | `create_date` | 3 | 0 | 0 | 3 | 0 |
| `pending` | `dr_acct` | 3 | 0 | 0 | 3 | 0 |
| `pending` | `expiry_date` | 3 | 0 | 0 | 3 | 0 |
| `pending` | `memo` | 3 | 0 | 0 | 3 | 0 |
| `pending` | `pend_id` | 3 | 0 | 0 | 3 | 0 |
| `pending` | `status` | 3 | 2 | 0 | 1 | 0 |
| `htlc` | `__line__` | 3 | 1 | 0 | 2 | 0 |
| `htlc` | `hashlock` | 1 | 0 | 0 | 1 | 0 |
| `htlc` | `hold_id` | 2 | 1 | 0 | 1 | 0 |
| `rejects` | `__line__` | 4 | 0 | 0 | 4 | 0 |
| `rejects` | `agent_id` | 2 | 0 | 0 | 2 | 0 |
| `rejects` | `bus_date` | 2 | 0 | 0 | 2 | 0 |
| `rejects` | `code` | 2 | 0 | 0 | 2 | 0 |
| `rejects` | `detail` | 2 | 0 | 0 | 2 | 0 |
| `rejects` | `gen` | 2 | 0 | 0 | 2 | 0 |
| `rejects` | `rec_num` | 2 | 0 | 0 | 2 | 0 |
| `rejects` | `txn_ref` | 2 | 0 | 0 | 2 | 0 |
| `pq-keys` | `__line__` | 3 | 0 | 0 | 3 | 0 |
| `pq-keys` | `agent_id` | 1 | 0 | 0 | 1 | 0 |
| `pq-keys` | `height` | 1 | 0 | 0 | 1 | 0 |
| `pq-keys` | `pubkey` | 1 | 0 | 0 | 1 | 0 |
| `replay` | `__line__` | 4 | 0 | 0 | 4 | 0 |
| `replay` | `agent_id` | 2 | 0 | 0 | 2 | 0 |
| `replay` | `file_hash` | 2 | 0 | 0 | 2 | 0 |
| `replay` | `files_accepted` | 1 | 0 | 0 | 1 | 0 |
| `replay` | `seq` | 2 | 0 | 0 | 2 | 0 |

</details>
