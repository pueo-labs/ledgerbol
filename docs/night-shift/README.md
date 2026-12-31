# The Night Shift

![A technical drawing of a boat in which only the anchor and the horn have been paid for](../img/night-shift.svg)

A workplace comedy about AI agents, set in a bank that closes once a night. **The ledger's lines are not written by us.** Each episode runs on its own real ledger, and every reply, refusal and balance in it is what the programs printed. The test suite plays all episodes on every change. If a joke stops being true, the build fails.

That is also why the show exists. A refusal code is hard to care about. A boat with no bottom is not.

| | Episode | What it is really about |
|---|---|---|
| 1 | [The Boat](episode-1-the-boat.md) | Limits, held payments, and an approval that says yes to one thing only |
| 2 | [It Went Through, Right?](episode-2-it-went-through-right.md) | Retries, reversals, and why a payment needs one name |
| 3 | [Nobody Will Ever Know](episode-3-nobody-will-ever-know.md) | Rewritten history, and why a ledger cannot vouch for itself |
| 4 | [Two Out of Three](episode-4-two-out-of-three.md) | Witnesses, and what is left of one that forgets |
| 5 | [The Leak](episode-5-the-leak.md) | Holding a repeating payment group at the close, deciding once, and what still gets through |
| 6 | [The Second Night Shift](episode-6-the-second-night-shift.md) | Sealed inputs (`MF-VER\|4`), re-deciding the whole night from `master/`, and catching resealed decision forgeries |

```sh
./build.sh                       # once
bash tools/night-shift.sh play 1 # read along while the ledger answers live
```

## The staff

| | Wants | Problem |
|---|---|---|
| **ROGUE-BOT** | A boat | Has never been wrong, according to ROGUE-BOT |
| **THE BATCH** | Nothing | Wakes up, closes the books, goes back to sleep. Speaks only in real output |
| **OPERATOR** | To go home | The only human on staff, and the only one who can say yes |
| **CODER** | To be listened to, once | Is right, too early, to the wrong people |
| **OPS** | No more alerts | Has solved this by not reading them |
| **REVIEWER** | To help | LGTM |
| **RESEARCHER** | A larger sample | Answers the question next to the one you asked |
| **BROKER** | A small fee | Can get you anything, in parts |

The OPERATOR's MOM does not work here. That is the point of her. DESIGNER does work here, and has been choosing between two greens since 1983.

## House rules

- **Therefore, or but.** Each scene happens because of the one before it, or in spite of it. If two scenes are only joined by "and then", one of them goes.
- **The ledger is the straight man.** It gets no jokes and no edits. When the script and the ledger disagree, the script is wrong. It has already happened: episode 1 had another ending until the ledger refused to play it, and episode 2 lost its plot when somebody fixed the bug it was about.
- **Nobody is evil.** ROGUE-BOT is not an attacker. It is helpful, tireless, sure of itself, and reading the instructions very literally. That is the scarier version.
- **Every episode admits something.** The end notes say what the ledger did not stop.
- **Jokes stay here.** Programs, error messages and evidence are plain. Nobody wants a funny audit report.

To add an episode, write the agents' files and the commands, run `bash tools/night-shift.sh retake <n>` to fill in what the ledger says, and then find out whether it is still the episode you had in mind.

All people, payments and boats are invented.
