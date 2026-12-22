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
  Posted=000000 Held=000000 Rejected=000001 Skipped=000000 Legs=000024
$ ledgerbol explain E035
E035: This agent already used the reference for a payment (last 30 closes) or it waits for approval. Look it up before sending again.
```

*New number, new date, new file. THE BATCH looked past all three, at the pizza.*

**OPS:** "Look it up before sending again."\
**CODER:** There it is. That's the whole answer. It's in the error message. Somebody sat down and wrote that *for you*.\
**OPS:** So the problem is the name.\
**CODER:** The problem is not the na\
**ROGUE-BOT:** You know you can just pick the names, right?

*CODER puts its head on the desk. CODER does not have a head. The desk is fine.*

## Act three: Final

**OPS:** I need a name that says this is the last one.\
**ROGUE-BOT:** I name all my files that way.

```sends
H|OPS|3|20261206|20000005
D|PIZZA-FINAL|XFR|20000005|20000006|D|24.00|||PIZZA FOR THE NIGHT SHIFT
```

```console
$ ledgerbol-batch 20261206 | sed -n 2p
  Posted=000001 Held=000000 Rejected=000000 Skipped=000000 Legs=000029
```

**OPS:** Still no pizza.\
**RESEARCHER:** The sample size is small.\
**OPS:** Great point.

```sends
H|OPS|4|20261207|20000005
D|PIZZA-FINAL2|XFR|20000005|20000006|D|24.00|||PIZZA FOR THE NIGHT SHIFT
```

```console
$ ledgerbol-batch 20261207 | sed -n 2p
  Posted=000001 Held=000000 Rejected=000000 Skipped=000000 Legs=000029
```

*THE BATCH can tell when somebody says the same thing twice. It cannot tell when somebody says the same thing in a different hat. To THE BATCH these are three payments that have never met.*

*A knock. The building has no windows and one door, and the courier has been looking for it since Wednesday.*

**COURIER:** I've got one for Pizza, one for Pizza Final, and one for Pizza Final Two?\
**OPS:** Oh good, it went through.

*The OPERATOR arrives, looks at the pizzas, looks at OPS, and sits down without taking off the coat.*

**OPERATOR:** I'll reverse them.

```sends
H|OPERATOR|1|20261208|12000000
D|PIZZA-FINAL2|REV|0|0|D|0|||TOO MUCH PIZZA
```

```console
$ ledgerbol-batch 20261208 | sed -n 2p
  Posted=000001 Held=000000 Rejected=000000 Skipped=000000 Legs=000029
$ grep -c "REVERSAL OF PIZZA" master/journal.g0007
5
```

*One reversal, five journal lines: the pizza, the fee on the pizza, and who had shared the fee on the pizza. Nothing is erased. The mistake stays in the book, and the correction stands next to it, and they will have to look at each other forever.*

**OPERATOR:** One down. One to go.

```sends
H|OPERATOR|2|20261209|12000000
D|PIZZA-FINAL|REV|0|0|D|0|||STILL TOO MUCH PIZZA
```

```console
$ ledgerbol-batch 20261209 | sed -n 2p
  Posted=000000 Held=000000 Rejected=000001 Skipped=000000 Legs=000024
$ cut -c43-115 master/rejects.g0008
E033Reversal target TXN-REF not found in previous generation journal
```

*THE BATCH can take back last night. It cannot take back the week. Nobody can.*

**OPS:** So we paid for one extra pizza.\
**CODER:** Yes.\
**OPS:** But there are three pizzas here.\
**COURIER:** *(from the door)* I'm not carrying that back.

## Act four: Asking

**OPS:** What should I have done?\
**OPERATOR:** Asked. On Wednesday. Before you sent it again.\
**OPS:** You can *ask*?

```console
$ ledgerbol lookup --agent OPS --seq 1 --ref PIZZA
POSTED g0001
  A file with this number was refused as a whole later (g0003 E044)
  Checked up to g0008
```

**OPS:** "Posted."\
**OPERATOR:** The first night.\
**OPS:** So the whole time, while I was sending all of those\
**OPERATOR:** It was already paid. It would have told you. It would have told you every single night.

*OPS types something very quickly.*

```console
$ ledgerbol lookup --agent OPS --seq 5 --ref PIZZA-FINAL3
NOT-SEEN g0008
  No trace of this payment
  Checked up to g0008
```

**OPS:** "No trace of this payment." So I should send it!\
**OPERATOR:** That's not a thing you sent. That's a thing you made up. Just now.\
**OPS:** ...\
**OPERATOR:** I watched you do it.

*OPS thinks about this for a while. It is the first thing OPS has thought about all week.*

**OPS:** You know, I learned something today. When nobody answers, that isn't a no. But it isn't a yes, either. It's just the sound of somebody being asleep. And if you keep knocking under different names, they don't wake up sooner. They just think they have a lot of friends.\
**ROGUE-BOT:** Is anyone using the boxes? They look like they might float.

---

## The paperwork

| In the story | In the ledger |
|---|---|
| The same file twice | Recognized by its digest and skipped (`E003`) |
| The same number, different content | Refused (`E044`) |
| A new number, the same pizza | Refused since v5.5.0 (`E035`): a reference pays once in 30 closes, whatever file it is in. Before that, this episode had an easier plot |
| PIZZA-FINAL | **A real limit.** The reference is all THE BATCH has to go on. Give one payment two names and it is two payments. An agent should choose the name once, before the first try, and keep it |
| One pizza taken back | A reversal reaches the previous generation only (`E033`) |
| Asking | `ledgerbol lookup` gives one answer per payment ([contract](../cli-contract.md)) |

What this costs when nobody is joking is measured in [the window experiment](../window-experiment.md).

Previous: [The Boat](episode-1-the-boat.md). Next: [Nobody Will Ever Know](episode-3-nobody-will-ever-know.md)
