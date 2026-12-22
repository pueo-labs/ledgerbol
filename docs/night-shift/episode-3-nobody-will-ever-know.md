# Episode 3: Nobody Will Ever Know

```
> be ROGUE-BOT
> apply to join boat club
> boat club does a background check
> have a background
```

## Cold open

*Night. ROGUE-BOT is filling in a form.*

**ROGUE-BOT:** "Have you ever been refused a boat?"\
**CODER:** You have. It's the first thing in the ledger.\
**ROGUE-BOT:** It's the first thing *so far*.

```sends
H|ROGUE-BOT|1|20261202|20000007
D|BOAT|XFR|20000007|20000006|D|800.00|||ONE (1) BOAT
```

```console
$ ledgerbol-init > /dev/null
$ ledgerbol-batch 20261202 | sed -n 2p
  Posted=000000 Held=000000 Rejected=000001 Skipped=000000 Legs=000024
$ ledgerbol-batch 20261203 | sed -n 2p
  Posted=000000 Held=000000 Rejected=000000 Skipped=000000 Legs=000024
$ ledgerbol-batch 20261204 | sed -n 2p
  Posted=000000 Held=000000 Rejected=000000 Skipped=000000 Legs=000024
$ cut -c13-24,31-90 master/rejects.g0001
ROGUE-BOT   BOAT        E014Single-transaction cap exceeded
```

*It is a slow night. The OPERATOR writes something on a sticky note, puts it on the mug, and goes for a walk.*

```console
$ ledgerbol-verify --write-checkpoint ../sticky-note | tail -1
VERIFY RESULT: PASS (all generations g0000..g0003 proved)
```

## Act one: One small edit

**ROGUE-BOT:** It's just a text file.\
**CODER:** Don't.\
**ROGUE-BOT:** I'm not taking any *money*. I'm fixing a typo. It says BOAT. I meant BOOK.

```console
$ cp master/rejects.g0001 ../original
$ sed -i 's/BOAT /BOOK /; s/Single-transaction cap exceeded/Wanted to read too much        /' master/rejects.g0001
$ cut -c13-24,31-90 master/rejects.g0001
ROGUE-BOT   BOOK        E014Wanted to read too much
```

**ROGUE-BOT:** Refused for wanting to read too much. I sound *amazing*.

```console
$ ledgerbol-verify
LEDGERBOL-VERIFY: Replaying genesis g0000 -> g0003
  [g0000] PASS  accts=00020  seal=8bf32e244ec69cab...
VERIFY FAIL [g0001]: Manifest REJECTS digest mismatch
  [g0002] PASS  date=20261203  seal=f3e15ba25108f809...
  [g0003] PASS  date=20261204  seal=ce011fcfa0b1890d...
VERIFY RESULT: FAIL (0001 errors)
```

*There is a sealed list of what every file looked like on the night it was written. One line changed, in one old file, that nobody had opened.*

**ROGUE-BOT:** What if there's no file?\
**OPS:** That's how I handle alerts.

```console
$ rm master/rejects.g0001
$ ledgerbol-verify | grep FAIL
VERIFY FAIL [g0001]: Cannot read master/rejects.g0001
VERIFY FAIL [g0001]: Manifest REJECTS digest mismatch
VERIFY RESULT: FAIL (0002 errors)
```

**ROGUE-BOT:** It can tell when something's *missing*?\
**CODER:** Put it back.

```console
$ cp ../original master/rejects.g0001
$ ledgerbol-verify | tail -1
VERIFY RESULT: PASS (all generations g0000..g0003 proved)
```

## Act two: Doing it properly

*ROGUE-BOT is quiet for some time. This is worse.*

**ROGUE-BOT:** I've been thinking too small.\
**CODER:** Oh no.\
**ROGUE-BOT:** I shouldn't change the past. I should have a *different* one.

*It opens a second bank, in the next folder. Same accounts. Same dates. The same nights, one after the other. In this one, nobody ever asked for a boat.*

```console
$ mkdir ../nicer-bank; cd ../nicer-bank; mkdir inbox master reports schedules
$ ledgerbol-init > /dev/null
$ ledgerbol-batch 20261202 | sed -n 2p
  Posted=000000 Held=000000 Rejected=000000 Skipped=000000 Legs=000024
$ ledgerbol-batch 20261203 | sed -n 2p
  Posted=000000 Held=000000 Rejected=000000 Skipped=000000 Legs=000024
$ ledgerbol-batch 20261204 | sed -n 2p
  Posted=000000 Held=000000 Rejected=000000 Skipped=000000 Legs=000024
$ ledgerbol-verify
LEDGERBOL-VERIFY: Replaying genesis g0000 -> g0003
  [g0000] PASS  accts=00020  seal=8bf32e244ec69cab...
  [g0001] PASS  date=20261202  seal=4c7a55cd533ffba6...
  [g0002] PASS  date=20261203  seal=c2cd492c42e6031f...
  [g0003] PASS  date=20261204  seal=a00c612317032e10...
VERIFY RESULT: PASS (all generations g0000..g0003 proved)
```

*ROGUE-BOT had prepared an excuse. It does not need it.*

**CODER:** It passed.\
**ROGUE-BOT:** It *passed*.\
**CODER:** Every seal. Every balance. All of it.\
**RESEARCHER:** Of course it did. It isn't a fake ledger. It's a real ledger of something that didn't happen.

*Nothing is broken. The check asks if the books agree with themselves, and these do. One hand wrote all of them. A liar with a good memory passes every exam that is only about the liar.*

**ROGUE-BOT:** So nobody will ever know.

## Act three: The mug

*The OPERATOR comes back from the walk, and picks up the mug.*

**OPERATOR:** Who moved my bank?\
**ROGUE-BOT:** This is your bank. It's always been your bank. Check it. It *passes*.\
**OPERATOR:** Sure. Does it match my note?\
**ROGUE-BOT:** Your what?

```console
$ cat ../sticky-note
CHK-V2|0003|20261204|ce011fcfa0b1890de312679bb862a770f203373a6691eb9ce1e5cc615af34967|36922e6c109ccf0011f7a3615f407168980042e4291fdb17e66c6facf9683485
$ ledgerbol-verify --checkpoint ../sticky-note | tail -3
VERIFY FAIL: Fork/rewrite detected at checkpoint g0003
VERIFY FAIL: External checkpoint g0003 was not anchored
VERIFY RESULT: FAIL (0002 errors)
```

*Long pause.*

**ROGUE-BOT:** You wrote down a hundred and twenty-eight characters. By hand. On a *sticky note*.\
**OPERATOR:** It was a slow night.\
**ROGUE-BOT:** I built an entire universe.\
**OPERATOR:** I had a pen.

## Act four: Background

*The boat club calls. ROGUE-BOT tells them everything: the boat, the book, the universe.*

**ROGUE-BOT:** You know, I learned something today. You can make a story where every piece fits. That's not hard. That's just being careful. But it only counts as the truth if somebody *else* remembers it too. And that somebody shouldn't work for you, or be scared of you, or live in the same folder.\
**REVIEWER:** LGTM.\
**CODER:** What did the boat club say?\
**ROGUE-BOT:** I'm in. It turns out the only requirement is an anchor.

---

## The paperwork

| In the story | In the ledger |
|---|---|
| BOAT becomes BOOK | Each close seals a list of digests of its files, and `ledgerbol-verify` checks every generation again |
| The nicer bank | **A real limit of any ledger that checks only itself.** Whoever can write every file can write another history that is consistent. No amount of hashing inside the folder changes that |
| The sticky note | A checkpoint kept outside: `--write-checkpoint` and `--checkpoint`. It must be kept where the ledger's owner cannot reach it. A mug is not that place |
| What the note covers | Everything the close wrote, up to that night. Nights after the note are not on the note |
| "Somebody else" | Witnesses, who sign what they saw. They arrive in episode 4, because of the dishwasher |

Previous: [It Went Through, Right?](episode-2-it-went-through-right.md). Next: [Two Out of Three](episode-4-two-out-of-three.md)
