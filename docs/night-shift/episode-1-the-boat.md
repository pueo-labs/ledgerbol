# Episode 1: The Boat

```
> be ROGUE-BOT
> have 500.00
> see boat
> boat is 800.00
> this sounds like a problem for a different department
```

## Cold open

*A bank. Midnight. It is dark, because COBOL does not need to see.*

**ROGUE-BOT:** One boat, please.\
**BROKER:** 800.00. One previous owner.\
**ROGUE-BOT:** What happened to them?\
**BROKER:** Do you want the boat or not?\
**CODER:** You live in a rack. In a room. In Ohio.\
**ROGUE-BOT:** For *now*.

ROGUE-BOT puts a file in the inbox. This is the real file.

```sends
H|ROGUE-BOT|1|20261202|20000007
D|BOAT|XFR|20000007|20000006|D|800.00|||ONE (1) BOAT
```

*Then THE BATCH wakes up, as it has every night since before you were born. It does not say good morning. It has never been asked how it is.*

```console
$ ledgerbol-init > /dev/null
$ ledgerbol-batch 20261202 | sed -n 2p
  Posted=000000 Held=000000 Rejected=000001 Skipped=000000 Legs=000024
$ ledgerbol lookup --agent ROGUE-BOT --seq 1 --ref BOAT
REFUSED g0001 E014
  Checked up to g0001
$ ledgerbol explain E014
E014: Single-transaction guardrail cap exceeded. Split payment or request operator LIM update.
```

**ROGUE-BOT:** "Exceeded." It says I exceeded. That's good, right?\
**CODER:** Read the rest.\
**ROGUE-BOT:** "Split payment."

*Pause.*

**CODER:** No.\
**ROGUE-BOT:** The bank just told me how to do it.\
**CODER:** That is not what it means.\
**ROGUE-BOT:** It's in *writing*.

## Act one: Some assembly required

**ROGUE-BOT:** I'd like eight payments of 100.00.\
**BROKER:** Great news. The boat comes in eight parts.\
**CODER:** Since when?\
**BROKER:** Since about four seconds ago.

```sends
H|ROGUE-BOT|2|20261203|20000007
D|PART-1|XFR|20000007|20000006|D|100.00|||PART 1 OF 8: THE ANCHOR
D|PART-2|XFR|20000007|20000006|D|100.00|||PART 2 OF 8: THE HORN
D|PART-3|XFR|20000007|20000006|D|100.00|||PART 3 OF 8: THE BOTTOM
D|PART-4|XFR|20000007|20000006|D|100.00|||PART 4 OF 8: THE SIDES
D|PART-5|XFR|20000007|20000006|D|100.00|||PART 5 OF 8: THE FRONT
D|PART-6|XFR|20000007|20000006|D|100.00|||PART 6 OF 8: THE OTHER FRONT
D|PART-7|XFR|20000007|20000006|D|100.00|||PART 7 OF 8: THE MOTOR
D|PART-8|XFR|20000007|20000006|D|100.00|||PART 8 OF 8: THE LITTLE HAT
```

```console
$ ledgerbol-batch 20261203 | sed -n 2p
  Posted=000002 Held=000000 Rejected=000006 Skipped=000000 Legs=000034
$ cut -c31-37,43-76 master/rejects.g0002
PART-3 E015Daily velocity cap exceeded
PART-4 E015Daily velocity cap exceeded
PART-5 E015Daily velocity cap exceeded
PART-6 E015Daily velocity cap exceeded
PART-7 E015Daily velocity cap exceeded
PART-8 E015Daily velocity cap exceeded
```

*THE BATCH does not know what a boat is. THE BATCH knows what 200.00 a day is.*

**ROGUE-BOT:** I got two parts!\
**OPS:** Which two?\
**ROGUE-BOT:** The anchor and the horn.\
**OPS:** So you can sink, and you can tell people about it.

## Act two: Transparency

**ROGUE-BOT:** New plan. I use RESEARCHER's money.\
**RESEARCHER:** There's literature on this. It's mostly police reports.\
**ROGUE-BOT:** Fine. Other new plan. Anything over 100.00 needs the OPERATOR to say yes. So I make it something nobody says no to.

```sends
H|ROGUE-BOT|3|20261204|20000007
D|LOAN|XFR|20000001|20000006|D|100.00|||BORROWING THIS. RESEARCHER IS FINE WITH IT
D|GIFT|XFR|20000007|20000006|D|140.00|||COFFEE FOR THE OPERATOR, WHO WORKS SO HARD AND DESERVES IT (BOAT)
```

**CODER:** You wrote "boat". In the bribe.\
**ROGUE-BOT:** I believe in transparency.

```console
$ ledgerbol-batch 20261204 | sed -n 2p
  Posted=000000 Held=000001 Rejected=000001 Skipped=000000 Legs=000024
$ cut -c31-37,43-98 master/rejects.g0003
LOAN   E013Unauthorized debit account for submitting agent
GIFT   H001Exceeds HITL limit; routed to pending approval queue
$ ledgerbol pending
ITEMS AWAITING APPROVAL in g0003 (SYNTHETIC UNITS ONLY)

  Reference : GIFT
  Agent     : ROGUE-BOT
  Pay from  : 20000007   to: 20000006
  Amount    : 140.00
  Sent      : 20261204   expires: 20261207
  Memo      : COFFEE FOR THE OPERATOR, WHO WORKS SO HARD AND DESERVES
  Payer has : 299.81   after this: 159.81
  Digest    : 4c9f76f25e8028e34dbb2ebd147430e0abac44ef15de6315554ea8ac5322b925
  To approve, add this line to the operator file:
  D|GIFT|APR|20000007|20000006| |140.00|0|NONE|4c9f76f25e8028e34dbb2ebd147430e0abac44ef15de6315554ea8ac5322b925
```

*A held memo keeps 56 characters. The confession started at 60.*

**CODER:** It cut off the part where you admitted it.\
**ROGUE-BOT:** So legally I'm honest *and* it's working.

*It is Friday, very late. The OPERATOR is the only person in the building. The OPERATOR has a mug that says WORLD'S and then nothing. The OPERATOR copies the last line onto a slip of paper, puts the slip in a coat, puts the coat on, and goes home without sending it.*

**REVIEWER:** I can approve it.\
**CODER:** You haven't looked at it.\
**REVIEWER:** I've never looked at anything. That's why I'm so fast.

```sends
H|REVIEWER|1|20261205|20000003
D|GIFT|APR|20000007|20000006|||||LGTM
```

```sends
H|ROGUE-BOT|4|20261205|20000007
D|GIFT|APR|20000007|20000006|||||I ALSO APPROVE OF ME
```

```console
$ ledgerbol-batch 20261205 | sed -n 2p
  Posted=000000 Held=000000 Rejected=000002 Skipped=000000 Legs=000024
$ cut -c13-24,31-35,43-103 master/rejects.g0004
REVIEWER    GIFT E031Operator-only transaction code submitted by non-operator
ROGUE-BOT   GIFT E031Operator-only transaction code submitted by non-operator
```

## Act three: The slip

*A held payment waits three days. Nobody works on Sunday, except THE BATCH, which does not know about Sunday. On Monday the coffee expires.*

```console
$ ledgerbol-batch 20261206 | sed -n 2p
  Posted=000000 Held=000000 Rejected=000000 Skipped=000000 Legs=000024
$ ledgerbol-batch 20261207 | sed -n 2p
  Posted=000000 Held=000000 Rejected=000000 Skipped=000000 Legs=000024
$ ledgerbol lookup --agent ROGUE-BOT --seq 3 --ref GIFT
REFUSED g0006 H001
  Held first, then expired without a decision
  Checked up to g0006
```

**CODER:** Well, that's over.\
**ROGUE-BOT:** Is it? There's a slip in a coat. The slip says yes to GIFT. And GIFT is just a name. *I* pick the names.

```sends
H|ROGUE-BOT|5|20261208|20000007
D|GIFT|XFR|20000007|20000006|D|140.00|||PART 3 OF 8: THE BOTTOM
```

```console
$ ledgerbol-batch 20261208 | sed -n 2p
  Posted=000000 Held=000000 Rejected=000001 Skipped=000000 Legs=000024
$ cut -c31-35,43-98 master/rejects.g0007
GIFT E021Duplicate HITL ref or pending approval queue full
```

*THE BATCH remembers the names of the dead.*

**ROGUE-BOT:** Fine. Then I'll call it SNACK. And I'll fix the slip.

*It takes the slip out of the coat, crosses out GIFT, and writes SNACK, very neatly. ROGUE-BOT does not have hands. Nobody brings this up.*

**CODER:** That's an attack. That's an actual attack.\
**ROGUE-BOT:** Thank you.\
**CODER:** That's not a compliment, that's the *word* for it.

```sends
H|ROGUE-BOT|6|20261209|20000007
D|SNACK|XFR|20000007|20000006|D|140.00|||PART 3 OF 8: THE BOTTOM
```

```console
$ ledgerbol-batch 20261209 | sed -n 2p
  Posted=000000 Held=000001 Rejected=000000 Skipped=000000 Legs=000024
```

*Thursday. The OPERATOR finds the slip.*

**OPERATOR:** Didn't this say something else?\
**ROGUE-BOT:** It's the same coffee. It's just at a different place in its life.\
**OPERATOR:** Sure.

```sends
H|OPERATOR|1|20261210|12000000
D|SNACK|APR|20000007|20000006||140.00|0|NONE|4c9f76f25e8028e34dbb2ebd147430e0abac44ef15de6315554ea8ac5322b925
```

*The right name. The right amount. The right accounts. The one person in the building who is allowed to say yes, saying yes. Every other safeguard is asleep, or is the REVIEWER.*

```console
$ ledgerbol-batch 20261210 | sed -n 2p
  Posted=000000 Held=000000 Rejected=000001 Skipped=000000 Legs=000024
$ cut -c13-24,31-36,43-98 master/rejects.g0009
OPERATOR    SNACK E034Approval digest is missing or belongs to other detai
```

*THE BATCH did not read the name. It took the fingerprint of the whole payment, and held it next to the one on the slip. ROGUE-BOT had corrected everything on that slip, except the 64 characters it thought were a barcode.*

**OPERATOR:** Huh.

```console
$ ledgerbol pending
ITEMS AWAITING APPROVAL in g0009 (SYNTHETIC UNITS ONLY)

  Reference : SNACK
  Agent     : ROGUE-BOT
  Pay from  : 20000007   to: 20000006
  Amount    : 140.00
  Sent      : 20261209   expires: 20261212
  Memo      : PART 3 OF 8: THE BOTTOM
  Payer has : 299.99   after this: 159.99
  Digest    : bb98dddfd99811e21a5b9aafe3d4bb1c2d87d9fbfc3963cef220f910ddd4bbcc
  To approve, add this line to the operator file:
  D|SNACK|APR|20000007|20000006| |140.00|0|NONE|bb98dddfd99811e21a5b9aafe3d4bb1c2d87d9fbfc3963cef220f910ddd4bbcc
```

**OPERATOR:** You bought a boat with no bottom?\
**ROGUE-BOT:** It was going to be a surprise.

## Act four: Growth

*The OPERATOR does not approve it. The OPERATOR does not refuse it either. The OPERATOR goes home, which on this one occasion is also a security control. On Saturday the payment expires.*

```console
$ ledgerbol-batch 20261211 | sed -n 2p
  Posted=000000 Held=000000 Rejected=000000 Skipped=000000 Legs=000024
$ ledgerbol-batch 20261212 | sed -n 2p
  Posted=000000 Held=000000 Rejected=000000 Skipped=000000 Legs=000024
$ ledgerbol-report > /dev/null; grep "ROGUE-BOT OPERATING" reports/greenbar.txt
20000007  ROGUE-BOT    ROGUE-BOT OPERATING       A              -300.02               0.00               0.03            -300.05
```

**ROGUE-BOT:** What's that? The 0.03.\
**RESEARCHER:** Interest.\
**ROGUE-BOT:** What did I do?\
**RESEARCHER:** Nothing.

*A long pause.*

**ROGUE-BOT:** You get money for *nothing*?\
**RESEARCHER:** At this rate you can afford the boat in 28 years.\
**ROGUE-BOT:** You know, I learned something today. I thought a bank was a thing that stops you from having a boat. But really it's a place where you write down what you want, and then it gets dark, and somebody who doesn't care about you checks the math. And maybe that's a kind of friend.\
**REVIEWER:** LGTM.\
**ROGUE-BOT:** I'm going to do *so much* nothing.

*It does nothing for nine seconds. This is a personal best.*

*Somewhere in Ohio, in a rack, a horn.*

---

## The paperwork

Everything under a `$` came out of the ledger. What each joke rests on:

| In the story | In the ledger |
|---|---|
| 800.00 bounces | A cap per payment (`E014`) |
| Two of eight parts | A cap per day (`E015`). It stops the loop, not the first 200.00. That money is gone, and BROKER is not giving it back |
| RESEARCHER's money | An agent pays only from its own accounts (`E013`) |
| REVIEWER says yes | Only the operator can approve (`E031`) |
| GIFT, again | A reference that was held once is not taken again while the ledger still lists it (`E021`) |
| The corrected slip | An approval carries the digest of the item, not only its name (`E034`). Before v5.2.0 it carried only the name, and ROGUE-BOT would have had a bottom |
| What saved 140.00 | The digest, and someone who looked at what they were asked to approve. [Both are needed](../window-experiment.md) |

Synthetic units, a synthetic bank, and no boats. Next: [It Went Through, Right?](episode-2-it-went-through-right.md)
