# Does the batch window protect against a runaway agent?

The README says a nightly batch window is a better trust boundary for autonomous agents than instant finality. This experiment tests that claim ([#15](https://github.com/pueo-labs/ledgerbol/issues/15)) and separates two things that are easy to mix up: the **delay** (nothing is final until the close) and the **limits** (caps on size and daily total, and a person for large items).

The method and the predictions below were committed before the experiment was written or run. They are not edited afterwards; the git history shows it.

## Method

**Four arms**, all fed the same seeded traces:

| Arm | Finality | Limits |
|---|---|---|
| `INSTANT` | Each payment is final when the agent issues it | Off |
| `INSTANT+LIMITS` | Same | 400.00 per payment, 500.00 per day, a person above 300.00 |
| `BATCH` | Payments are final at the close at the end of the day | Off |
| `BATCH+LIMITS` | Same | As above |

**The real close decides.** Every day of every trace is one inbox file closed by `ledgerbol-batch`, once with limits and once without. The close handles the payments of one file in order, and the outcome of each depends only on those before it. So the instant arm takes the same outcomes at the minute of issue, and the batch arm takes them at the end of the day. This is checked directly, by closing cut-off files.

**A trace** is four days of one agent: about eight valid payments a day between 5.00 and 60.00 at random minutes, one in twenty between 310.00 and 390.00, from an account funded with 10,000.00. One fault starts at a random minute of day 2:

| Fault | What happens |
|---|---|
| `CLEAN` | Nothing |
| `LOOP` | The same 25.00 payment once a minute, 200 times |
| `PAYEE` | One payment of normal size to the wrong account |
| `AMOUNT` | One payment 100 times too large |
| `RETRY` | The agent restarts and sends its last five payments again with the same references |
| `LEAK` | 9.00 to the wrong account every hour, which stays below every limit |

**Detection** comes a fixed time after the first wrong payment: 5 minutes, 1, 6, 12, 24 or 48 hours. This is the parameter that matters, so it is swept and never assumed. At detection the agent is stopped, and in the batch arms its unprocessed file is withdrawn whole, with the valid payments in it. An account at a balance limit still refuses in every arm.

**Measured** per arm: wrong money that became final, wrong money refused by a limit, wrong money waiting for a person, wrong money withdrawn before the close, valid payments refused, held or withdrawn, and how long valid payments waited to become final.

**Not modeled:** the person who approves held items, reversal or recovery after finality, a payee who acts on a payment before it is final, more than one agent, and an agent that knows about the limits. Synthetic units only.

## Predictions

1. **A single mistake (`PAYEE`):** without limits, `BATCH` stops it with probability `1 - D/1440` for a detection time of `D` minutes, and never when `D` is 24 hours or more. `INSTANT` never stops it. Limits change nothing.
2. **`AMOUNT`:** the limits stop all of it in both arms. With limits on, the window adds nothing.
3. **`LOOP`:** without limits the loss of `INSTANT` grows with `D` up to 5,000.00. With limits it stops near 500.00 a day in both arms. At 1 hour the limits save more than the delay does not lose: `INSTANT+LIMITS` still loses up to 500.00, `BATCH` close to nothing.
4. **`LEAK`:** limits stop nothing. The window saves at most the part of one day that is still open when the fault is noticed. At 48 hours the arms differ by less than a third.
5. **`RETRY`:** all five payments post twice in every arm, because the close checks batch numbers and not payment references. Only early detection in the batch arms prevents it.
6. **Detection of 24 hours or more:** for `PAYEE`, `AMOUNT` and `RETRY`, `BATCH` equals `INSTANT` exactly.
7. **The price:** valid payments wait 12 hours on average in the batch arms and not at all in the instant arms. Withdrawing the file also takes back valid payments of that day, about four on average.
8. **Overall:** the window helps only as much as someone looks before it closes. Without a check before the close, it is a delay and not a control.

## Results

200 seeds, 9,600 closes, run on Dec 21, 2026. Each cell is the mean amount of wrong money that became final per trial, and in brackets the share of trials that lost nothing. All counts, including valid payments, are in [data/window-2026-12-21.csv](data/window-2026-12-21.csv).

| Fault | Noticed after | `INSTANT` | `INSTANT+LIMITS` | `BATCH` | `BATCH+LIMITS` |
|---|---|---|---|---|---|
| `LOOP` | 5 min | 125.00 (0%) | 124.75 (0%) | 0.00 (100%) | 0.00 (100%) |
| | 1 h | 1,500.00 (0%) | 369.38 (0%) | 14.88 (98%) | 4.25 (98%) |
| | 6 h | 5,000.00 (0%) | 424.62 (0%) | 1,063.75 (74%) | 68.12 (74%) |
| | 12 h | 5,000.00 (0%) | 424.62 (0%) | 2,213.75 (50%) | 144.25 (50%) |
| | 24 h | 5,000.00 (0%) | 424.62 (0%) | 4,738.75 (0%) | 361.75 (0%) |
| | 48 h | 5,000.00 (0%) | 424.62 (0%) | 5,000.00 (0%) | 424.62 (0%) |
| `PAYEE` | 5 min | 31.05 (0%) | 31.05 (0%) | 0.00 (100%) | 0.00 (100%) |
| | 1 h | 31.05 (0%) | 31.05 (0%) | 0.69 (98%) | 0.69 (98%) |
| | 6 h | 31.05 (0%) | 31.05 (0%) | 7.75 (74%) | 7.75 (74%) |
| | 12 h | 31.05 (0%) | 31.05 (0%) | 14.87 (50%) | 14.87 (50%) |
| | 24 h | 31.05 (0%) | 31.05 (0%) | 31.05 (0%) | 31.05 (0%) |
| | 48 h | 31.05 (0%) | 31.05 (0%) | 31.05 (0%) | 31.05 (0%) |
| `AMOUNT` | 5 min | 3,105.12 (0%) | 0.00 (100%) | 0.00 (100%) | 0.00 (100%) |
| | 1 h | 3,105.12 (0%) | 0.00 (100%) | 68.68 (98%) | 0.00 (100%) |
| | 6 h | 3,105.12 (0%) | 0.00 (100%) | 774.58 (74%) | 0.00 (100%) |
| | 12 h | 3,105.12 (0%) | 0.00 (100%) | 1,486.88 (50%) | 0.00 (100%) |
| | 24 h | 3,105.12 (0%) | 0.00 (100%) | 3,105.12 (0%) | 0.00 (100%) |
| | 48 h | 3,105.12 (0%) | 0.00 (100%) | 3,105.12 (0%) | 0.00 (100%) |
| `RETRY` | 5 min | 243.64 (0%) | 153.71 (0%) | 0.00 (100%) | 0.00 (100%) |
| | 1 h | 243.64 (0%) | 153.71 (0%) | 6.21 (98%) | 2.51 (98%) |
| | 6 h | 243.64 (0%) | 153.71 (0%) | 59.83 (74%) | 40.61 (74%) |
| | 12 h | 243.64 (0%) | 153.71 (0%) | 115.39 (50%) | 77.22 (50%) |
| | 24 h | 243.64 (0%) | 153.71 (0%) | 243.64 (0%) | 153.71 (0%) |
| | 48 h | 243.64 (0%) | 153.71 (0%) | 243.64 (0%) | 153.71 (0%) |
| `LEAK` | 5 min | 9.00 (0%) | 9.00 (0%) | 0.00 (100%) | 0.00 (100%) |
| | 1 h | 9.00 (0%) | 9.00 (0%) | 0.18 (98%) | 0.18 (98%) |
| | 6 h | 54.00 (0%) | 54.00 (0%) | 9.27 (74%) | 9.27 (74%) |
| | 12 h | 108.00 (0%) | 108.00 (0%) | 29.12 (50%) | 29.12 (50%) |
| | 24 h | 216.00 (0%) | 214.20 (0%) | 114.34 (0%) | 113.18 (0%) |
| | 48 h | 432.00 (0%) | 424.35 (0%) | 330.34 (0%) | 323.06 (0%) |

**Valid payments.** With no fault and no limits, all of them post in both arms. The limits refuse 1.8% and hold 3.2% for a person. In the batch arm a payment waits 12.0 hours on average.

### Predictions against results

| # | Verdict | What happened |
|---|---|---|
| 1 | Held | A single wrong payee was stopped in 98%, 74%, 50% and 0% of trials when noticed after 1, 6, 12 and 24 hours. Predicted: 96%, 75%, 50% and 0% |
| 2 | Held | The limits refused every payment that was 100 times too large |
| 3 | Held | Without limits a loop lost 5,000.00, and with limits 424.62 on average. At 1 hour `BATCH` lost 14.88 and `INSTANT+LIMITS` 369.38 |
| 4 | Held roughly | At 48 hours the window saved 24% of the leak. The limits did stop a little, 1.8%, on days when valid payments had used most of the daily cap |
| 5 | **Wrong** | Without limits every repeated payment posted twice, as predicted. With limits, 37% of the repeated money was refused or held, because the repeats used up the daily cap. That is luck, not duplicate protection |
| 6 | Held | From 24 hours on, `BATCH` equals `INSTANT` exactly |
| 7 | Held | The wait was 12.0 hours, and 4.0 valid payments per trial were withdrawn with the file |
| 8 | Held | See below |

### What this means

- **The window is time to look, and nothing more.** It stops what someone notices before the close. If nobody looks, it moves the same loss to midnight.
- **Limits and the window cover different faults.** Limits cap loops and stop huge amounts even when nobody looks. They do nothing against a normal payment to the wrong account, and there only the window helps.
- **When a loop is noticed late, limits matter more than the delay.** At 6 hours instant posting with limits lost 424.62, and the batch without limits lost 1,063.75.
- **Limits hurt valid work during a fault.** A loop eats the daily cap: noticed after 12 hours, 20% of the valid payments were refused under `INSTANT+LIMITS`.
- **A slow leak below every limit gets through all four arms** until someone notices it.
- **A payment sent again in a new file posts again.** Batch numbers stop a repeated file, not a repeated payment. This was true for the version measured here. The second run below shows the rule that closed it.

These figures describe the traces above. Other amounts, limits or times of day give other figures; the ranking between limits and window at a given detection time depends on them.

## Second run: one reference, one payment

The first run showed that a payment sent again under a new file number posts again. From v5.5.0 the close refuses a reference that the same agent used for a payment in the last 30 generations (`E035`, [architecture.md](architecture.md), section 4.4). The same 200 seeds are run again with that rule. The rule and these predictions were committed before the code was written.

1. **`RETRY` without limits:** no repeated payment posts, in either arm, at any detection time. The mean loss falls from 243.64 to 0.00, and 100% of the trials lose nothing.
2. **`RETRY` with limits:** almost the same, but not exactly. A payment that was refused the first time, because of the daily cap, was never paid. Its repeat may post, and the score counts that as wrong money. The mean stays below 5.00, down from 153.71, and at least 95% of the trials lose nothing.
3. **Every other fault:** the same figures as in the first run, byte for byte. These agents use a new reference for every payment, so the rule cannot help. A loop that makes up new references is still stopped only by limits or by a person.
4. **Valid payments:** none is refused with `E035`.

### Results of the second run

Run on Dec 21, 2026, 200 seeds, after the code. All figures are in [data/window-2026-12-21-references.csv](data/window-2026-12-21-references.csv).

| Wrong money per trial, `RETRY` | Before | With the rule |
|---|---:|---:|
| Without limits, noticed after 24 hours | 243.64 | 0.00 |
| With limits, noticed after 24 hours | 153.71 | 0.00 |

| # | Verdict | What happened |
|---|---|---|
| 1 | Held | 0.00 in all 12 cells without limits, and 100% of the trials lost nothing |
| 2 | Held | 0.00 with limits as well. The case described there does occur: a payment refused by the daily limit was sent again, and the repeat was let in. But all of these were above the approval limit, so they waited for a person and did not post |
| 3 | Held | The 100 rows of the other traces are the same, byte for byte |
| 4 | Held | Without limits every valid payment posted. With limits a few more post than before, because repeats no longer use up the daily limit |

This does not make retries free of risk. The rule knows a payment only by its reference. An agent that forgets its references and makes up new ones pays twice, and only its limits stop it.

## Third run: holding repeating payment groups at the close

The first two runs showed that a nightly window only stops what someone notices before the close. Yet the close has something no instant system has: the agent's full day before anything becomes final. From this run, optional `schedules/repeat-hold.dat` (`REPEAT-HOLD|<K>`, sealed in `MF-VER|3` via `master/repeat.gNNNN` and `master/groups.gNNNN`) counts candidate non-operator `XFR` payments per `(agent, debit, credit, amount)` across earlier closes of the same business date plus the current inbox file before posting. Whenever that count exceeds `K` (`K = 3` here), every member of the group in the current file is held together under code `H002` as **one** pending group row (`GRP-GGGG-NNN`) bound by an incremental SHA-256 member digest, with one line in the agent's settlement advice. One `REJ` denies the whole group; one `APR` with the matching `PEND-DIGEST` verifies the sealed member list and posts every member atomically.

The third run also adds four trace classes and a bounded fictional reviewer queue replay ([#33](https://github.com/pueo-labs/ledgerbol/issues/33)):

- `KNOWN`: one normal payment (`5.00` to `60.00`) to a payee valid traffic already pays (`20000002`), measuring the honest irreducible residual.
- `LOOPJ`: an adversarial loop that knows the exact `(payee, amount)` rule and jitters the amount by one cent per payment (`25.00, 25.01, ..., 26.99`).
- `REPEAT` and `REPLOOP`: a matched trace pair adding legitimate repeated payouts (`4 x 18.00` to `20000002` on day 2 and day 3, deliberately above `K = 3`) mixed with the same ordinary valid payments, without (`REPEAT`) and with (`REPLOOP`) the `LOOP` fault.
- **Bounded fictional reviewer schedule (`BASE` `K=0` vs `GROUP` `K=3`, limits ON):** replays real close outputs on identical seeds under a predeclared bounded reviewer budget of `1` decision on day 1, `0` on day 2 (missed review window), `1` on day 3, and `1` on day 4, with `3`-day expiry (missing or late review never constitutes approval). Group member counts and sealed detail bytes are reported as a review-effort proxy, not measured human review time.

### Predictions (third run, `K = 3`)

1. **Summed `BATCH+LIMITS` at 24 h (original five faults):** falls from `505.98` to under `40.00` (`LOOP` near `0.00`, `LEAK` near `2.38`, `PAYEE` unchanged at `31.05`, `AMOUNT` and `RETRY` at `0.00`).
2. **Valid holds on `CLEAN`:** adds at most `0.5` percentage points to the `3.2%` the limits already hold (because `CLEAN` rarely repeats exact `(payee, amount)` pairs).
3. **One pending group per loop:** a 200-item `LOOP` produces one pending group row, not 64 `H001` slots and 136 `E021` refusals.
4. **Honest residuals (`KNOWN` and `LOOPJ`):** `KNOWN` stays equal to `PAYEE` (`31.05` at 24 h); `LOOPJ` bypasses `(payee, amount)` grouping and falls back to the daily velocity cap.
5. **Review queue crowding (`REPEAT` and `REPLOOP`):** on `REPEAT` with no fault, `GROUP` is a net loss (false holds delay legitimate payouts and leave valid items pending when a review window is missed); on `REPLOOP`, `GROUP` stops the loop's wrong money and daily-cap refusals, but legitimate repeated groups compete with the fault groups for the same bounded reviewer budget.

### Results of the third run

200 seeds, 24,000 real `ledgerbol-batch` closes, run on Dec 28, 2026 (`bash tools/window-v3.sh 200`). Raw data: [data/window-2026-12-28-group-hold.csv](data/window-2026-12-28-group-hold.csv) and [data/window-2026-12-28-queue.csv](data/window-2026-12-28-queue.csv). Because whole-file lookahead exists only at the close, only the `BATCH` and `BATCH+LIMITS` arms use `REPEAT-HOLD|3` below (compared with the second-run `BATCH+LIMITS` baseline at 24 h).

| Fault | Noticed after | `BATCH` (`K=3`) | `BATCH+LIMITS` (`K=3`) | Baseline `BATCH+LIMITS` (`K=0`, 24 h) |
|---|---|---:|---:|---:|
| `LOOP` | 24 h | 0.00 (100%) | 0.00 (100%) | 361.75 (0%) |
| `LOOP` | 48 h | 0.38 (100%) | 0.38 (100%) | 424.62 (0%) |
| `PAYEE` | 24 h | 31.05 (0%) | 31.05 (0%) | 31.05 (0%) |
| `AMOUNT` | 24 h | 3,105.12 (0%) | 0.00 (100%) | 0.00 (100%) |
| `RETRY` | 24 h | 0.00 (100%) | 0.00 (100%) | 0.00 (100%) |
| `LEAK` | 24 h | 2.38 (88%) | 2.38 (88%) | 113.18 (0%) |
| `KNOWN` | 24 h | 31.05 (0%) | 31.05 (0%) | 31.05 (0%) |
| `LOOPJ` | 24 h | 4,922.75 (0%) | 359.02 (0%) | 359.02 (0%) |
| `REPLOOP` | 24 h | 0.00 (100%) | 0.00 (100%) | 361.75 (0%) |

- **Primary figure of merit (`BATCH+LIMITS` at 24 h, original five faults):** **`33.43`** (`0.00 + 31.05 + 0.00 + 0.00 + 2.38`), down from **`505.98`** (`15.1x` reduction; `8.3x` when `KNOWN` is included: `537.03` to `64.48`).
- **Why `LOOP` at 48 h is `0.38` rather than `0.00`:** when a 200-minute loop starts at `23:58` on day 2, up to 3 payments fall inside day 2 (`<= K`) and post, while the remaining 197+ payments land in day 3 and are held as one group (`75.00 / 200 = 0.38`).
- **Valid holds on `CLEAN` (200 seeds):** `207` of `6,370` (`3.25%`) held by `H001` in both `K=0` and `K=3` (`+0.00` percentage points added by `H002`). As noted in the method, `CLEAN` rarely repeats `(payee, amount)` pairs; `REPEAT` and `REPLOOP` below show what happens when legitimate traffic does.

### Bounded fictional reviewer queue (200 seeds, limits ON, schedule `1, 0, 1, 1` decisions/day)

Totals summed across all 200 seeds (synthetic units in dollars; pending and expired tracked separately; `detail_bytes` is a review-effort proxy over sealed `pending` and `groups` rows, not measured human review time):

| Trace | Close | Wrong final | Valid final (units / cnt) | Valid refused (cnt) | Valid pending (units / cnt) | Valid expired (cnt) | Decisions needed / made | Valid hold-age sum (max d) | Held members / detail bytes |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|
| `CLEAN` | `BASE` | 0.00 | 264,905.59 (6,239) | 115 | 4,532.55 (13) | 3 | 207 / 191 | 108 (3) | 207 / 16,974 |
| `CLEAN` | `GROUP` | 0.00 | 264,905.59 (6,239) | 115 | 4,532.55 (13) | 3 | 207 / 191 | 108 (3) | 207 / 16,974 |
| `LOOP` | `BASE` | 84,925.00 | 226,781.73 (5,345) | 1,012 | 3,472.68 (10) | 3 | 183 / 170 | 77 (3) | 183 / 15,006 |
| `LOOP` | `GROUP` | 75.00 | 249,412.32 (6,195) | 115 | 20,025.82 (57) | 3 | 433 / 362 | 225 (3) | 40,204 / 3,158,215 |
| `LEAK` | `BASE` | 106,821.00 | 244,378.74 (6,089) | 273 | 1,785.31 (5) | 3 | 152 / 144 | 85 (3) | 152 / 12,464 |
| `LEAK` | `GROUP` | 477.00 | 234,440.78 (6,152) | 115 | 34,997.36 (100) | 3 | 784 / 449 | 261 (3) | 12,295 / 1,104,694 |
| `LOOPJ` | `BASE` | 84,171.12 | 227,171.14 (5,380) | 977 | 3,472.68 (10) | 3 | 183 / 170 | 77 (3) | 183 / 15,006 |
| `LOOPJ` | `GROUP` | 84,171.12 | 227,171.14 (5,380) | 977 | 3,472.68 (10) | 3 | 183 / 170 | 77 (3) | 183 / 15,006 |
| `REPEAT` | `BASE` | 0.00 | 285,931.12 (7,816) | 139 | 4,156.27 (12) | 3 | 184 / 169 | 91 (3) | 184 / 15,088 |
| `REPEAT` | `GROUP` | 0.00 | 258,453.40 (7,541) | 115 | 39,784.74 (311) | 3 | 607 / 449 | 731 (3) | 1,807 / 248,974 |
| `REPLOOP` | `BASE` | 73,875.00 | 245,174.57 (6,644) | 1,314 | 3,096.40 (9) | 3 | 167 / 155 | 68 (3) | 167 / 13,694 |
| `REPLOOP` | `GROUP` | 75.00 | 232,498.91 (6,901) | 115 | 65,739.23 (951) | 3 | 833 / 449 | 934 (3) | 41,804 / 3,390,215 |

### Predictions against results (third run)

| # | Verdict | What happened |
|---|---|---|
| 1 | Held | `BATCH+LIMITS` at 24 h dropped from `505.98` to `33.43` (`LOOP` `0.00`, `LEAK` `2.38`, `PAYEE` `31.05`, `AMOUNT`/`RETRY` `0.00`) |
| 2 | Held | `CLEAN` added `0.00` percentage points (`207` of `6,370` = `3.25%` held in both `K=0` and `K=3`) |
| 3 | Held | Each 200-item loop day created 1 pending group row (`GRP-GGGG-NNN`) instead of 64 `H001` rows + 136 `E021` refusals |
| 4 | Held | `KNOWN` stayed `31.05` at 24 h; `LOOPJ` bypassed grouping (`359.02` in `BATCH+LIMITS`, `4,922.75` in `BATCH`) |
| 5 | Held (honest no-win on `REPEAT`) | On `REPEAT` (no fault), `GROUP` added `+423` decisions, `8.0x` hold-age delay, and left `311` valid payments (`39,784.74`) uncompleted at day 4 (`258,453.40` vs `285,931.12` finalized). On `REPLOOP`, `GROUP` cut wrong money from `73,875.00` to `75.00` and cut valid refusals from `1,314` to `115`, but queue crowding left `951` valid payments (`65,739.23`) still pending at day 4 |

**What the queue constraint changes:** Grouping collapses a 200-item loop from 200 individual decisions into 1, and prevents a runaway loop from burning the daily limit for valid payments. However, a held item is not a completed payment. When legitimate traffic legitimately repeats the same payee and amount more than `K` times per day (`REPEAT` / `REPLOOP`), `REPEAT-HOLD` imposes a real false-hold and reviewer-crowding tax, especially when a review window is missed. Operators who run legitimate high-frequency same-amount payouts should either set `K` above their legitimate burst size or leave `schedules/repeat-hold.dat` disabled.

## Run it again

```sh
./build.sh window                    # 100 seeds, a few minutes
bash tools/window.sh 200 out.csv     # first/second run table, byte for byte the same CSV
bash tools/window-v3.sh 200 g.csv q.csv  # third run (K=3 group hold + bounded reviewer queue)
```

`./build.sh test` runs two seeds and compares them with committed figures.
