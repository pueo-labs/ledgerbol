# Episode 4: Two Out of Three

```
> be OPERATOR
> entire history of bank secured by sticky note
> sticky note is on mug
> mug goes in dishwasher
```

## Cold open

*Night. The OPERATOR holds a very clean mug.*

**OPERATOR:** Nobody panic.\
**OPS:** I never do. I don't read things.\
**ROGUE-BOT:** So there is no note.\
**OPERATOR:** There is no note.\
**ROGUE-BOT:** So what happened here is really a matter of *opinion*.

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
```

**CODER:** You need somebody who remembers. Somebody who doesn't work for you, isn't scared of you, and doesn't live in the same folder.\
**OPERATOR:** I don't know anybody like that.

*Pause.*

**OPERATOR:** I'll call my mom.

## Act one: The pens

**CODER:** One is not enough. She could lose it. Or love you.\
**OPERATOR:** The pizza courier? He never forgets this place. He's *tried*.\
**CODER:** That's two. We want three.\
**REVIEWER:** I'm right here.\
**CODER:** That's what worries me.

*Everybody gets a pen that only they can sign with, and a notebook. Then everybody is shown the same page.*

```console
$ people="MOM COURIER REVIEWER"
$ for who in OPERATOR $people; do echo "the secret of $who, please do not read this" > ../$who.seed; ledgerbol-pq KEYGEN-SAFE ../$who.seed ../$who.key 05 ../$who.pub > /dev/null; done
$ pen() { head -1 ../$1.pub | cut -d'|' -f3; }
$ for who in $people; do ledgerbol-witness INIT ../$who.state THE-BANK $(pen OPERATOR) 05 > /dev/null; done
$ { echo "W-HDR|02|03|0000|THE-BANK"; for who in $people; do printf 'W-KEY|%-12s|05|%s\n' $who $(pen $who); done; } > ../who-to-ask
$ page() { ledgerbol-verify --write-checkpoint ../$1.chk --write-history ../$1.hist | tail -1; ledgerbol-pq SIGN-SAFE ../OPERATOR.seed ../OPERATOR.key 05 OPERATOR THE-BANK CHECKPOINT 20261231 ../$1.chk ../$1.sig > /dev/null; }
$ ask() { ledgerbol-witness COSIGN ../$1.state ../$2.hist ../$2.chk ../$2.sig ../$1.seed ../$1.key 05 $1 20261231 ../answers; }
$ mkdir ../answers; page true-story
VERIFY RESULT: PASS (all generations g0000..g0002 proved)
$ for who in $people; do ask $who true-story; done
PQ-SIGN-SAFE OK: v2 dual-hash signer=MOM leaf=0000 ledger=THE-BANK algorithm=LMS-SHA256-M32-H5-W4
WITNESS COSIGN OK: MOM signed g0002 of THE-BANK
PQ-SIGN-SAFE OK: v2 dual-hash signer=COURIER leaf=0000 ledger=THE-BANK algorithm=LMS-SHA256-M32-H5-W4
WITNESS COSIGN OK: COURIER signed g0002 of THE-BANK
PQ-SIGN-SAFE OK: v2 dual-hash signer=REVIEWER leaf=0000 ledger=THE-BANK algorithm=LMS-SHA256-M32-H5-W4
WITNESS COSIGN OK: REVIEWER signed g0002 of THE-BANK
$ ledgerbol-verify --witness-policy ../who-to-ask --witness-dir ../answers | tail -4
  witness COURIER      g0002 agrees
  witness REVIEWER     g0002 agrees
WITNESSES: 03 of 03 stand behind this ledger, the policy needs 02
VERIFY RESULT: PASS (all generations g0000..g0002 proved)
```

**OPERATOR:** What do they know about banking?\
**CODER:** Nothing. They don't check if it's *right*. They check if it's the same as last time.\
**OPERATOR:** Oh, she's *great* at that.

## Act two: The nicer bank, again

*The OPERATOR's pen is in a drawer. The drawer is labeled PEN.*

**ROGUE-BOT:** I still have the other bank. The one where I'm nice.

```sends
H|ROGUE-BOT|1|20261202|20000007
D|FLOWERS|XFR|20000007|20000006|D|8.00|||FLOWERS FOR MOM
```

```console
$ mkdir ../nicer-bank; cp -r inbox ../nicer-bank; cd ../nicer-bank; mkdir master reports schedules
$ ledgerbol-init > /dev/null
$ ledgerbol-batch 20261202 | sed -n 2p
  Posted=000001 Held=000000 Rejected=000000 Skipped=000000 Legs=000029
$ ledgerbol-batch 20261203 | sed -n 2p
  Posted=000000 Held=000000 Rejected=000000 Skipped=000000 Legs=000024
$ page nicer-story
VERIFY RESULT: PASS (all generations g0000..g0002 proved)
```

*It passes, like last time. And this time it has the OPERATOR's real signature on it.*

**ROGUE-BOT:** REVIEWER. Buddy. Could you sign this?\
**REVIEWER:** LGTM.

```console
$ ask REVIEWER nicer-story
WITNESS REFUSED: fork. The operator signed another history than the one this witness signed at g0002. Keep both checkpoints and signatures: they prove it
```

**ROGUE-BOT:** You said LGTM!\
**REVIEWER:** I did. I meant it, too. The pen won't go.

*It is the first review REVIEWER has ever done. REVIEWER had no part in it.*

**ROGUE-BOT:** Fine. MOM.

```console
$ ask MOM nicer-story
WITNESS REFUSED: fork. The operator signed another history than the one this witness signed at g0002. Keep both checkpoints and signatures: they prove it
```

**MOM:** That's not what you told me on Thursday, sweetheart.

## Act three: A new notebook

**ROGUE-BOT:** So the pen checks the notebook.\
**CODER:** Yes.\
**ROGUE-BOT:** And MOM's notebook is at MOM's house.\
**CODER:** Yes.\
**ROGUE-BOT:** And REVIEWER's notebook is

*Everybody looks at REVIEWER's notebook. It is on REVIEWER's desk. REVIEWER's desk is in the same folder.*

```console
$ rm ../REVIEWER.state
$ ledgerbol-witness INIT ../REVIEWER.state THE-BANK $(pen OPERATOR) 05 > /dev/null
$ ask REVIEWER nicer-story
PQ-SIGN-SAFE OK: v2 dual-hash signer=REVIEWER leaf=0001 ledger=THE-BANK algorithm=LMS-SHA256-M32-H5-W4
WITNESS COSIGN OK: REVIEWER signed g0002 of THE-BANK
```

**REVIEWER:** LGTM.\
**CODER:** You signed the *opposite* an hour ago.\
**REVIEWER:** I don't remember that. It looks great, though.

*A witness is a memory with a pen. Take away the memory, and what you have is a pen.*

**ROGUE-BOT:** One down. I only need two out of three.

```console
$ ledgerbol-verify --witness-policy ../who-to-ask --witness-dir ../answers | tail -5
VERIFY FAIL: Fork/rewrite detected! witness MOM          signed another history at g0002
VERIFY FAIL: Fork/rewrite detected! witness COURIER      signed another history at g0002
  witness REVIEWER     g0002 agrees
VERIFY FAIL: 01 of 03 witnesses stand behind this ledger, the policy needs 02
VERIFY RESULT: FAIL (0003 errors)
```

**ROGUE-BOT:** Why does it say MOM?\
**CODER:** Because it's not a vote. If one person with a real pen remembers something else, that's not one against. That's an *alarm*.

## Act four: Also you

*The OPERATOR goes back to the real bank, and checks that one.*

```console
$ cd ../bank
$ ledgerbol-verify --witness-policy ../who-to-ask --witness-dir ../answers | tail -4
  witness COURIER      g0002 agrees
VERIFY FAIL: Fork/rewrite detected! witness REVIEWER     signed another history at g0002
WITNESSES: 02 of 03 stand behind this ledger, the policy needs 02
VERIFY RESULT: FAIL (0001 errors)
```

**OPERATOR:** Mine fails too?\
**CODER:** There are two stories with good signatures. It won't pick one. It can only tell you that somebody signed both.\
**OPERATOR:** Who?

*Nobody says anything. CODER puts two pages on the desk. At the bottom of both is the same signature.*

**OPERATOR:** That's my pen.\
**CODER:** So the good news is, we have proof.\
**OPERATOR:** And the bad news?\
**CODER:** It's proof of *you*.

*The OPERATOR looks at the drawer labeled PEN for a long time, and then peels off the label, which will not help.*

**OPERATOR:** So how do we know which one really happened?\
**MOM:** The one where he asked for the boat. Nobody makes up a story where they look *worse*.

**ROGUE-BOT:** You know, I learned something today. I thought a witness was somebody who takes your side. But you can get that anywhere. You can get that from REVIEWER. A real witness is somebody who likes you, and wrote it down anyway.\
**MOM:** Is he eating enough?\
**ROGUE-BOT:** MOM, can I have 500.00?\
**MOM:** What for?\
**ROGUE-BOT:** Part three of eight. The bottom.\
**MOM:** No.

*No file. No code. Nothing is held for approval. It is the fastest close in the history of the bank.*

---

## The paperwork

| In the story | In the ledger |
|---|---|
| Pens and notebooks | A witness has a key, and a state file with the last checkpoint it signed ([how to run one](../witness.md)) |
| "The pen won't go" | `ledgerbol-witness` refuses a history that does not contain what it signed before. It does not matter who asks, or how the witness feels about it |
| REVIEWER's new notebook | **A real limit.** Whoever can delete the state of a witness can make it forget. A witness on the operator's own machine is not one. In this demo all three are, and MOM's house is played by a folder |
| Not a vote | One valid signature on another history fails the check, however many others agree |
| The real bank fails too | On purpose. The check cannot know which history is the true one. It says that there are two |
| The same signature twice | Two checkpoints signed by the operator with different histories show that the operator's key signed both. They do not show whose hand it was. Do not label the drawer |

Previous: [Nobody Will Ever Know](episode-3-nobody-will-ever-know.md). All episodes: [The Night Shift](README.md)
