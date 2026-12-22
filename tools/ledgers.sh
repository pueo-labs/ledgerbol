#!/usr/bin/env bash
# Writes the ledgers in vectors/ledgers/ (issue #18): valid ones, and one for each
# way a ledger can be wrong. The forged ones are sealed again as far as somebody who
# can write every file could do it, so only the rule in question can find them.
#
# Usage: tools/ledgers.sh <empty output directory>
# The committed ledgers stay as they are. A later release must still judge them the
# same way, so write new ones only to add a case.
set -euo pipefail

BIN="$(cd "$(dirname "$0")/.." && pwd)/bin"
[ $# -eq 1 ] || { echo "USAGE: tools/ledgers.sh <empty output directory>" >&2; exit 2; }
OUT="$(mkdir -p "$1" && cd "$1" && pwd)"
[ -z "$(ls -A "$OUT")" ] || { echo "FAIL: $OUT is not empty"; exit 1; }
WORK="$(mktemp -d "${TMPDIR:-/tmp}/ledgerbol-ledgers.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

# Usage: send <agent> <file-number> <date> <account> ; detail lines on standard input
send() {
    { echo "H|$1|$2|$3|$4"; cat; } > drop.pipe
    "$BIN/ledgerbol-inbox" BUILD drop.pipe "inbox/$1.txn" >/dev/null
}
night() { "$BIN/ledgerbol-batch" "$1" >/dev/null; rm -f inbox/*; }

# Three nights with every kind of entry, then a period close. <memo> tells two histories apart.
build() { # <directory> <memo>
    mkdir -p "$WORK/$1/inbox" "$WORK/$1/master" "$WORK/$1/schedules" "$WORK/$1/reports/advice"; cd "$WORK/$1"
    "$BIN/ledgerbol-init" 20261201 >/dev/null
    send RESEARCHER 1 20261202 20000001 <<IN
D|RENT|XFR|20000001|20000002| |20.00|0|STD|$2
D|GROUP|CMP|20000001|20000002|D|9.00|0|NONE|TWO PAYEES
D|GROUP|CMP|20000001|20000002|C|4.00|0|NONE|TWO PAYEES
D|GROUP|CMP|20000001|20000003|C|5.00|0|NONE|TWO PAYEES
D|SHARE|SPL|20000001|20000002|D|10.00|0|NONE|THREE SHARES
D|SHARE|SPL|20000001|20000002|C|0.00|1|NONE|THREE SHARES
D|SHARE|SPL|20000001|20000003|C|0.00|1|NONE|THREE SHARES
D|SHARE|SPL|20000001|20000004|C|0.00|1|NONE|THREE SHARES
D|ESCROW|HLD|20000001|20000002| |7.00|20270101|NONE|HOLD
D|OPEN|HLD|20000001|20000003| |3.00|20270101|NONE|STAYS OPEN
D|LARGE|XFR|20000001|20000002| |310.00|0|NONE|WAITS FOR APPROVAL
D|REFUSED|XFR|20000001|20000002| |450.00|0|NONE|OVER THE CAP
IN
    night 20261202
    printf '%s\n' 'D|ESCROW|CAP|20000001|20000002| |7.00|0|NONE|CAPTURE' \
        'D|NEW|OPN|20000050|20000050| |100.00|0|NONE|HELPER      OPENED LATER            OPER000000500000030000000200' \
        | send OPERATOR 1 20261203 12000000
    echo 'D|LUNCH|XFR|20000002|20000003| |3.50|0|NONE|LUNCH' | send CODER 1 20261203 20000002
    night 20261203
    night 20261204
    "$BIN/ledgerbol-verify" --write-checkpoint night3.chk >/dev/null
    "$BIN/ledgerbol-close" 20261205 >/dev/null
    rm -f master/*.tmp master/*.wrk master/*.lock master/metrics.*
    "$BIN/ledgerbol-verify" --write-checkpoint tip.chk >/dev/null
}
build real "RENT FOR DECEMBER"
build fork "RENT FOR A BOAT"

python3 -I - "$WORK" "$OUT" <<'PYEOF'
import gzip, hashlib, io, os, shutil, sys, tarfile
work, out = sys.argv[1:]
TIP = 4
sha = lambda b: hashlib.sha256(b).hexdigest()
expected = []

class Ledger:
    def __init__(self, name, source="real"):
        self.dir = os.path.join(out, name, "master")
        shutil.copytree(os.path.join(work, source, "master"), self.dir)
    def path(self, name): return os.path.join(self.dir, name)
    def get(self, name): return open(self.path(name), "rb").read()
    def put(self, name, data): open(self.path(name), "wb").write(data)
    def edit(self, name, old, new, count=1):
        data = self.get(name)
        assert old in data, (name, old)
        self.put(name, data.replace(old, new, count))
    # Balances
    def accounts(self, g):
        data = self.get("master.g%04d" % g)
        return [data[i:i + 115] for i in range(0, len(data), 115)]
    @staticmethod
    def cents(rec):
        h = rec[50:58].hex()
        return -int(h[:15]) if h[15] == "d" else int(h[:15])
    def add(self, g, account, cents):
        recs = self.accounts(g)
        for i, r in enumerate(recs):
            if r[:8] == account:
                v = self.cents(r) + cents
                recs[i] = r[:50] + bytes.fromhex("%015d%s" % (abs(v), "d" if v < 0 else "c")) + r[58:]
        self.put("master.g%04d" % g, b"".join(recs))
    def root(self, g, fmt=2):
        recs = self.accounts(g)
        depth = 1
        while 2 ** depth < len(recs): depth += 1
        nodes = []
        for i in range(2 ** depth):
            if i < len(recs):
                r = recs[i]; v = self.cents(r)
                text = b"MST-LEAF|" + r[:8] + b"|" + b"%+016d" % v + b"|" + r[49:50] + b"|" + r[8:20]
                nodes.append((sha(text), v))
            else: nodes.append((sha(b"MST-PAD|%04d" % (i + 1)), 0))
        while len(nodes) > 1:
            nxt = []
            for (lh, lv), (rh, rv) in zip(nodes[::2], nodes[1::2]):
                text = "MST-NODE2|%s|%+016d|%s|%+016d" % (lh, lv, rh, rv) if fmt == 2 else "MST-NODE|%s|%s|%+016d" % (lh, rh, lv + rv)
                nxt.append((sha(text.encode()), lv + rv))
            nodes = nxt
        return nodes[0][0]
    # Everything somebody can do who writes all files: roots, seals and manifests again
    def reseal(self, first, fmt=2, parent=None):
        for g in range(first, TIP + 1):
            n = "%04d" % g
            merkle = self.get("merkle.g" + n)
            f = fmt if g == first else 2
            self.put("merkle.g" + n, (b"MST-RTV2|" if f == 2 else b"MST-ROOT|") + merkle[9:39] + self.root(g, f).encode() + merkle[103:])
            summary = self.get("summary.g" + n)
            prev = self.chain(g - 1)
            mast, jrn = sha(self.get("master.g" + n)), sha(self.get("journal.g" + n))
            date = summary[4:12].decode()
            chain = sha("|".join([prev, n, date, mast, jrn]).encode())
            self.put("summary.g" + n, summary[:144] + (prev + mast + jrn + chain).encode() + summary[400:])
            self.manifest(g, prev if parent is None or g != first else parent, chain, date)
        control = self.get("control.dat")
        self.put("control.dat", control[:12] + (mast + chain).encode() + control[140:])
    def chain(self, g):
        if g: return self.get("summary.g%04d" % g)[336:400].decode()
        m = self.get("master.g0000")
        return sha(b"GENESIS|0000|" + m[94:102] + b"|" + sha(m).encode())
    def manifest(self, g, parent, chain, date):
        n = "%04d" % g
        keys = "MASTER JOURNAL HOLDS PENDING REJECTS HTLC MERKLE PQKEYS REPLAY SUMMARY".split()
        digests = [sha(self.get(k.lower().replace("pqkeys", "pq-keys") + ".g" + n)) for k in keys]
        seal = sha("|".join(["MF-V1", "LEDGERBOL-SYNTHETIC-V3", n, date, parent] + digests + [chain]).encode())
        lines = ["MF-VER|1", "MF-LEDGER|LEDGERBOL-SYNTHETIC-V3", "MF-GEN|" + n, "MF-DATE|" + date, "MF-PARENT|" + parent]
        lines += ["MF-SHA|%s|%s" % x for x in zip(keys, digests)] + ["MF-CHAIN|" + chain, "MF-SEAL|" + seal]
        self.put("manifest.g" + n, ("\n".join(lines) + "\n").encode())
    def checkpoint(self, data): self.put("../checkpoint", data)

def case(name, verdict, rule, text, source="real"):
    expected.append("%-28s|%-4s|%-2s|%s" % (name, verdict, rule, text))
    return Ledger(name, source)
def flip(data, at): return data[:at] + bytes([data[at] ^ 1]) + data[at + 1:]
def leg(ledger, g, ref, sign):
    for row in ledger.get("journal.g%04d" % g).split(b"\n"):
        if row[18:30].rstrip() == ref and row[61:62] == sign: return row
    raise KeyError(ref)
real_chk = open(os.path.join(work, "real", "tip.chk"), "rb").read()

# Valid
l = case("valid", "PASS", "-", "Three nights and a period close")
l.reseal(1)     # must change nothing, or the forged cases below prove nothing
for f in os.listdir(l.dir): assert l.get(f) == open(os.path.join(work, "real", "master", f), "rb").read(), f
case("valid-opening-only", "PASS", "-", "Only the opening generation")
o = os.path.join(out, "valid-opening-only", "master")
for f in os.listdir(o):
    if not f.endswith("g0000") and f != "control.dat": os.remove(os.path.join(o, f))
g0 = open(os.path.join(o, "master.g0000"), "rb").read()
open(os.path.join(o, "control.dat"), "wb").write(("000020261201%s%s%06d%06d%06dOK\n" % (sha(g0), sha(b"GENESIS|0000|20261201|" + sha(g0).encode()), len(g0) // 115, 0, 0)).encode())
case("valid-with-checkpoint", "PASS", "-", "Held checkpoint of the tip").checkpoint(real_chk)
l = case("valid-old-checkpoint", "PASS", "-", "Held checkpoint, version 1, of an older generation")
l.checkpoint(("CHK-V1|0002|%s\n" % l.chain(2)).encode())
l = case("valid-old-merkle-format", "PASS", "-", "Merkle root of format 1 in the first night only"); l.reseal(1, fmt=1)
l = case("valid-old-no-manifest", "PASS", "-", "No manifest and no Merkle root in the first night, as before v4.0.0")
os.remove(l.path("manifest.g0001")); os.remove(l.path("merkle.g0001"))
l = case("valid-wrong-interest", "PASS", "-", "One cent too much interest, on both sides and sealed: not covered, see SPEC 9.3")
def interest(l):
    row = leg(l, 3, b"INT-ACCRUAL", b"-"); other = [r for r in l.get("journal.g0003").split(b"\n") if r[18:30] == row[18:30] and r[45:53] == row[53:61] and r[53:61] == row[45:53]][0]
    for r in (row, other): l.edit("journal.g0003", r, r[:62] + b"%015d" % (int(r[62:77]) + 1) + r[77:])
    # The next close moves interest expense to retained earnings, so stay before it
    for f in os.listdir(l.dir):
        if f.endswith("g0004"): os.remove(l.path(f))
    for r in (row, other): l.add(3, r[45:53], 1 if r[61:62] == b"+" else -1)
    global TIP; TIP = 3; l.reseal(3); TIP = 4
    c = l.get("control.dat"); s = l.get("summary.g0003"); m = l.accounts(3)
    holds = sum(r[59:60] == b"O" for r in l.get("holds.g0003").split(b"\n")); pend = sum(r[71:72] == b"P" for r in l.get("pending.g0003").split(b"\n"))
    l.put("control.dat", s[:12] + c[12:140] + b"%06d%06d%06dOK\n" % (len(m), holds, pend))
interest(l)

l = case("valid-all-evidence-removed", "PASS", "-", "Every manifest and Merkle root deleted: looks like an old ledger, see SPEC 9.3")
for g in range(1, TIP + 1): os.remove(l.path("manifest.g%04d" % g)); os.remove(l.path("merkle.g%04d" % g))
l = case("valid-set-back-one-night", "PASS", "-", "Control file of the night before, later files still there: see SPEC 9.3")
def set_control(l, g):
    rows = lambda f, at, c: sum(r[at:at + 1] == c for r in l.get("%s.g%04d" % (f, g)).split(b"\n"))
    l.put("control.dat", l.get("summary.g%04d" % g)[:12] + (sha(l.get("master.g%04d" % g)) + l.chain(g)).encode() + b"%06d%06d%06dOK\n" % (len(l.accounts(g)), rows("holds", 59, b"O"), rows("pending", 71, b"P")))
set_control(l, 3)

# Rule 1
case("control-cut", "FAIL", "1", "Malformed master/control.dat").edit("control.dat", b"OK\n", b"")
case("control-carriage-return", "FAIL", "1", "Malformed master/control.dat").edit("control.dat", b"OK\n", b"OK\r\n")
case("control-not-committed", "FAIL", "1", "Malformed master/control.dat").edit("control.dat", b"OK\n", b"NO\n")
# Rule 2
l = case("opening-unbalanced", "FAIL", "2", "Genesis trial balance nonzero"); l.add(0, b"20000001", -1); l.reseal(1)
def order(l, g):
    r = l.accounts(g); r[1], r[2] = r[2], r[1]; l.put("master.g%04d" % g, b"".join(r)); l.reseal(max(g, 1))
order(case("opening-not-in-order", "FAIL", "2", "[g0000]: Master record that is damaged or not in order"), 0)
def sign(l, g, zero, half=0xa):
    r = l.accounts(g)
    for i, x in enumerate(r):
        if (l.cents(x) == 0) == zero: r[i] = x[:57] + (b"\x0d" if zero else bytes([x[57] & 0xf0 | half])) + x[58:]; break
    l.put("master.g%04d" % g, b"".join(r)); l.reseal(max(g, 1))
# Rule 3
for f in ("master", "journal", "summary"):
    l = case("missing-" + f, "FAIL", "3", "[g0002]: Cannot open " + f); os.remove(l.path(f + ".g0002"))
def summary(l, g, at, new): s = l.get("summary.g%04d" % g); l.put("summary.g%04d" % g, s[:at] + new + s[at + len(new):]); l.reseal(g)
summary(case("summary-invariant-failed", "FAIL", "3", "[g0002]: Summary of another generation"), 2, 75, b"N")
summary(case("summary-dry-run", "FAIL", "3", "[g0002]: Summary of another generation"), 2, 12, b"Y")
summary(case("summary-other-generation", "FAIL", "3", "[g0002]: Summary of another generation"), 2, 0, b"0001")
l = case("summary-second-line", "FAIL", "3", "[g0002]: Summary is not one complete line"); s = l.get("summary.g0002"); l.reseal(2); l.put("summary.g0002", s + s); l.manifest(2, l.chain(1), l.chain(2), "20261203")
l = case("date-goes-back", "FAIL", "3", "[g0003]: Business date 20261202 is before 20261203")
l.put("journal.g0003", l.get("journal.g0003").replace(b"000320261204", b"000320261202")); summary(l, 3, 4, b"20261202")
# Rule 4
l = case("journal-unbalanced", "FAIL", "4", "Journal legs do not sum to 0.00")
r = leg(l, 2, b"LUNCH", b"+"); l.edit("journal.g0002", r, r[:62] + b"%015d" % 351 + r[77:]); l.add(2, b"20000002", 1); l.reseal(2)
l = case("journal-row-from-elsewhere", "FAIL", "4", "Journal row that is damaged or from another generation")
r = leg(l, 2, b"LUNCH", b"+"); l.edit("journal.g0002", r, b"0001" + r[4:]); l.reseal(2)
l = case("journal-row-other-date", "FAIL", "4", "Journal row that is damaged or from another generation")
r = leg(l, 2, b"LUNCH", b"+"); l.edit("journal.g0002", r, r[:4] + b"20261202" + r[12:]); l.reseal(2)
l = case("journal-not-in-order", "FAIL", "4", "[g0002]: Journal rows not in order")
r = l.get("journal.g0002").split(b"\n"); r[1], r[2] = r[2], r[1]; l.put("journal.g0002", b"\n".join(r)); l.reseal(2)
l = case("journal-cut-last-line", "FAIL", "4", "master/journal.g0002 is not lines"); l.put("journal.g0002", l.get("journal.g0002")[:-1]); l.reseal(2)
# Rule 5
order(case("master-not-in-order", "FAIL", "5", "[g0004]: Master record that is damaged or not in order"), 4)
sign(case("balance-unsigned", "FAIL", "5", "[g0004]: Master record that is damaged or not in order"), 4, False, 0xf)
sign(case("balance-bad-sign", "FAIL", "5", "[g0004]: Master record that is damaged or not in order"), 4, False)
l = case("master-extra-bytes", "FAIL", "5", "[g0004]: Master is not whole records"); l.put("master.g0004", l.get("master.g0004") + b"0" * 60); l.reseal(4)
l = case("escrow-account-twice", "FAIL", "5", "[g0004]: Master record that is damaged or not in order")
r = l.accounts(4); i = [x[:8] for x in r].index(b"29000000"); r.insert(i + 1, r[i][:50] + bytes(7) + b"\x0c" + r[i][58:]); l.put("master.g0004", b"".join(r)); l.reseal(4)
c = l.get("control.dat"); l.put("control.dat", c[:140] + b"%06d" % len(r) + c[146:])
sign(case("balance-negative-zero", "FAIL", "5", "[g0004]: Master record that is damaged or not in order"), 4, True)
l = case("balance-moved", "FAIL", "5", "Roll-forward mismatch acct 20000002"); l.add(4, b"20000002", 500); l.add(4, b"20000003", -500); l.reseal(4)
l = case("account-removed", "FAIL", "5", "[g0004]: ")
recs = [r for r in l.accounts(4) if r[:8] != b"20000050"]; l.put("master.g0004", b"".join(recs)); l.reseal(4)
l.edit("control.dat", b"%06d" % (len(recs) + 1), b"%06d" % len(recs))
# Rule 6
l = case("escrow-released", "FAIL", "6", "Escrow conservation mismatch")
r = [x for x in l.get("holds.g0004").split(b"\n") if x[:12].rstrip() == b"OPEN"][0]
l.edit("holds.g0004", r, r[:59] + b"R" + r[60:]); l.reseal(4); l.edit("control.dat", b"000001000001OK" if b"000001000001OK" in l.get("control.dat") else b"000001000000OK", b"000000000001OK" if b"000001000001OK" in l.get("control.dat") else b"000000000000OK")
l = case("escrow-blank-hold", "FAIL", "6", "[g0002]: Hold record that is blank or damaged"); l.put("holds.g0002", b"\n" + l.get("holds.g0002")); l.reseal(2)
summary(case("escrow-total-in-summary", "FAIL", "6", "[g0002]: Summary has other digests or another escrow total"), 2, 96, b"+000000000000001")
summary(case("summary-row-count", "FAIL", "4", "[g0002]: Summary has another number of journal rows"), 2, 67, b"000001")
summary(case("summary-rounding-balance", "FAIL", "5", "[g0002]: Summary has another number of journal rows or rounding balance"), 2, 128, b"+000000000000001")
# Rule 7
l = case("journal-changed", "FAIL", "7", "[g0002]: Chain seal mismatch"); l.edit("journal.g0002", b"LUNCH ", b"DINNER", 2)
# Rule 8
l = case("merkle-root-wrong", "FAIL", "8", "Merkle Sum Root mismatch"); l.reseal(3)
m = l.get("merkle.g0003"); l.put("merkle.g0003", m[:39] + sha(b"x").encode() + m[103:]); l.manifest(3, l.chain(2), l.chain(3), "20261204")
l = case("merkle-old-format-later", "FAIL", "8", "[g0003]: Merkle Sum Root mismatch"); l.reseal(3, fmt=1)
l = case("merkle-missing-later", "FAIL", "8", "Merkle root missing after an earlier one"); os.remove(l.path("merkle.g0003"))
l = case("manifest-wrong-parent", "FAIL", "8", "[g0003]: Manifest header/chain/master mismatch"); l.reseal(3, parent=l.chain(1))
l = case("manifest-missing-later", "FAIL", "8", "[g0003]: Manifest missing after an earlier one"); os.remove(l.path("manifest.g0003"))
l = case("manifest-seal-wrong", "FAIL", "8", "Manifest self-seal mismatch"); m = l.get("manifest.g0002"); l.put("manifest.g0002", m[:-65] + sha(b"x").encode() + b"\n")
l = case("manifest-extra-line", "FAIL", "8", "[g0002]: Manifest header/chain/master mismatch"); l.put("manifest.g0002", l.get("manifest.g0002") + b"MF-NOTE|1\n")
l = case("rejects-changed", "FAIL", "8", "Manifest REJECTS digest mismatch"); l.edit("rejects.g0001", b"REFUSED ", b"RETURNED")
l = case("holds-missing", "FAIL", "8", "Manifest HOLDS digest mismatch"); os.remove(l.path("holds.g0003"))
def rewrite(l, name, data, reman=True):
    l.put(name + ".g0002", data)
    if reman: l.manifest(2, l.chain(1), l.chain(2), "20261203")
l = case("merkle-count-wrong", "FAIL", "8", "[g0002]: Merkle record is not in the fixed form"); m = l.get("merkle.g0002"); rewrite(l, "merkle", m[:17] + b"0099" + m[21:])
l = case("merkle-second-line", "FAIL", "8", "[g0002]: Merkle record is not in the fixed form"); m = l.get("merkle.g0002"); rewrite(l, "merkle", m + m)
l = case("manifest-other-order", "FAIL", "8", "[g0002]: Manifest is not in the fixed form"); m = l.get("manifest.g0002").split(b"\n"); m[5], m[6] = m[6], m[5]; rewrite(l, "manifest", b"\n".join(m), False)
l = case("manifest-carriage-return", "FAIL", "8", "[g0002]: Manifest "); rewrite(l, "manifest", l.get("manifest.g0002").replace(b"\n", b"\r\n", 1), False)
l = case("evidence-missing-placeholder", "FAIL", "8", "[g0002]: Cannot read master/rejects.g0002")
m = l.get("manifest.g0002"); x = sha(l.get("rejects.g0002")).encode(); os.remove(l.path("rejects.g0002"))
m = m.replace(b"REJECTS|" + x, b"REJECTS|" + b"X" * 64); f = [y.split(b"|") for y in m.split(b"\n")[:16]]
seal = sha(b"|".join([b"MF-V1", f[1][1], f[2][1], f[3][1], f[4][1]] + [y[2] for y in f[5:15]] + [f[15][1]])).encode(); l.put("manifest.g0002", m[:-65] + seal + b"\n")
# Rule 9
l = case("tip-master-other", "FAIL", "9", "Tip master hash != control.dat"); c = l.get("control.dat"); l.put("control.dat", flip(c, 12) if c[12:13] not in b"9" else flip(c, 13))
l = case("tip-set-back", "FAIL", "9", "VERIFY FAIL"); l.edit("control.dat", b"0004", b"0003")
l = case("tip-count-wrong", "FAIL", "9", "ACCOUNT_COUNT_MISMATCH"); c = l.get("control.dat"); l.put("control.dat", c[:140] + b"%06d" % (int(c[140:146]) + 1) + c[146:])
l = case("tip-count-no-evidence", "FAIL", "9", "Number of accounts or open holds != control.dat"); c = l.get("control.dat"); l.put("control.dat", c[:146] + b"%06d" % (int(c[146:152]) + 1) + c[152:])
for g in range(1, TIP + 1): os.remove(l.path("manifest.g%04d" % g)); os.remove(l.path("merkle.g%04d" % g))
l = case("tip-invariant-failed", "FAIL", "3", "INVARIANT_FAILED"); s = l.get("summary.g0004"); l.put("summary.g0004", s[:75] + b"N" + s[76:]); l.reseal(4)
l = case("tip-dry-run", "FAIL", "3", "SUMMARY_MISMATCH"); s = l.get("summary.g0004"); l.put("summary.g0004", s[:12] + b"Y" + s[13:]); l.reseal(4)
# Rule 10
case("checkpoint-of-a-fork", "FAIL", "10", "Fork/rewrite detected", source="fork").checkpoint(real_chk)
l = case("checkpoint-rollback", "FAIL", "10", "Rollback detected")
l.checkpoint(real_chk.replace(b"|0004|", b"|0005|"))
l = case("checkpoint-changed-refusals", "FAIL", "10", "Fork/rewrite detected"); l.edit("rejects.g0001", b"REFUSED ", b"RETURNED"); l.reseal(1); l.checkpoint(real_chk)
l = case("checkpoint-wrong-interest", "FAIL", "10", "Fork/rewrite detected")
interest(l); l.checkpoint(open(os.path.join(work, "real", "night3.chk"), "rb").read())
open(os.path.join(out, "expected.txt"), "w", newline="\n").write("\n".join(expected) + "\n")
# One archive for each ledger, without times and owners
for name in sorted(d for d in os.listdir(out) if os.path.isdir(os.path.join(out, d))):
    base = os.path.join(out, name); buf = io.BytesIO()
    with tarfile.open(fileobj=buf, mode="w", format=tarfile.USTAR_FORMAT) as tar:
        files = (["checkpoint"] if os.path.exists(os.path.join(base, "checkpoint")) else []) + ["master/" + f for f in sorted(os.listdir(os.path.join(base, "master")))]
        for f in files:
            data = open(os.path.join(base, f), "rb").read()
            info = tarfile.TarInfo(name + "/" + f); info.size = len(data); info.mode = 0o644
            tar.addfile(info, io.BytesIO(data))
    with open(base + ".tar.gz", "wb") as raw, gzip.GzipFile("", "wb", 9, raw, 0) as z: z.write(buf.getvalue())
    shutil.rmtree(base)
print("PASS: %d ledgers written" % len(expected))
PYEOF
