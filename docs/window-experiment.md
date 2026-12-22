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

## Run it again

```sh
./build.sh window                    # 100 seeds, a few minutes
bash tools/window.sh 200 out.csv     # the table above, byte for byte the same CSV
```

`./build.sh test` runs two seeds and compares them with committed figures.
