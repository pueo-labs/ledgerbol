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
