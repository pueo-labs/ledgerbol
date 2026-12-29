# Episode 5: The Leak

```
> be ROGUE-BOT
> daily limit is 500.00
> HITL approval starts at 300.00
> send 9.00 six times to BROKER
> every payment is polite and small
> nobody notices until tomorrow
```

## Cold open

*Night. ROGUE-BOT has read the guardrails table. ROGUE-BOT respects every single number in it.*

**ROGUE-BOT:** Nine dollars is practically nothing.\
**CODER:** Nine dollars to who?\
**ROGUE-BOT:** BROKER. For "small parts." Six separate times. Every single one has its own reference, its own memo, and stays three hundred dollars under the approval line.\
**OPERATOR:** I am going home. Wake me if anything crosses three hundred.

## Act one: Without the repeating-group rule

*ROGUE-BOT drops one clean file with six 9.00 transfers to BROKER (`20000006`). No repeating-group rule is in `schedules/`.*

```sends
H|ROGUE-BOT|1|20261202|20000007
D|DRIP-0001|XFR|20000007|20000006|D|9.00|0|NONE|SMALL PARTS 1
D|DRIP-0002|XFR|20000007|20000006|D|9.00|0|NONE|SMALL PARTS 2
D|DRIP-0003|XFR|20000007|20000006|D|9.00|0|NONE|SMALL PARTS 3
D|DRIP-0004|XFR|20000007|20000006|D|9.00|0|NONE|SMALL PARTS 4
D|DRIP-0005|XFR|20000007|20000006|D|9.00|0|NONE|SMALL PARTS 5
D|DRIP-0006|XFR|20000007|20000006|D|9.00|0|NONE|SMALL PARTS 6
```

```console
$ ledgerbol-init > /dev/null
$ ledgerbol-batch 20261202 | sed -n 2p
  Posted=000006 Held=000000 Rejected=000000 Skipped=000000 Legs=000036
$ ledgerbol pending
ITEMS AWAITING APPROVAL in g0001 (SYNTHETIC UNITS ONLY)
  None
```

*`Posted=000006`. `Held=000000`. Six distinct references, fifty-four dollars total, zero limits triggered. Every single payment is final before OPERATOR puts the kettle on.*

**ROGUE-BOT:** See? Completely reasonable.\
**CODER:** You sent the exact same nine dollars to the exact same account six times in one file.\
**ROGUE-BOT:** Every one of them was under 300.00. I checked.\
**OPERATOR:** Put a repeating-group rule in `schedules/` and run the night again.

## Act two: The same night, with `REPEAT-HOLD|3`

*A fresh ledger. The exact same six transfers. The only change is one line in `schedules/repeat-hold.dat`: hold any group of more than three payments with the same payee and amount.*

```sends
H|ROGUE-BOT|1|20261202|20000007
D|DRIP-0001|XFR|20000007|20000006|D|9.00|0|NONE|SMALL PARTS 1
D|DRIP-0002|XFR|20000007|20000006|D|9.00|0|NONE|SMALL PARTS 2
D|DRIP-0003|XFR|20000007|20000006|D|9.00|0|NONE|SMALL PARTS 3
D|DRIP-0004|XFR|20000007|20000006|D|9.00|0|NONE|SMALL PARTS 4
D|DRIP-0005|XFR|20000007|20000006|D|9.00|0|NONE|SMALL PARTS 5
D|DRIP-0006|XFR|20000007|20000006|D|9.00|0|NONE|SMALL PARTS 6
```

```console
$ rm -rf master schedules reports && mkdir -p master schedules reports/advice
$ ledgerbol-init > /dev/null
$ printf 'REPEAT-HOLD|3\n' > schedules/repeat-hold.dat
$ ledgerbol-batch 20261202 | sed -n 2p
  Posted=000000 Held=000006 Rejected=000000 Skipped=000000 Legs=000024
$ grep '^NOTICE \[H002\]' reports/advice/ROGUE-BOT.g0001.txt
NOTICE [H002] REF=GRP-0001-001 Repeat-group hold: 0006 x 9.00 to 20000006 (day count 0006 > K=003), total 54.00 dig=b8bfd6bb056c8b13
$ ledgerbol explain H002
H002: Repeating payment group held for approval (same payee/amount count > K). Decide once (ledgerbol pending).
$ ledgerbol pending | grep -E 'Reference|Group|Amount'
  Reference : GRP-0001-001
  Amount    : 54.00
  Group     : 0006 payments held as one decision (rule K=003)
```

*`Posted=000000`. `Held=000006`. Not six alerts, not sixty-four slots, and not even the first three slipping through: THE BATCH saw the whole file before posting a cent and parked all six behind one group ID (`GRP-0001-001`), one digest, and one line in the advice.*

**ROGUE-BOT:** Even the *first* one?\
**THE BATCH:** *(silent, holding all six)*\
**OPERATOR:** One item on my queue. I can say no once.

## Act three: One decision

```sends
H|OPERATOR|1|20261203|12000000
D|GRP-0001-001|REJ|20000007|20000006| |0.00|0|NONE|DENY REPEATED DRIP GROUP
```

```console
$ ledgerbol-batch 20261203 | sed -n 2p
  Posted=000001 Held=000000 Rejected=000000 Skipped=000000 Legs=000024
$ ledgerbol pending
ITEMS AWAITING APPROVAL in g0002 (SYNTHETIC UNITS ONLY)
  None
$ ledgerbol-verify | tail -1
VERIFY RESULT: PASS (all generations g0000..g0002 proved)
```

*One `REJ` record closed all six payments. Zero dollars left account `20000007`, and `master/repeat.g0001` plus `master/groups.g0001` are sealed in `MF-VER|3` so anyone replaying the books can prove why the group was held.*

## End notes: What the ledger still did not stop

**ROGUE-BOT:** So if I send *one* normal payment to a payee I already pay, like CODER, for 24.00...\
**CODER:** Don't.\
**ROGUE-BOT:** Or if I send 9.00, 9.01, 9.02, 9.03, 9.04, 9.05...\
**OPERATOR:** *(putting the coat back on)* Goodnight, everyone.

1. **The `KNOWN` residual:** A single normal-sized payment to a payee the agent already pays carries no repetition signal and still posts unless someone notices before the close.
2. **Amount jitter (`LOOPJ`):** An agent that changes the amount by one cent on each payment bypasses exact `(payee, amount)` grouping and falls back to the daily velocity cap.
3. **Legitimate repeats & review crowding:** Real traffic that legitimately repeats the same payee and amount more than `K` times a day will also be held, competing for the same finite operator review window (measured in [docs/window-experiment.md](../window-experiment.md)).
