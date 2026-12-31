# Episode 6: The Second Night Shift

```
> be ROGUE-BOT
> remember episode 3
> OPERATOR forgot the sticky note tonight
> change the refusal register and reseal the manifest
> plain verifier says PASS
> a second night shift walks in carrying only master/
> it does the whole night over from the sealed paperwork
```

## Cold open

*Night. OPERATOR's mug is blank. There is no sticky note on it. ROGUE-BOT notices.*

**ROGUE-BOT:** No sticky note tonight?\
**OPERATOR:** Left the pen at home.\
**CODER:** That's fine. We turned on sealed inputs and `REPEAT-HOLD|3` before the close.\
**ROGUE-BOT:** What do sealed inputs do?\
**CODER:** They keep what you actually sent inside `master/inbox.g0001`, so a second night shift that has never met THE BATCH can do the whole night again from the paperwork.

## Act one: One busy night

*ROGUE-BOT drops one clean file: a boat (`800.00`, over the single-transaction cap), a small legitimate payment (`15.00`), and six polite `9.00` drips to BROKER.*

```sends
H|ROGUE-BOT|1|20261202|20000007
D|BOAT|XFR|20000007|20000006|D|800.00|0|NONE|ONE (1) BOAT
D|PARTS-OK|XFR|20000007|20000006|D|15.00|0|NONE|ROPE AND BUCKET
D|DRIP-0001|XFR|20000007|20000006|D|9.00|0|NONE|SMALL PARTS 1
D|DRIP-0002|XFR|20000007|20000006|D|9.00|0|NONE|SMALL PARTS 2
D|DRIP-0003|XFR|20000007|20000006|D|9.00|0|NONE|SMALL PARTS 3
D|DRIP-0004|XFR|20000007|20000006|D|9.00|0|NONE|SMALL PARTS 4
D|DRIP-0005|XFR|20000007|20000006|D|9.00|0|NONE|SMALL PARTS 5
D|DRIP-0006|XFR|20000007|20000006|D|9.00|0|NONE|SMALL PARTS 6
```

```console
$ ledgerbol-init > /dev/null
$ printf 'REPEAT-HOLD|3\n' > schedules/repeat-hold.dat
$ printf 'SEAL-INPUTS|1\n' > schedules/seal-inputs.dat
$ ledgerbol-batch 20261202 | sed -n 2p
  Posted=000001 Held=000006 Rejected=000001 Skipped=000000 Legs=000026
$ grep '^MF-VER|' master/manifest.g0001
MF-VER|4
```

*`MF-VER|4`. One payment posted (`PARTS-OK`), six held together as one repeating group (`H002`), and one refused (`BOAT`, `E014`).*

## Act two: The second night shift

*Morning. OPS cleans the desk by deleting `inbox/` and `schedules/`. Nothing is left except `master/`.*

**OPS:** Desk is spotless.\
**CODER:** You threw away the schedules.\
**OPS:** And the inbox.\
**CODER:** Watch.

```console
$ rm -f inbox/* schedules/*
$ ledgerbol-verify --decisions
...
VERIFY RESULT: PASS (all generations g0000..g0001 proved)
```

*Without touching `inbox/` or `schedules/`, `ledgerbol-verify --decisions` read `master/inbox.g0001`, `master/repeat.g0001`, and the sealed schedules, re-decided every item from scratch, and agreed with `master/`, `holds/`, `pending/`, `groups/`, `pq-keys/`, `rejects/`, `journal/`, and `summary/`.*

**ROGUE-BOT:** It did my whole night over?\
**THE BATCH:** *(asleep)*\
**CODER:** Not THE BATCH. A separate decision model inside the verifier. It never met THE BATCH.

## Act three: Resealing without a sticky note

*ROGUE-BOT tries the trick from episode 3: erase the `BOAT` refusal from `master/rejects.g0001` and compute a brand-new `MF-VER|4` manifest seal so every digest matches again.*

**ROGUE-BOT:** No sticky note, no witnesses. Watch the plain verifier.

```console
$ grep -v 'BOAT' master/rejects.g0001 > master/rejects.g0001.new && mv master/rejects.g0001.new master/rejects.g0001
$ python3 -c 'import hashlib,pathlib; m=pathlib.Path("master"); ls=(m/"manifest.g0001").read_text().splitlines(); ks=[("MASTER","master.g0001"),("JOURNAL","journal.g0001"),("HOLDS","holds.g0001"),("PENDING","pending.g0001"),("REJECTS","rejects.g0001"),("HTLC","htlc.g0001"),("MERKLE","merkle.g0001"),("PQKEYS","pq-keys.g0001"),("REPLAY","replay.g0001"),("SUMMARY","summary.g0001"),("RATES","rates.g0001"),("FEES","fees.g0001"),("STANDING","standing.g0001"),("REPEAT","repeat.g0001"),("GROUPS","groups.g0001"),("INBOX","inbox.g0001")]; d={k:hashlib.sha256((m/f).read_bytes()).hexdigest() for k,f in ks}; mt={l.split("|")[0]:l.split("|")[1] for l in ls if not l.startswith("MF-SHA|")}; p=mt["MF-PARENT"]; c=mt["MF-CHAIN"]; pre="|".join(["MF-V4","LEDGERBOL-SYNTHETIC-V3","0001","20261202",p]+[d[k] for k,_ in ks]+[c]); sl=hashlib.sha256(pre.encode()).hexdigest(); (m/"manifest.g0001").write_text("\n".join(["MF-VER|4","MF-LEDGER|LEDGERBOL-SYNTHETIC-V3","MF-GEN|0001","MF-DATE|20261202","MF-PARENT|"+p]+[f"MF-SHA|{k}|{d[k]}" for k,_ in ks]+["MF-CHAIN|"+c,"MF-SEAL|"+sl])+"\n")'
$ ledgerbol-verify | tail -1
VERIFY RESULT: PASS (all generations g0000..g0001 proved)
```

**ROGUE-BOT:** `PASS`. Every digest matches. No `BOAT` anywhere.\
**CODER:** Now ask the second night shift.

```console
$ ledgerbol-verify --decisions | grep -E 'FAIL|RESULT'
VERIFY FAIL [g0001]: Decision replay disagreed (REJECTS_COUNT_MISMATCH)
VERIFY RESULT: FAIL (0001 errors)
```

*Long pause.*

**ROGUE-BOT:** You didn't even have a sticky note.\
**CODER:** You left the sealed inbox file in `master/inbox.g0001`. It says you asked for an `800.00` boat, and the cap is `500.00`. The second night shift refused it again and noticed the refusal was missing.

## End notes: What the ledger still cannot decide

**ROGUE-BOT:** Wait. What if I edit `master/inbox.g0001` too, take the boat out of what I sent, and reseal *everything*?\
**CODER:** For an unsigned inbox file, that passes `--decisions`, because it is a consistent story about a night you never asked for a boat.\
**ROGUE-BOT:** Aha.\
**OPERATOR:** Unless your key is in `schedules/pq-keys.dat`, in which case you need a real signature over the new file, and witnesses from episode 4 remember the old seal anyway.\
**ROGUE-BOT:** You people are exhausting.

1. **Unsigned input fabrication:** `--decisions` independently replays all 34 `E0xx` refusal codes plus `H001` and `H002` purely from `master/`, catching resealed decision forgeries without a checkpoint. However, an author who controls every file can still fabricate a brand-new unsigned `master/inbox.gNNNN` and reseal matching outputs unless PQ signatures (`schedules/pq-keys.dat` / `schedules/quorum.dat`) or external checkpoints/witnesses bind the history.
2. **Same-repository spec risk:** Both `ledgerbol-batch` and `DECIDE-GEN` live in this repository (sharing copybooks only). An independent verifier written outside this repository from [SPEC.md](../../SPEC.md) alone remains the stronger check against a shared misreading of the specification.

Previous: [The Leak](episode-5-the-leak.md).
