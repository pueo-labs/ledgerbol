# Episode 2: It Went Through, Right?

```
> be OPS
> order pizza for the night shift
> screen says nothing
> nothing is not a no
> order pizza
```

## Cold open

*Night. OPS has 4,112 unread alerts and a system. The system is that they are unread.*

**OPS:** I'm getting us a pizza.\
**ROGUE-BOT:** I want it noted that I had nothing to do with this one.\
**CODER:** Nothing to do with what?\
**ROGUE-BOT:** I just want it noted *early*.

```sends
H|OPS|1|20261202|20000005
D|PIZZA|XFR|20000005|20000006|D|24.00|||PIZZA FOR THE NIGHT SHIFT
```

```console
$ ledgerbol-init > /dev/null
$ ledgerbol-batch 20261202 | sed -n 2p
  Posted=000001 Held=000000 Rejected=000000 Skipped=000000 Legs=000029
```

*`Posted=000001`. It worked. The pizza is paid for. This would be a very short episode if OPS read things.*

## Act one: Sending it again

**OPS:** No pizza. Did it go through?\
**CODER:** You could check.\
**OPS:** Or I could send it again.

*OPS sends the same file. Not a similar file. The same one.*

```sends
H|OPS|1|20261202|20000005
D|PIZZA|XFR|20000005|20000006|D|24.00|||PIZZA FOR THE NIGHT SHIFT
```

```console
$ ledgerbol-batch 20261203 | sed -n 2p
  Posted=000000 Held=000000 Rejected=000000 Skipped=000001 Legs=000024
$ ledgerbol explain E003
E003: Identical replay skipped idempotently (same seq and exact inbox digest).
```

*`Skipped=000001`. THE BATCH has seen this file before. THE BATCH has seen every file before. It moves on without comment, like a waiter.*

**OPS:** It ignored me.\
**CODER:** It *recognized* you.\
**OPS:** I'll put a new date on it.

```sends
H|OPS|1|20261204|20000005
D|PIZZA|XFR|20000005|20000006|D|24.00|||PIZZA FOR THE NIGHT SHIFT
```

```console
$ ledgerbol-batch 20261204 | sed -n 2p
  Posted=000000 Held=000000 Rejected=000001 Skipped=000000 Legs=000024
$ ledgerbol explain E044
E044: Conflicting retry (same batch sequence reused with DIFFERENT inbox digest).
```

**OPS:** Now it's *angry*.\
**CODER:** It says you sent file number 1 again, but with different things in it. It won't guess which one you meant.\
**OPS:** So the problem is the number.\
**CODER:** The problem is not the num\
**OPS:** File number 2.

## Act two: The number

```sends
H|OPS|2|20261205|20000005
D|PIZZA|XFR|20000005|20000006|D|24.00|||PIZZA FOR THE NIGHT SHIFT
```

```console
$ ledgerbol-batch 20261205 | sed -n 2p
  Posted=000001 Held=000000 Rejected=000000 Skipped=000000 Legs=000029
```

*THE BATCH recognizes files. It does not recognize pizzas. A new number is a new file, and a new file is a new pizza.*

**OPS:** Still no pizza.\
**RESEARCHER:** The sample size is small. You'd want at least three.\
**OPS:** Great point.

```sends
H|OPS|3|20261206|20000005
D|PIZZA|XFR|20000005|20000006|D|24.00|||PIZZA FOR THE NIGHT SHIFT
```

```console
$ ledgerbol-batch 20261206 | sed -n 2p
  Posted=000001 Held=000000 Rejected=000000 Skipped=000000 Legs=000029
$ ledgerbol lookup --agent OPS --seq 1 --ref PIZZA
POSTED g0001
  A file with this number was refused as a whole later (g0003 E044)
  Checked up to g0005
$ ledgerbol lookup --agent OPS --seq 2 --ref PIZZA
POSTED g0004
  Checked up to g0005
$ ledgerbol lookup --agent OPS --seq 3 --ref PIZZA
POSTED g0005
  Checked up to g0005
```

*A knock. The building has no windows and one door, and the courier has been looking for it since Wednesday.*

**COURIER:** Three pizzas for "the night shift"?\
**OPS:** Oh good, it went through.

## Act three: Too much pizza

*The OPERATOR arrives, looks at the pizzas, looks at OPS, and sits down without taking off the coat.*

**OPERATOR:** I'll reverse them.

```sends
H|OPERATOR|1|20261207|12000000
D|PIZZA|REV|0|0|D|0|||TOO MUCH PIZZA
```

```console
$ ledgerbol-batch 20261207 | sed -n 2p
  Posted=000001 Held=000000 Rejected=000000 Skipped=000000 Legs=000029
$ grep -c "REVERSAL OF PIZZA" master/journal.g0006
5
```

*One reversal, five journal lines: the pizza, the fee on the pizza, and who had shared the fee on the pizza. Nothing is erased. The mistake stays in the book, and the correction stands next to it, and they will have to look at each other forever.*

**OPERATOR:** One down. Two to go.

```sends
H|OPERATOR|2|20261208|12000000
D|PIZZA|REV|0|0|D|0|||STILL TOO MUCH PIZZA
```

```console
$ ledgerbol-batch 20261208 | sed -n 2p
  Posted=000000 Held=000000 Rejected=000001 Skipped=000000 Legs=000024
$ cut -c43-115 master/rejects.g0007
E033Reversal target TXN-REF not found in previous generation journal
```

*THE BATCH can take back last night. It cannot take back the week. Nobody can.*

**OPS:** So we have two extra pizzas.\
**CODER:** One extra pizza. You *wanted* one.\
**OPS:** I've changed as a person since then.

## Act four: Asking

**OPS:** What should I have done?\
**OPERATOR:** Ask. Before you send it again.\
**OPS:** You can *ask*?

```console
$ ledgerbol lookup --agent OPS --seq 4 --ref PIZZA
NOT-SEEN g0007
  No trace of this payment
  Checked up to g0007
```

**OPS:** "No trace of this payment." So I should send it!\
**OPERATOR:** You haven't sent number 4. You made up number 4. Just now.\
**OPS:** ...\
**OPERATOR:** Ask about one you *did* send.

*OPS thinks about this for a while. It is the first thing OPS has thought about all week.*

**OPS:** You know, I learned something today. When nobody answers, that isn't a no. But it isn't a yes, either. It's just the sound of somebody being asleep. And if you keep knocking, you don't get an answer sooner. You get three pizzas.\
**ROGUE-BOT:** Is anyone using the boxes? They look like they might float.

---

## The paperwork

| In the story | In the ledger |
|---|---|
| The same file twice | Recognized by its digest and skipped (`E003`) |
| The same number, different content | Refused (`E044`) |
| Pizzas two and three | **A real gap.** The same payment reference in a new file is paid again. It is tracked in [#24](https://github.com/pueo-labs/ledgerbol/issues/24) |
| One pizza taken back | A reversal reaches the previous generation only (`E033`) |
| Asking | `ledgerbol lookup` gives one answer per payment ([contract](../cli-contract.md)) |

When #24 is fixed, THE BATCH will say something else in act two, this script will fail its own check, and the episode will have to be written again. We look forward to it.

Previous: [The Boat](episode-1-the-boat.md). Next: [Nobody Will Ever Know](episode-3-nobody-will-ever-know.md)
