#!/usr/bin/env bash
# Deterministic field-forgery and line-operator sweep over a sealed MF-VER|2 ledger
# (Issue #35). Mutates every fixed-width field across sealed generation files,
# reseals with the same operations an attacker who controls all files can run,
# invokes bin/ledgerbol-verify, and classifies every survivor against SPEC 9.1 / 9.3.
#
# Usage:
#   tools/forge.sh --all [--jobs N] [--markdown]
#   tools/forge.sh --sample [--seed N] [--jobs N] [--markdown]
#
# All scratch ledgers live strictly inside a temporary directory and are removed on exit.
# Committed archives in vectors/ledgers/ are never modified.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BIN="$ROOT/bin"

MODE=""
SEED="42"
JOBS="$(nproc 2>/dev/null || echo 4)"
if [ "$JOBS" -gt 8 ]; then JOBS=8; fi
MARKDOWN="0"

usage() {
    echo "USAGE: tools/forge.sh (--all | --sample) [--seed N] [--jobs N] [--markdown]" >&2
    exit 2
}

while [ $# -gt 0 ]; do
    case "$1" in
        --all)
            MODE="all"
            shift
            ;;
        --sample)
            MODE="sample"
            shift
            ;;
        --seed)
            [ $# -ge 2 ] || usage
            [[ "$2" =~ ^[0-9]{1,9}$ ]] || usage
            SEED="$2"
            shift 2
            ;;
        --jobs)
            [ $# -ge 2 ] || usage
            [[ "$2" =~ ^[1-9][0-9]{0,2}$ ]] || usage
            JOBS="$2"
            shift 2
            ;;
        --markdown)
            MARKDOWN="1"
            shift
            ;;
        *)
            usage
            ;;
    esac
done

[ -n "$MODE" ] || usage
[ -x "$BIN/ledgerbol-verify" ] || { echo "FAIL: $BIN/ledgerbol-verify not built (run ./build.sh build)" >&2; exit 1; }

WORK="$(mktemp -d "${TMPDIR:-/tmp}/ledgerbol-forge.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

# Build a deterministic 4-generation MF-VER|2 ledger covering every record type:
#   g0000: genesis (20 accounts)
#   g0001: XFR+FEE, CMP, SPL, HLD+FEE, open HLD, HTLC HLD, HITL pending (H001),
#          reject (E014), PQ key, replay, standing orders, daily interest
#   g0002: CAP (produces closed hold C alongside open O), OPN (new account), fee-free XFR,
#          standing orders, daily interest, plus a fresh HITL pending item active at tip
#   g0003: quiet nightly close (standing orders + daily interest)
#   g0004: period-end close (MF-VER|2 with empty schedules)
build_base() {
    local d="$WORK/base"
    mkdir -p "$d/inbox" "$d/master" "$d/schedules" "$d/reports/advice"
    (
        cd "$d"
        "$BIN/ledgerbol-init" 20261201 >/dev/null
        "$BIN/ledgerbol-pq" KEYGEN "researcher-forge-seed" 01 res.pub >/dev/null
        printf '%-12s|01|%s\n' "RESEARCHER" "$(cut -d'|' -f3 res.pub)" > schedules/pq-keys.dat
        local lock
        lock="$(printf '%s' "forge-htlc-secret" | sha256sum | awk '{print $1}')"

        cat > drop1.pipe <<IN
H|RESEARCHER|1|20261202|20000001
D|RENT|XFR|20000001|20000002| |20.00|0|STD|RENT FOR DECEMBER
D|GROUP|CMP|20000001|20000002|D|9.00|0|NONE|TWO PAYEES
D|GROUP|CMP|20000001|20000002|C|4.00|0|NONE|TWO PAYEES
D|GROUP|CMP|20000001|20000003|C|5.00|0|NONE|TWO PAYEES
D|SHARE|SPL|20000001|20000002|D|10.00|0|NONE|THREE SHARES
D|SHARE|SPL|20000001|20000002|C|0.00|1|NONE|THREE SHARES
D|SHARE|SPL|20000001|20000003|C|0.00|1|NONE|THREE SHARES
D|SHARE|SPL|20000001|20000004|C|0.00|1|NONE|THREE SHARES
D|ESCROW|HLD|20000001|20000002| |7.00|20270101|STD|HOLD WITH FEE
D|OPEN|HLD|20000001|20000003| |3.00|20270101|NONE|STAYS OPEN
D|SWAP1|HLD|20000001|20000004| |5.00|20270101|HTLC|$lock
D|LARGE|XFR|20000001|20000002| |310.00|0|NONE|WAITS FOR APPROVAL
D|REFUSED|XFR|20000001|20000002| |450.00|0|NONE|OVER THE CAP
IN
        "$BIN/ledgerbol-inbox" BUILD drop1.pipe inbox/RESEARCHER.txn >/dev/null
        "$BIN/ledgerbol-pq" SIGN "researcher-forge-seed" 01 0000 RESEARCHER inbox/RESEARCHER.txn inbox/RESEARCHER.sig >/dev/null
        "$BIN/ledgerbol-batch" 20261202 >/dev/null
        rm -f inbox/*

        cat > op2.pipe <<IN
H|OPERATOR|1|20261203|12000000
D|ESCROW|CAP|20000001|20000002| |7.00|0|NONE|CAPTURE
D|NEW|OPN|20000050|20000050| |100.00|0|NONE|HELPER      OPENED LATER            OPER000000500000030000000200
IN
        "$BIN/ledgerbol-inbox" BUILD op2.pipe inbox/OPERATOR.txn >/dev/null
        cat > coder2.pipe <<IN
H|CODER|1|20261203|20000002
D|LUNCH|XFR|20000002|20000003| |3.50|0|NONE|LUNCH
D|BIGCODER|XFR|20000002|20000003| |310.00|0|NONE|TIP PENDING ITEM
IN
        "$BIN/ledgerbol-inbox" BUILD coder2.pipe inbox/CODER.txn >/dev/null
        "$BIN/ledgerbol-batch" 20261203 >/dev/null
        rm -f inbox/*

        "$BIN/ledgerbol-batch" 20261204 >/dev/null
        "$BIN/ledgerbol-close" 20261205 >/dev/null
        rm -f master/*.tmp master/*.wrk master/*.lock master/metrics.*
    )
}

build_base

python3 -I - "$WORK" "$BIN" "$MODE" "$SEED" "$JOBS" "$MARKDOWN" <<'PYEOF'
import collections
import hashlib
import os
import random
import shutil
import subprocess
import sys
import threading
import time
from concurrent.futures import ThreadPoolExecutor

work, bin_dir, mode, seed_s, jobs_s, markdown_s = sys.argv[1:]
seed = int(seed_s)
jobs = int(jobs_s)
markdown = markdown_s == "1"
TIP = 4
V2_KEYS = [
    ("MASTER", "master"),
    ("JOURNAL", "journal"),
    ("HOLDS", "holds"),
    ("PENDING", "pending"),
    ("REJECTS", "rejects"),
    ("HTLC", "htlc"),
    ("MERKLE", "merkle"),
    ("PQKEYS", "pq-keys"),
    ("REPLAY", "replay"),
    ("SUMMARY", "summary"),
    ("RATES", "rates"),
    ("FEES", "fees"),
    ("STANDING", "standing"),
]

sha = lambda b: hashlib.sha256(b).hexdigest()


class Ledger:
    def __init__(self, root_dir):
        self.root_dir = root_dir
        self.dir = os.path.join(root_dir, "master")

    def path(self, name):
        return os.path.join(self.dir, name)

    def get(self, name):
        with open(self.path(name), "rb") as f:
            return f.read()

    def put(self, name, data):
        with open(self.path(name), "wb") as f:
            f.write(data)

    def accounts(self, g):
        data = self.get(f"master.g{g:04d}")
        return [data[i:i + 115] for i in range(0, len(data), 115)]

    @staticmethod
    def cents(rec):
        if len(rec) != 115:
            raise ValueError("short record")
        h = rec[50:58].hex()
        if not h[:15].isdigit() or h[15] not in ("c", "d", "f"):
            raise ValueError("bad comp-3")
        return -int(h[:15]) if h[15] == "d" else int(h[:15])

    def root(self, g):
        recs = self.accounts(g)
        if not recs:
            raise ValueError("empty master")
        depth = 1
        while 2 ** depth < len(recs):
            depth += 1
        nodes = []
        for i in range(2 ** depth):
            if i < len(recs):
                r = recs[i]
                v = self.cents(r)
                text = b"MST-LEAF|" + r[:8] + b"|" + f"{v:+016d}".encode() + b"|" + r[49:50] + b"|" + r[8:20]
                nodes.append((sha(text), v))
            else:
                nodes.append((sha(f"MST-PAD|{i + 1:04d}".encode()), 0))
        while len(nodes) > 1:
            nxt = []
            for (lh, lv), (rh, rv) in zip(nodes[::2], nodes[1::2]):
                text = f"MST-NODE2|{lh}|{lv:+016d}|{rh}|{rv:+016d}"
                nxt.append((sha(text.encode()), lv + rv))
            nodes = nxt
        return depth, len(recs), nodes[0][0]

    def chain(self, g):
        if g > 0:
            return self.get(f"summary.g{g:04d}")[336:400].decode("latin1")
        m = self.get("master.g0000")
        open_date = m[94:102] if len(m) >= 102 else b"00000000"
        return sha(b"GENESIS|0000|" + open_date + b"|" + sha(m).encode())

    def manifest(self, g, parent, chain_h, date_s):
        n = f"{g:04d}"
        digests = [sha(self.get(f"{fname}.g{n}")) for _, fname in V2_KEYS]
        seal_in = "|".join(["MF-V2", "LEDGERBOL-SYNTHETIC-V3", n, date_s, parent] + digests + [chain_h])
        seal = sha(seal_in.encode("latin1"))
        lines = [
            "MF-VER|2",
            "MF-LEDGER|LEDGERBOL-SYNTHETIC-V3",
            f"MF-GEN|{n}",
            f"MF-DATE|{date_s}",
            f"MF-PARENT|{parent}",
        ]
        lines += [f"MF-SHA|{label}|{dig}" for (label, _), dig in zip(V2_KEYS, digests)]
        lines += [f"MF-CHAIN|{chain_h}", f"MF-SEAL|{seal}"]
        self.put(f"manifest.g{n}", ("\n".join(lines) + "\n").encode("latin1"))

    def reseal(self, first, mode="full"):
        """
        Reseal generations first..TIP as an attacker with write access to all files would:
          - mode='full': recompute merkle root hash (when master is parseable),
            summary chain/digests (preserving summary columns 0..144), manifests, control hashes.
          - mode='manifest_only': recompute manifest for `first` only (used when mutating
            merkle.g or summary.g hash columns so the mutated field itself is not overwritten).
          - mode='none': do not reseal (used when mutating control.dat or manifest.g directly).
        """
        if mode == "none":
            return
        if mode == "manifest_only":
            g = first
            n = f"{g:04d}"
            s = self.get(f"summary.g{n}")
            prev = self.chain(g - 1)
            date_s = s[4:12].decode("latin1")
            chain_h = s[336:400].decode("latin1")
            self.manifest(g, prev, chain_h, date_s)
            return

        start = max(first, 1)
        mast = None
        chain_h = None
        for g in range(start, TIP + 1):
            n = f"{g:04d}"
            merkle = self.get(f"merkle.g{n}")
            try:
                _, _, rhash = self.root(g)
                self.put(f"merkle.g{n}", merkle[:39] + rhash.encode("latin1") + merkle[103:])
            except ValueError:
                pass
            summary = self.get(f"summary.g{n}")
            prev = self.chain(g - 1)
            mast = sha(self.get(f"master.g{n}"))
            jrn = sha(self.get(f"journal.g{n}"))
            date_s = summary[4:12].decode("latin1")
            chain_h = sha("|".join([prev, n, date_s, mast, jrn]).encode("latin1"))
            self.put(f"summary.g{n}", summary[:144] + (prev + mast + jrn + chain_h).encode("latin1") + summary[400:])
            self.manifest(g, prev, chain_h, date_s)
        control = self.get("control.dat")
        self.put("control.dat", control[:12] + (mast + chain_h).encode("latin1") + control[140:])


base_dir = os.path.join(work, "base")
# Sanity check: unmodified ledger passes and reseal(1) is a byte-for-byte no-op
check_dir = os.path.join(work, "check-reseal")
shutil.copytree(base_dir, check_dir)
chk_ledger = Ledger(check_dir)
chk_ledger.reseal(1)
for fname in sorted(os.listdir(os.path.join(base_dir, "master"))):
    a = open(os.path.join(base_dir, "master", fname), "rb").read()
    b = open(os.path.join(check_dir, "master", fname), "rb").read()
    if a != b:
        sys.exit(f"FAIL: reseal(1) modified unmodified file {fname}")
r0 = subprocess.run([os.path.join(bin_dir, "ledgerbol-verify")], cwd=check_dir, capture_output=True, text=True)
if r0.returncode != 0 or "VERIFY RESULT: PASS" not in r0.stdout:
    sys.exit(f"FAIL: base ledger failed verify (rc={r0.returncode})\n{r0.stdout}{r0.stderr}")
shutil.rmtree(check_dir)

base_files = {}
for fname in os.listdir(os.path.join(base_dir, "master")):
    base_files[fname] = open(os.path.join(base_dir, "master", fname), "rb").read()


# Field mutation helpers
def bump_digits(b, pos=-1):
    ba = bytearray(b)
    idx = len(ba) + pos if pos < 0 else pos
    if 0 <= idx < len(ba) and 48 <= ba[idx] <= 57:
        ba[idx] = 48 + ((ba[idx] - 48 + 1) % 10)
    else:
        ba[0] = ord("9")
    return bytes(ba)


def bad_digit(b):
    ba = bytearray(b)
    ba[-1] = ord("X")
    return bytes(ba)


def flip_text(b):
    ba = bytearray(b)
    idx = len(ba) - 1
    while idx > 0 and ba[idx] == 32:
        idx -= 1
    c = ba[idx]
    ba[idx] = ord("Z") if c != ord("Z") else ord("Y")
    return bytes(ba)


def flip_hex(b):
    ba = bytearray(b)
    ba[0] = ord("1") if ba[0] == ord("0") else ord("0")
    return bytes(ba)


def bad_hex(b):
    ba = bytearray(b)
    ba[0] = ord("g")
    return bytes(ba)


def comp3_bump(b, signed=True):
    h = b.hex()
    digits = h[:-1]
    sign = h[-1]
    val = int(digits)
    if signed and sign == "d":
        val = -val
    val += 1
    if signed:
        nsign = "d" if val < 0 else "c"
    else:
        nsign = sign
    return bytes.fromhex(f"{abs(val):0{len(digits)}d}{nsign}")


def comp3_bad_sign(b):
    ba = bytearray(b)
    ba[-1] = (ba[-1] & 0xF0) | 0x0A
    return bytes(ba)


def pad_line(line, width):
    if len(line) < width:
        return line + b" " * (width - len(line))
    return line


def edit_line_slice(lines, idx, start, end, new_val, width):
    ln = pad_line(lines[idx], width)
    edited = (ln[:start] + new_val + ln[end:]).rstrip(b" ")
    out = list(lines)
    out[idx] = edited
    return b"\n".join(out) + b"\n"


def edit_fixed_line_slice(raw, start, end, new_val):
    # Preserve exact line width (summary, merkle, control)
    return raw[:start] + new_val + raw[end:]


def split_lines(raw):
    if not raw:
        return []
    assert raw.endswith(b"\n")
    return raw[:-1].split(b"\n")


# Build mutation case list:
# Each case is a dict:
#   id, file_type, filename, gen, field, op, reseal_mode, patch_bytes, meta
cases = []


def add_case(file_type, filename, gen, field, op, reseal_mode, patch_bytes, meta=None):
    assert patch_bytes != base_files[filename], f"no-op forgery: {filename} {field} {op}"
    cases.append({
        "id": f"{filename}:{field}:{op}:{len(cases)}",
        "file_type": file_type,
        "filename": filename,
        "gen": gen,
        "field": field,
        "op": op,
        "reseal_mode": reseal_mode,
        "patch_bytes": patch_bytes,
        "meta": meta or {},
    })


def add_line_ops(file_type, filename, gen, reseal_mode, is_binary=False, rec_len=115):
    raw = base_files[filename]
    if is_binary:
        recs = [raw[i:i + rec_len] for i in range(0, len(raw), rec_len)]
        if len(recs) >= 2:
            add_case(file_type, filename, gen, "__line__", "delete", reseal_mode, b"".join(recs[1:]))
            add_case(file_type, filename, gen, "__line__", "duplicate", reseal_mode, b"".join([recs[0]] + recs))
            swapped = [recs[1], recs[0]] + recs[2:]
            add_case(file_type, filename, gen, "__line__", "swap", reseal_mode, b"".join(swapped))
        return
    lines = split_lines(raw)
    if not lines:
        return
    # Delete first row
    rem = lines[1:]
    add_case(file_type, filename, gen, "__line__", "delete", reseal_mode,
             (b"\n".join(rem) + b"\n") if rem else b"", {"deleted_line": lines[0]})
    # Duplicate first row
    dup = [lines[0]] + lines
    add_case(file_type, filename, gen, "__line__", "duplicate", reseal_mode,
             b"\n".join(dup) + b"\n", {"dup_line": lines[0]})
    # Swap first two rows if >= 2
    if len(lines) >= 2:
        swp = [lines[1], lines[0]] + lines[2:]
        add_case(file_type, filename, gen, "__line__", "swap", reseal_mode,
                 b"\n".join(swp) + b"\n", {"swapped": (lines[0], lines[1])})
    # Inject CR on first line
    cr = raw.replace(b"\n", b"\r\n", 1)
    add_case(file_type, filename, gen, "__line__", "inject_cr", reseal_mode, cr)


# 1. control.dat (rule 1, rule 9)
ctrl_raw = base_files["control.dat"]
CTRL_FIELDS = [
    ("gen_num", 0, 4, "num"),
    ("bus_date", 4, 12, "num"),
    ("master_hash", 12, 76, "hex"),
    ("chain_hash", 76, 140, "hex"),
    ("acct_count", 140, 146, "num"),
    ("hold_count", 146, 152, "num"),
    ("pend_count", 152, 158, "num"),
    ("status", 158, 160, "text"),
]
for fname, s, e, kind in CTRL_FIELDS:
    v = ctrl_raw[s:e]
    if kind == "num":
        add_case("control", "control.dat", TIP, fname, "num_bump", "none", edit_fixed_line_slice(ctrl_raw, s, e, bump_digits(v)))
        add_case("control", "control.dat", TIP, fname, "bad_char", "none", edit_fixed_line_slice(ctrl_raw, s, e, bad_digit(v)))
    elif kind == "hex":
        add_case("control", "control.dat", TIP, fname, "hex_flip", "none", edit_fixed_line_slice(ctrl_raw, s, e, flip_hex(v)))
        add_case("control", "control.dat", TIP, fname, "bad_hex", "none", edit_fixed_line_slice(ctrl_raw, s, e, bad_hex(v)))
    else:
        add_case("control", "control.dat", TIP, fname, "char_flip", "none", edit_fixed_line_slice(ctrl_raw, s, e, b"NO"))
add_line_ops("control", "control.dat", TIP, "none")


# 2. master.g0000 and master.g0001 (115-byte binary records, 15 fields)
MAST_FIELDS = [
    ("acct_id", 0, 8, "num"),
    ("agent_id", 8, 20, "text"),
    ("acct_name", 20, 44, "text"),
    ("acct_class", 44, 45, "num"),
    ("tier", 45, 49, "tier"),
    ("status", 49, 50, "status"),
    ("balance", 50, 58, "comp3s"),
    ("credit_limit", 58, 66, "comp3s"),
    ("daily_limit", 66, 74, "comp3s"),
    ("txn_limit", 74, 82, "comp3s"),
    ("hitl_limit", 82, 90, "comp3s"),
    ("last_seq", 90, 94, "comp3u"),
    ("open_date", 94, 102, "date"),
    ("last_post_date", 102, 110, "num"),
    ("post_count", 110, 115, "comp3u"),
]

# Precompute which accounts accrue interest (excluding rate offset accounts) or participate in standing orders in g0001
j1_lines = split_lines(base_files["journal.g0001"])
r1_offset_accts = {pad_line(ln, 64)[12:20] for ln in split_lines(base_files["rates.g0001"])}
int_accts_g1 = set()
stnd_accts_g1 = set()
for ln in j1_lines:
    if ln[77:81] == b"INTR" and ln[45:53] not in r1_offset_accts:
        int_accts_g1.add(ln[45:53])
    if ln[77:81] == b"STND":
        stnd_accts_g1.add(ln[45:53])

for mg in (0, 1):
    mfile = f"master.g{mg:04d}"
    mraw = base_files[mfile]
    recs = [mraw[i:i + 115] for i in range(0, len(mraw), 115)]
    for ri, rec in enumerate(recs):
        acct = rec[:8]
        for fname, s, e, kind in MAST_FIELDS:
            v = rec[s:e]
            meta = {"row": ri, "acct": acct.decode(), "gen": mg, "has_int": acct in int_accts_g1, "has_stnd": acct in stnd_accts_g1}
            def put_rec(new_v):
                nr = rec[:s] + new_v + rec[e:]
                return b"".join(recs[:ri] + [nr] + recs[ri + 1:])
            if kind == "num":
                add_case("master", mfile, mg, fname, "num_bump", "full", put_rec(bump_digits(v)), meta)
                add_case("master", mfile, mg, fname, "bad_char", "full", put_rec(bad_digit(v)), meta)
            elif kind == "date":
                # bump_digits increases date (e.g. 20261201 -> 20261202 or 20261209); also test > next gen date on g0000 row 0
                bumped = b"20261209" if (mg == 0 and ri == 0) else bump_digits(v)
                add_case("master", mfile, mg, fname, "num_bump", "full", put_rec(bumped), meta)
                add_case("master", mfile, mg, fname, "bad_char", "full", put_rec(bad_digit(v)), meta)
            elif kind == "text":
                add_case("master", mfile, mg, fname, "char_flip", "full", put_rec(flip_text(v)), meta)
            elif kind == "tier":
                alt = b"RSRV" if v == b"OPER" else b"OPER"
                add_case("master", mfile, mg, fname, "enum_alt", "full", put_rec(alt), meta)
                add_case("master", mfile, mg, fname, "char_flip", "full", put_rec(b"XXXX"), meta)
            elif kind == "status":
                alt = b"C" if v == b"A" else b"A"
                add_case("master", mfile, mg, fname, "enum_alt", "full", put_rec(alt), meta)
                add_case("master", mfile, mg, fname, "char_flip", "full", put_rec(b"X"), meta)
            elif kind == "comp3s":
                add_case("master", mfile, mg, fname, "comp3_bump", "full", put_rec(comp3_bump(v, True)), meta)
                add_case("master", mfile, mg, fname, "comp3_bad_sign", "full", put_rec(comp3_bad_sign(v)), meta)
                if fname == "balance" and v == b"\x00" * 7 + b"\x0c":
                    add_case("master", mfile, mg, fname, "comp3_neg_zero", "full", put_rec(b"\x00" * 7 + b"\x0d"), meta)
            elif kind == "comp3u":
                add_case("master", mfile, mg, fname, "comp3_bump", "full", put_rec(comp3_bump(v, False)), meta)
                add_case("master", mfile, mg, fname, "comp3_bad_sign", "full", put_rec(comp3_bad_sign(v)), meta)
    add_line_ops("master", mfile, mg, "full", is_binary=True, rec_len=115)


# 3. journal.g0001 and journal.g0002 (160-byte text lines, 12 fields)
JRN_FIELDS = [
    ("gen", 0, 4, "num"),
    ("bus_date", 4, 12, "num"),
    ("entry_seq", 12, 18, "seq"),
    ("txn_ref", 18, 30, "text"),
    ("txn_code", 30, 33, "text"),
    ("agent_id", 33, 45, "text"),
    ("acct_id", 45, 53, "acct"),
    ("counter_acct", 53, 61, "acct"),
    ("sign", 61, 62, "sign"),
    ("amount", 62, 77, "num"),
    ("source", 77, 81, "text"),
    ("memo", 81, 160, "text"),
]

for jg in (1, 2):
    jfile = f"journal.g{jg:04d}"
    lines = split_lines(base_files[jfile])
    # Identify fee-bearing parent debit legs (preceding a FEE debit leg by seq + 2 on same account)
    fee_parent_rows = set()
    for i, ln in enumerate(lines):
        if i + 1 < len(lines):
            nxt = lines[i + 1]
            if (nxt[77:81] == b"FEE " and nxt[61:62] == b"+"
                    and nxt[45:53] == ln[45:53]
                    and int(nxt[12:18]) == int(ln[12:18]) + 2):
                fee_parent_rows.add(i)

    for ri, ln in enumerate(lines):
        padded = pad_line(ln, 160)
        acct = padded[45:53]
        src = padded[77:81].decode()
        code = padded[30:33].decode()
        seq = int(padded[12:18])
        next_same_acct_seq = int(lines[ri + 1][12:18]) if (ri + 1 < len(lines) and lines[ri + 1][45:53] == acct) else None
        prev_same_acct_seq = int(lines[ri - 1][12:18]) if (ri > 0 and lines[ri - 1][45:53] == acct) else None
        other_acct = lines[(ri + 1) % len(lines)][45:53]
        if other_acct == acct:
            other_acct = b"20000007" if acct != b"20000007" else b"20000006"
        meta = {
            "row": ri,
            "src": src,
            "code": code,
            "sign": padded[61:62].decode(),
            "is_fee_parent": ri in fee_parent_rows,
            "seq": seq,
            "next_same_acct_seq": next_same_acct_seq,
            "prev_same_acct_seq": prev_same_acct_seq,
        }
        for fname, s, e, kind in JRN_FIELDS:
            v = padded[s:e]
            if kind == "num":
                add_case("journal", jfile, jg, fname, "num_bump", "full", edit_line_slice(lines, ri, s, e, bump_digits(v), 160), meta)
                add_case("journal", jfile, jg, fname, "bad_char", "full", edit_line_slice(lines, ri, s, e, bad_digit(v), 160), meta)
            elif kind == "seq":
                # +1 keeps order unless seq+1 == next_same_acct_seq or row is fee/fee-parent
                new_seq = f"{seq + 1:06d}".encode()
                m1 = dict(meta, stays_ordered=(next_same_acct_seq is None or seq + 1 < next_same_acct_seq))
                add_case("journal", jfile, jg, fname, "seq_plus1", "full", edit_line_slice(lines, ri, s, e, new_seq, 160), m1)
                add_case("journal", jfile, jg, fname, "bad_char", "full", edit_line_slice(lines, ri, s, e, bad_digit(v), 160), meta)
            elif kind == "acct":
                swap_val = other_acct
                if swap_val == v:
                    swap_val = b"20000006" if v != b"20000006" else b"20000005"
                add_case("journal", jfile, jg, fname, "acct_bump", "full", edit_line_slice(lines, ri, s, e, bump_digits(v), 160), meta)
                add_case("journal", jfile, jg, fname, "acct_swap", "full", edit_line_slice(lines, ri, s, e, swap_val, 160), meta)
            elif kind == "sign":
                flipped = b"-" if v == b"+" else b"+"
                add_case("journal", jfile, jg, fname, "sign_flip", "full", edit_line_slice(lines, ri, s, e, flipped, 160), meta)
                add_case("journal", jfile, jg, fname, "bad_sign", "full", edit_line_slice(lines, ri, s, e, b"X", 160), meta)
            else:
                add_case("journal", jfile, jg, fname, "char_flip", "full", edit_line_slice(lines, ri, s, e, flip_text(v), 160), meta)
    add_line_ops("journal", jfile, jg, "full")


# 4. holds.g0001 and holds.g0002 (128-byte text lines, 9 fields)
HOLD_FIELDS = [
    ("hold_id", 0, 12, "text"),
    ("payer_acct", 12, 20, "num"),
    ("payee_acct", 20, 28, "num"),
    ("amount", 28, 43, "num"),
    ("create_date", 43, 51, "num"),
    ("expiry_date", 51, 59, "num"),
    ("status", 59, 60, "hstat"),
    ("agent_id", 60, 72, "text"),
    ("memo", 72, 128, "text"),
]
for hg in (1, 2):
    hfile = f"holds.g{hg:04d}"
    lines = split_lines(base_files[hfile])
    for ri, ln in enumerate(lines):
        padded = pad_line(ln, 128)
        st = padded[59:60].decode()
        meta = {"row": ri, "status": st}
        for fname, s, e, kind in HOLD_FIELDS:
            v = padded[s:e]
            if kind == "num":
                add_case("holds", hfile, hg, fname, "num_bump", "full", edit_line_slice(lines, ri, s, e, bump_digits(v), 128), meta)
                add_case("holds", hfile, hg, fname, "bad_char", "full", edit_line_slice(lines, ri, s, e, bad_digit(v), 128), meta)
            elif kind == "hstat":
                if st == "O":
                    add_case("holds", hfile, hg, fname, "to_closed", "full", edit_line_slice(lines, ri, s, e, b"R", 128), meta)
                else:
                    add_case("holds", hfile, hg, fname, "to_open", "full", edit_line_slice(lines, ri, s, e, b"O", 128), meta)
                    add_case("holds", hfile, hg, fname, "to_other_closed", "full", edit_line_slice(lines, ri, s, e, b"R", 128), meta)
            else:
                add_case("holds", hfile, hg, fname, "char_flip", "full", edit_line_slice(lines, ri, s, e, flip_text(v), 128), meta)
    add_line_ops("holds", hfile, hg, "full")


# 5. summary.g0001 and summary.g0004 (400-byte single line)
SUM_FIELDS = [
    ("gen_num", 0, 4, "num", "full"),
    ("bus_date", 4, 12, "num", "full"),
    ("dry_run", 12, 13, "yn", "full"),
    ("files_found", 13, 19, "num", "full"),
    ("files_missing", 19, 25, "num", "full"),
    ("files_skipped", 25, 31, "num", "full"),
    ("files_rejected", 31, 37, "num", "full"),
    ("recs_read", 37, 43, "num", "full"),
    ("recs_posted", 43, 49, "num", "full"),
    ("recs_held", 49, 55, "num", "full"),
    ("recs_rejected", 55, 61, "num", "full"),
    ("recs_skipped", 61, 67, "num", "full"),
    ("jrn_legs", 67, 73, "num", "full"),
    ("inv_txn_ok", 73, 74, "yn", "full"),
    ("inv_tb_ok", 74, 75, "yn", "full"),
    ("inv_roll_ok", 75, 76, "yn", "full"),
    ("inv_ctrl_ok", 76, 77, "yn", "full"),
    ("inv_escr_ok", 77, 78, "yn", "full"),
    ("inv_hash_ok", 78, 79, "yn", "full"),
    ("inv_zero_ok", 79, 80, "yn", "full"),
    ("trial_bal", 80, 96, "snum", "full"),
    ("escrow_gl", 96, 112, "snum", "full"),
    ("escrow_reg", 112, 128, "snum", "full"),
    ("round_bal", 128, 144, "snum", "full"),
    ("prev_chain_hash", 144, 208, "hex", "manifest_only"),
    ("mast_hash", 208, 272, "hex", "manifest_only"),
    ("jrn_hash", 272, 336, "hex", "manifest_only"),
    ("chain_hash", 336, 400, "hex", "manifest_only"),
]
for sg in (1, TIP):
    sfile = f"summary.g{sg:04d}"
    sraw = base_files[sfile]
    for fname, s, e, kind, rmode in SUM_FIELDS:
        v = sraw[s:e]
        meta = {"gen": sg, "is_zero": (kind == "snum" and int(v[1:]) == 0)}
        if kind == "num":
            add_case("summary", sfile, sg, fname, "num_bump", rmode, edit_fixed_line_slice(sraw, s, e, bump_digits(v)), meta)
            add_case("summary", sfile, sg, fname, "bad_char", rmode, edit_fixed_line_slice(sraw, s, e, bad_digit(v)), meta)
        elif kind == "yn":
            alt = b"Y" if v == b"N" else b"N"
            add_case("summary", sfile, sg, fname, "enum_alt", rmode, edit_fixed_line_slice(sraw, s, e, alt), meta)
        elif kind == "snum":
            flipped = (b"-" if v[:1] == b"+" else b"+") + v[1:]
            bumped = v[:1] + bump_digits(v[1:])
            add_case("summary", sfile, sg, fname, "sign_flip", rmode, edit_fixed_line_slice(sraw, s, e, flipped), meta)
            add_case("summary", sfile, sg, fname, "amt_bump", rmode, edit_fixed_line_slice(sraw, s, e, bumped), meta)
        elif kind == "hex":
            add_case("summary", sfile, sg, fname, "hex_flip", rmode, edit_fixed_line_slice(sraw, s, e, flip_hex(v)), meta)
    add_line_ops("summary", sfile, sg, "manifest_only")


# 6. merkle.g0001 and merkle.g0004 (103-byte single line)
MERK_FIELDS = [
    ("tag", 0, 8, "text"),
    ("gen", 9, 13, "num"),
    ("depth", 14, 16, "num"),
    ("acct_count", 17, 21, "num"),
    ("root_sum", 22, 38, "snum"),
    ("root_hash", 39, 103, "hex"),
]
for kg in (1, TIP):
    kfile = f"merkle.g{kg:04d}"
    kraw = base_files[kfile]
    for fname, s, e, kind in MERK_FIELDS:
        v = kraw[s:e]
        if kind == "text":
            add_case("merkle", kfile, kg, fname, "enum_alt", "manifest_only", edit_fixed_line_slice(kraw, s, e, b"MST-ROOT"))
            add_case("merkle", kfile, kg, fname, "char_flip", "manifest_only", edit_fixed_line_slice(kraw, s, e, b"MST-BADX"))
        elif kind == "num":
            add_case("merkle", kfile, kg, fname, "num_bump", "manifest_only", edit_fixed_line_slice(kraw, s, e, bump_digits(v)))
            add_case("merkle", kfile, kg, fname, "bad_char", "manifest_only", edit_fixed_line_slice(kraw, s, e, bad_digit(v)))
        elif kind == "snum":
            add_case("merkle", kfile, kg, fname, "sign_flip", "manifest_only", edit_fixed_line_slice(kraw, s, e, b"-" + v[1:]))
            add_case("merkle", kfile, kg, fname, "amt_bump", "manifest_only", edit_fixed_line_slice(kraw, s, e, v[:1] + bump_digits(v[1:])))
        elif kind == "hex":
            add_case("merkle", kfile, kg, fname, "hex_flip", "manifest_only", edit_fixed_line_slice(kraw, s, e, flip_hex(v)))
    add_line_ops("merkle", kfile, kg, "manifest_only")


# 7. manifest.g0001 and manifest.g0004 (20 lines, direct mutation without reseal)
for mfg in (1, TIP):
    mffile = f"manifest.g{mfg:04d}"
    lines = split_lines(base_files[mffile])
    for li, ln in enumerate(lines):
        key = ln.rsplit(b"|", 1)[0].decode()
        val = ln.rsplit(b"|", 1)[1]
        if len(val) == 64:
            nv = flip_hex(val)
        elif val == b"2":
            nv = b"1"
        else:
            nv = flip_text(val)
        out = list(lines)
        out[li] = ln.rsplit(b"|", 1)[0] + b"|" + nv
        add_case("manifest", mffile, mfg, key, "val_flip", "none", b"\n".join(out) + b"\n")
    add_line_ops("manifest", mffile, mfg, "none")


# 8. rates.g0001 (64-byte lines, 5 fields, MF-VER|2 rule 11)
RATE_FIELDS = [
    ("tier", 0, 4, "tier"),
    ("bal_side", 4, 5, "side"),
    ("annual_rate", 5, 12, "rate"),
    ("offset_acct", 12, 20, "acct"),
    ("desc", 20, 64, "text"),
]
rfile = "rates.g0001"
rlines = split_lines(base_files[rfile])
for ri, ln in enumerate(rlines):
    padded = pad_line(ln, 64)
    row_key = padded[:5].decode()  # OPERC, OPERD, RSRVC
    active_rate = row_key in ("OPERC", "RSRVC")
    meta = {"row": ri, "row_key": row_key, "active_rate": active_rate}
    for fname, s, e, kind in RATE_FIELDS:
        v = padded[s:e]
        if kind == "tier":
            alt = b"SYST" if v != b"SYST" else b"OPER"
            add_case("rates", rfile, 1, fname, "enum_alt", "full", edit_line_slice(rlines, ri, s, e, alt, 64), meta)
            add_case("rates", rfile, 1, fname, "bad_val", "full", edit_line_slice(rlines, ri, s, e, b"BADT", 64), meta)
        elif kind == "side":
            alt = b"D" if v == b"C" else b"C"
            add_case("rates", rfile, 1, fname, "enum_alt", "full", edit_line_slice(rlines, ri, s, e, alt, 64), meta)
            add_case("rates", rfile, 1, fname, "bad_val", "full", edit_line_slice(rlines, ri, s, e, b"X", 64), meta)
        elif kind == "rate":
            # +1 ppm (last digit) vs +1% (index 2) vs non-numeric
            add_case("rates", rfile, 1, fname, "rate_plus_1pct", "full", edit_line_slice(rlines, ri, s, e, bump_digits(v, 2), 64), meta)
            add_case("rates", rfile, 1, fname, "rate_plus_1ppm", "full", edit_line_slice(rlines, ri, s, e, bump_digits(v, -1), 64), meta)
            add_case("rates", rfile, 1, fname, "bad_char", "full", edit_line_slice(rlines, ri, s, e, bad_digit(v), 64), meta)
        elif kind == "acct":
            alt = b"40000000" if v != b"40000000" else b"50000000"
            add_case("rates", rfile, 1, fname, "acct_swap", "full", edit_line_slice(rlines, ri, s, e, alt, 64), meta)
            add_case("rates", rfile, 1, fname, "acct_missing", "full", edit_line_slice(rlines, ri, s, e, b"99999999", 64), meta)
        else:
            add_case("rates", rfile, 1, fname, "char_flip", "full", edit_line_slice(rlines, ri, s, e, flip_text(v), 64), meta)
add_line_ops("rates", rfile, 1, "full")


# 9. fees.g0001 (96-byte lines, MF-VER|2 rule 11)
FEE_FIELDS = [
    ("txn_code", 0, 3, "fcode"),
    ("flat_amt", 3, 18, "num"),
    ("bps_rate", 18, 22, "bps"),
    ("min_amt", 22, 37, "bound_min"),
    ("max_amt", 37, 52, "bound_max"),
    ("split_cnt", 52, 53, "scnt"),
    ("split_acct_1", 53, 61, "acct"),
    ("split_wt_1", 61, 65, "wt"),
    ("split_acct_2", 65, 73, "acct"),
    ("split_wt_2", 73, 77, "wt"),
    ("split_acct_3", 77, 85, "unused_slot"),
    ("split_wt_3", 85, 89, "unused_slot"),
    ("filler", 89, 96, "text"),
]
ffile = "fees.g0001"
flines = split_lines(base_files[ffile])
for ri, ln in enumerate(flines):
    padded = pad_line(ln, 96)
    fcode = padded[:3].decode()
    min_v = int(padded[22:37])
    max_v = int(padded[37:52])
    clamped_fixed = (min_v == max_v)
    meta = {"row": ri, "fcode": fcode, "clamped_fixed": clamped_fixed}
    for fname, s, e, kind in FEE_FIELDS:
        v = padded[s:e]
        if kind == "fcode":
            alt = b"HLD" if v == b"XFR" else b"XFR"
            add_case("fees", ffile, 1, fname, "enum_alt", "full", edit_line_slice(flines, ri, s, e, alt, 96), meta)
            add_case("fees", ffile, 1, fname, "bad_val", "full", edit_line_slice(flines, ri, s, e, b"BAD", 96), meta)
        elif kind == "num":
            add_case("fees", ffile, 1, fname, "num_bump", "full", edit_line_slice(flines, ri, s, e, bump_digits(v), 96), meta)
            add_case("fees", ffile, 1, fname, "bad_char", "full", edit_line_slice(flines, ri, s, e, bad_digit(v), 96), meta)
        elif kind == "bps":
            # +100 bps (1%) changes cents on $20 XFR; +1 bps may round to 0 on small amounts
            add_case("fees", ffile, 1, fname, "bps_plus_100", "full", edit_line_slice(flines, ri, s, e, bump_digits(v, 1), 96), meta)
            add_case("fees", ffile, 1, fname, "bad_char", "full", edit_line_slice(flines, ri, s, e, bad_digit(v), 96), meta)
        elif kind == "bound_min":
            # Raise min above computed fee (e.g. 99 cents) vs +1 cent
            add_case("fees", ffile, 1, fname, "min_raise_binding", "full", edit_line_slice(flines, ri, s, e, f"{99:015d}".encode(), 96), meta)
            add_case("fees", ffile, 1, fname, "num_bump", "full", edit_line_slice(flines, ri, s, e, bump_digits(v), 96), meta)
            add_case("fees", ffile, 1, fname, "bad_char", "full", edit_line_slice(flines, ri, s, e, bad_digit(v), 96), meta)
        elif kind == "bound_max":
            # Lower max to 1 cent (binding) vs +1 cent (non-binding)
            add_case("fees", ffile, 1, fname, "max_lower_binding", "full", edit_line_slice(flines, ri, s, e, f"{1:015d}".encode(), 96), meta)
            add_case("fees", ffile, 1, fname, "num_bump", "full", edit_line_slice(flines, ri, s, e, bump_digits(v), 96), meta)
            add_case("fees", ffile, 1, fname, "bad_char", "full", edit_line_slice(flines, ri, s, e, bad_digit(v), 96), meta)
        elif kind == "scnt":
            add_case("fees", ffile, 1, fname, "to_1", "full", edit_line_slice(flines, ri, s, e, b"1", 96), meta)
            add_case("fees", ffile, 1, fname, "bad_val", "full", edit_line_slice(flines, ri, s, e, b"9", 96), meta)
        elif kind == "acct":
            alt = b"50000000" if v != b"50000000" else b"40000000"
            add_case("fees", ffile, 1, fname, "acct_swap", "full", edit_line_slice(flines, ri, s, e, alt, 96), meta)
            add_case("fees", ffile, 1, fname, "acct_missing", "full", edit_line_slice(flines, ri, s, e, b"99999999", 96), meta)
        elif kind == "wt":
            # Change weight substantially (e.g. to 0005) so integer-cent split shares change
            alt_wt = b"0005" if v != b"0005" else b"0900"
            add_case("fees", ffile, 1, fname, "wt_shift", "full", edit_line_slice(flines, ri, s, e, alt_wt, 96), meta)
            add_case("fees", ffile, 1, fname, "bad_char", "full", edit_line_slice(flines, ri, s, e, bad_digit(v), 96), meta)
        elif kind == "unused_slot":
            add_case("fees", ffile, 1, fname, "num_bump", "full", edit_line_slice(flines, ri, s, e, bump_digits(v), 96), meta)
        else:
            add_case("fees", ffile, 1, fname, "char_flip", "full", edit_line_slice(flines, ri, s, e, b"FILLERX", 96), meta)
add_line_ops("fees", ffile, 1, "full")


# 10. standing.g0001 (128-byte lines, 6 fields, MF-VER|2 rule 11)
STND_FIELDS = [
    ("stnd_id", 0, 12, "text"),
    ("rule", 12, 20, "text"),
    ("dr_acct", 20, 28, "acct"),
    ("cr_acct", 28, 36, "acct"),
    ("amount", 36, 51, "num"),
    ("memo", 51, 128, "text"),
]
stfile = "standing.g0001"
stlines = split_lines(base_files[stfile])
for ri, ln in enumerate(stlines):
    padded = pad_line(ln, 128)
    meta = {"row": ri}
    for fname, s, e, kind in STND_FIELDS:
        v = padded[s:e]
        if kind == "num":
            add_case("standing", stfile, 1, fname, "num_bump", "full", edit_line_slice(stlines, ri, s, e, bump_digits(v), 128), meta)
            add_case("standing", stfile, 1, fname, "bad_char", "full", edit_line_slice(stlines, ri, s, e, bad_digit(v), 128), meta)
        elif kind == "acct":
            alt = b"20000004" if v != b"20000004" else b"20000005"
            add_case("standing", stfile, 1, fname, "acct_swap", "full", edit_line_slice(stlines, ri, s, e, alt, 128), meta)
            add_case("standing", stfile, 1, fname, "acct_missing", "full", edit_line_slice(stlines, ri, s, e, b"99999999", 128), meta)
        else:
            add_case("standing", stfile, 1, fname, "char_flip", "full", edit_line_slice(stlines, ri, s, e, flip_text(v), 128), meta)
add_line_ops("standing", stfile, 1, "full")


# 11. pending.g0001 (non-tip, digest-only) and pending.g0004 (tip, col 72 checked by rule 9)
PEND_FIELDS = [
    ("pend_id", 0, 12, "text"),
    ("agent_id", 12, 24, "text"),
    ("dr_acct", 24, 32, "num"),
    ("cr_acct", 32, 40, "num"),
    ("amount", 40, 55, "num"),
    ("create_date", 55, 63, "num"),
    ("expiry_date", 63, 71, "num"),
    ("status", 71, 72, "pstat"),
    ("memo", 72, 128, "text"),
]
for pg in (1, TIP):
    pfile = f"pending.g{pg:04d}"
    plines = split_lines(base_files[pfile])
    for ri, ln in enumerate(plines):
        padded = pad_line(ln, 128)
        st = padded[71:72].decode()
        meta = {"row": ri, "gen": pg, "status": st, "at_tip": (pg == TIP)}
        for fname, s, e, kind in PEND_FIELDS:
            v = padded[s:e]
            if kind == "num":
                add_case("pending", pfile, pg, fname, "num_bump", "full", edit_line_slice(plines, ri, s, e, bump_digits(v), 128), meta)
            elif kind == "pstat":
                alt = b"A" if st == "P" else b"P"
                add_case("pending", pfile, pg, fname, "status_flip", "full", edit_line_slice(plines, ri, s, e, alt, 128), meta)
            else:
                add_case("pending", pfile, pg, fname, "char_flip", "full", edit_line_slice(plines, ri, s, e, flip_text(v), 128), meta)
    add_line_ops("pending", pfile, pg, "full")


# 12. htlc.g0001 (76-byte lines: 1-12 hold_id, 13-76 hashlock)
htfile = "htlc.g0001"
htlines = split_lines(base_files[htfile])
for ri, ln in enumerate(htlines):
    padded = pad_line(ln, 76)
    # Changing hold_id to another non-fee hold survives; changing hold_id to fee-bearing HLD 'ESCROW' fails rule 11!
    add_case("htlc", htfile, 1, "hold_id", "char_flip", "full", edit_line_slice(htlines, ri, 0, 12, flip_text(padded[:12]), 76), {"conflicts_fee_hld": False})
    add_case("htlc", htfile, 1, "hold_id", "conflict_fee_hld", "full", edit_line_slice(htlines, ri, 0, 12, b"ESCROW      ", 76), {"conflicts_fee_hld": True})
    add_case("htlc", htfile, 1, "hashlock", "hex_flip", "full", edit_line_slice(htlines, ri, 12, 76, flip_hex(padded[12:76]), 76), {})
add_line_ops("htlc", htfile, 1, "full")


# 13. rejects.g0001 (160-byte lines, 7 fields, digest-only)
REJ_FIELDS = [
    ("gen", 0, 4, "num"),
    ("bus_date", 4, 12, "num"),
    ("agent_id", 12, 24, "text"),
    ("rec_num", 24, 30, "num"),
    ("txn_ref", 30, 42, "text"),
    ("code", 42, 46, "text"),
    ("detail", 46, 160, "text"),
]
rejfile = "rejects.g0001"
rejlines = split_lines(base_files[rejfile])
for ri, ln in enumerate(rejlines):
    padded = pad_line(ln, 160)
    for fname, s, e, kind in REJ_FIELDS:
        v = padded[s:e]
        nv = bump_digits(v) if kind == "num" else flip_text(v)
        add_case("rejects", rejfile, 1, fname, "mutate", "full", edit_line_slice(rejlines, ri, s, e, nv, 160))
add_line_ops("rejects", rejfile, 1, "full")


# 14. pq-keys.g0001 (pipe-delimited, digest-only)
pqfile = "pq-keys.g0001"
pqlines = split_lines(base_files[pqfile])
for ri, ln in enumerate(pqlines):
    parts = ln.split(b"|")
    for fi, fname in enumerate(("agent_id", "height", "pubkey")):
        np = list(parts)
        np[fi] = flip_hex(np[fi]) if fi == 2 else (bump_digits(np[fi]) if fi == 1 else flip_text(np[fi]))
        out = list(pqlines)
        out[ri] = b"|".join(np)
        add_case("pq-keys", pqfile, 1, fname, "mutate", "full", b"\n".join(out) + b"\n")
add_line_ops("pq-keys", pqfile, 1, "full")


# 15. replay.g0001 (pipe-delimited, digest-only)
rplfile = "replay.g0001"
rpllines = split_lines(base_files[rplfile])
for ri, ln in enumerate(rpllines):
    parts = ln.split(b"|")
    if len(parts) == 3:
        for fi, fname in enumerate(("agent_id", "seq", "file_hash")):
            np = list(parts)
            np[fi] = flip_hex(np[fi]) if fi == 2 else (bump_digits(np[fi]) if fi == 1 else flip_text(np[fi]))
            out = list(rpllines)
            out[ri] = b"|".join(np)
            add_case("replay", rplfile, 1, fname, "mutate", "full", b"\n".join(out) + b"\n")
    elif len(parts) == 2:
        np = [parts[0], bump_digits(parts[1])]
        out = list(rpllines)
        out[ri] = b"|".join(np)
        add_case("replay", rplfile, 1, "files_accepted", "mutate", "full", b"\n".join(out) + b"\n")
add_line_ops("replay", rplfile, 1, "full")


def classify_survivor(c):
    """
    Classify a case that unexpectedly or expectedly passed bin/ledgerbol-verify (rc == 0)
    into one of:
      - 'column_not_read_by_spec' (explicitly documented in SPEC 9.1 / 9.3)
      - 'digest_only_file'        (covered by manifest digest only per SPEC 9.1)
      - 'unexpected_survivor'     (FAILS the sweep!)
    """
    ft = c["file_type"]
    f = c["field"]
    op = c["op"]
    m = c["meta"]

    # Digest-only files per SPEC 9.1
    if ft in ("rejects", "pq-keys", "replay"):
        return "digest_only_file"
    if ft == "pending":
        if not m.get("at_tip", False):
            return "digest_only_file"
        if f == "__line__":
            # At tip, deleting/duplicating a non-P row or swapping rows or CR (pending is not CHECK-LINES checked)
            if op in ("swap", "inject_cr"):
                return "digest_only_file"
            return "unexpected_survivor"
        if f != "status":
            return "digest_only_file"
        return "unexpected_survivor"
    if ft == "htlc":
        if f == "hashlock":
            return "digest_only_file"
        if f == "hold_id" and not m.get("conflicts_fee_hld", False):
            return "digest_only_file"
        if f == "__line__" and op in ("delete", "duplicate", "swap"):
            return "digest_only_file"
        return "unexpected_survivor"

    # Columns not read or non-binding per SPEC 9.1 / 9.3
    if ft == "master":
        if f in ("acct_name", "daily_limit", "txn_limit", "hitl_limit", "last_seq", "last_post_date", "post_count"):
            return "column_not_read_by_spec"
        if f == "agent_id":
            # Hashed into Merkle root, which reseal recomputes; not checked elsewhere
            return "column_not_read_by_spec"
        if f == "open_date":
            if m.get("gen", 0) > 0 or m.get("row", 0) > 0:
                return "column_not_read_by_spec"
            return "unexpected_survivor"
        if f == "acct_class" and op == "num_bump":
            # Class is checked numeric in v2; valid digit only affects class-2 standing-order credit limit
            return "column_not_read_by_spec"
        if f == "credit_limit" and op == "comp3_bump":
            # Credit limit is checked valid COMP-3 in v2; valid value only affects class-2 standing-order cap
            return "column_not_read_by_spec"
        if f == "tier" and (m.get("gen", 0) == 0 or not m.get("has_int", False)):
            return "column_not_read_by_spec"
        if f == "status" and (m.get("gen", 0) == 0 or (not m.get("has_int", False) and not m.get("has_stnd", False))):
            return "column_not_read_by_spec"
        if m.get("gen", 0) == 0 and f in ("acct_class", "credit_limit"):
            return "column_not_read_by_spec"
        return "unexpected_survivor"

    if ft == "journal":
        if f == "memo":
            return "column_not_read_by_spec"
        sched_row = m.get("src") in ("STND", "INTR", "FEE ") or m.get("is_fee_parent", False)
        if f == "entry_seq" and op == "seq_plus1":
            if m.get("stays_ordered", False) and m.get("src") != "FEE " and not m.get("is_fee_parent", False):
                return "column_not_read_by_spec"
            return "unexpected_survivor"
        if f in ("txn_ref", "txn_code", "agent_id", "counter_acct", "source") and not sched_row:
            return "column_not_read_by_spec"
        if f == "counter_acct" and m.get("is_fee_parent", False):
            # Fee check reads fee leg's counter_acct, not the parent XFR/HLD leg's counter_acct
            return "column_not_read_by_spec"
        return "unexpected_survivor"

    if ft == "holds":
        if f in ("hold_id", "payer_acct", "payee_acct", "create_date", "expiry_date", "agent_id", "memo"):
            return "column_not_read_by_spec"
        if f == "amount" and m.get("status") != "O":
            return "column_not_read_by_spec"
        if f == "status" and op == "to_other_closed" and m.get("status") != "O":
            return "column_not_read_by_spec"
        if f == "__line__" and op == "swap":
            # Holds file has no sort-order rule in SPEC 9.2
            return "column_not_read_by_spec"
        if f == "__line__" and op in ("delete", "duplicate"):
            ln = m.get("deleted_line") or m.get("dup_line") or b""
            if len(ln) >= 60 and ln[59:60] != b"O":
                return "column_not_read_by_spec"
        return "unexpected_survivor"

    if ft == "summary":
        if f in ("files_found", "files_missing", "files_skipped", "files_rejected",
                 "recs_read", "recs_posted", "recs_held", "recs_rejected", "recs_skipped") and op == "num_bump":
            return "column_not_read_by_spec"
        if f in ("trial_bal", "escrow_gl", "escrow_reg", "round_bal") and op == "sign_flip" and m.get("is_zero", False):
            # SPEC 9.1: verifier takes '-' before 15 zeros as zero in summary
            return "column_not_read_by_spec"
        return "unexpected_survivor"

    if ft == "rates":
        if f == "desc":
            return "column_not_read_by_spec"
        if not m.get("active_rate", True) and op in ("enum_alt", "rate_plus_1pct", "rate_plus_1ppm", "acct_swap"):
            return "column_not_read_by_spec"
        if f == "annual_rate" and op == "rate_plus_1ppm":
            # 1 ppm change on balances < $1,825 rounds to 0 cents under actual/365 half-even
            return "column_not_read_by_spec"
        if f == "__line__" and op in ("duplicate", "swap"):
            # Duplicate first row or swapping non-conflicting rows produces identical first-match interest
            return "column_not_read_by_spec"
        return "unexpected_survivor"

    if ft == "fees":
        if f in ("split_acct_3", "split_wt_3", "filler"):
            return "column_not_read_by_spec"
        if f in ("min_amt", "max_amt") and op == "num_bump":
            # Non-binding clamp bound change that does not alter any posted fee
            return "column_not_read_by_spec"
        if m.get("clamped_fixed", False) and f in ("flat_amt", "bps_rate", "min_amt") and op in ("num_bump", "bps_plus_100", "min_raise_binding"):
            # When min == max == fee, MATH-FEE clamps min first then max, so flat/bps/min changes yield the same fee
            return "column_not_read_by_spec"
        if f == "__line__" and op in ("duplicate", "swap"):
            # Distinct txn codes (XFR vs HLD) or duplicate first row yields identical first-match fee
            return "column_not_read_by_spec"
        return "unexpected_survivor"

    if ft == "standing":
        if f == "memo":
            return "column_not_read_by_spec"
        if f == "__line__" and op == "swap":
            # Standing orders on distinct accounts with no credit-limit clash commute in multiset check
            return "column_not_read_by_spec"
        return "unexpected_survivor"

    return "unexpected_survivor"


# In --sample mode, select a deterministic stratified sample covering every (file_type, field, op) bucket
if mode == "sample":
    rng = random.Random(seed)
    buckets = collections.defaultdict(list)
    for c in cases:
        # Group by (file_type, field, op, expected_outcome_hint) so both refused and surviving variants are sampled
        cls_hint = classify_survivor(c)
        buckets[(c["file_type"], c["field"], c["op"], cls_hint)].append(c)
    selected = []
    for key in sorted(buckets.keys()):
        pool = buckets[key]
        selected.append(rng.choice(pool))
    run_cases = selected
else:
    run_cases = cases

t0 = time.monotonic()
local = threading.local()
worker_lock = threading.Lock()
worker_idx = [0]


def run_one(c):
    if not hasattr(local, "dir"):
        with worker_lock:
            worker_idx[0] += 1
            wid = worker_idx[0]
        local.dir = os.path.join(work, f"w{wid}")
        shutil.copytree(base_dir, local.dir)
        local.ledger = Ledger(local.dir)
        local.dirty = set()

    L = local.ledger
    # Restore any files modified by the previous test case
    for fname in local.dirty:
        L.put(fname, base_files[fname])
    local.dirty.clear()

    # Apply forgery
    L.put(c["filename"], c["patch_bytes"])
    local.dirty.add(c["filename"])

    # Reseal and track touched files
    rmode = c["reseal_mode"]
    if rmode == "full":
        start = max(c["gen"], 1)
        for g in range(start, TIP + 1):
            local.dirty.add(f"merkle.g{g:04d}")
            local.dirty.add(f"summary.g{g:04d}")
            local.dirty.add(f"manifest.g{g:04d}")
        local.dirty.add("control.dat")
        L.reseal(c["gen"], mode="full")
    elif rmode == "manifest_only":
        local.dirty.add(f"manifest.g{c['gen']:04d}")
        L.reseal(c["gen"], mode="manifest_only")

    try:
        proc = subprocess.run(
            [os.path.join(bin_dir, "ledgerbol-verify")],
            cwd=local.dir,
            capture_output=True,
            text=True,
            timeout=30,
        )
        rc = proc.returncode
        out = proc.stdout + proc.stderr
    except subprocess.TimeoutExpired:
        rc = -1
        out = "TIMEOUT"

    if rc == 1 and "VERIFY RESULT: PASS" not in out:
        status = "refused"
        cls = "refused"
    elif rc == 0 and "VERIFY RESULT: PASS" in out:
        status = "survived"
        cls = classify_survivor(c)
    else:
        status = f"error_rc_{rc}"
        cls = "unexpected_survivor"
    return c, status, cls, out


with ThreadPoolExecutor(max_workers=jobs) as pool:
    results = list(pool.map(run_one, run_cases))

elapsed = time.monotonic() - t0

# Aggregate per file_type and per (file_type, field)
file_stats = collections.defaultdict(lambda: collections.Counter())
col_stats = collections.defaultdict(lambda: collections.Counter())
unexpected = []
errors = []

for c, status, cls, out in results:
    ft = c["file_type"]
    f = c["field"]
    file_stats[ft]["total"] += 1
    file_stats[ft][cls] += 1
    col_stats[(ft, f)]["total"] += 1
    col_stats[(ft, f)][cls] += 1
    if cls == "unexpected_survivor":
        unexpected.append((c, status, out))
    if status.startswith("error_"):
        errors.append((c, status, out))

total = len(results)
refused = sum(1 for _, st, _, _ in results if st == "refused")
col_unread = sum(1 for _, _, cls, _ in results if cls == "column_not_read_by_spec")
dig_only = sum(1 for _, _, cls, _ in results if cls == "digest_only_file")
unexp_n = len(unexpected)

FILE_ORDER = [
    "control", "manifest", "merkle", "summary",
    "master", "journal", "holds",
    "rates", "fees", "standing",
    "pending", "htlc", "rejects", "pq-keys", "replay",
]

if markdown:
    print(f"### Summary (`tools/forge.sh --{mode}`, seed={seed}, {total} forgeries in {elapsed:.1f} s)")
    print()
    print("| File | Forgeries | Refused | Share refused | `column_not_read_by_spec` | `digest_only_file` | `unexpected_survivor` |")
    print("|---|---:|---:|---:|---:|---:|---:|")
    for ft in FILE_ORDER:
        st = file_stats[ft]
        t = st["total"]
        if not t:
            continue
        r = st["refused"]
        pct = 100.0 * r / t
        print(f"| `{ft}` | {t} | {r} | {pct:.1f}% | {st['column_not_read_by_spec']} | {st['digest_only_file']} | {st['unexpected_survivor']} |")
    pct_all = 100.0 * refused / total if total else 0.0
    print(f"| **Total** | **{total}** | **{refused}** | **{pct_all:.1f}%** | **{col_unread}** | **{dig_only}** | **{unexp_n}** |")
    print()
    print("### Per-column breakdown")
    print()
    print("| File | Column / operator | Forgeries | Refused | `column_not_read_by_spec` | `digest_only_file` | `unexpected_survivor` |")
    print("|---|---|---:|---:|---:|---:|---:|")
    for ft in FILE_ORDER:
        cols = sorted([k[1] for k in col_stats if k[0] == ft])
        for f in cols:
            st = col_stats[(ft, f)]
            f_md = f.replace("|", "\\|")
            print(f"| `{ft}` | `{f_md}` | {st['total']} | {st['refused']} | {st['column_not_read_by_spec']} | {st['digest_only_file']} | {st['unexpected_survivor']} |")
else:
    print(f"FORGE SWEEP ({mode}, seed={seed}): total={total} refused={refused} ({100.0*refused/total:.1f}%) "
          f"column_not_read_by_spec={col_unread} digest_only_file={dig_only} unexpected_survivor={unexp_n} ({elapsed:.1f}s)")
    for ft in FILE_ORDER:
        st = file_stats[ft]
        t = st["total"]
        if not t:
            continue
        print(f"  {ft:10s} total={t:4d} refused={st['refused']:4d} ({100.0*st['refused']/t:5.1f}%) "
              f"unread={st['column_not_read_by_spec']:4d} digest_only={st['digest_only_file']:3d} unexpected={st['unexpected_survivor']:2d}")

if unexpected:
    print("\nUNEXPECTED SURVIVORS (FAIL):")
    for c, st, _ in unexpected[:40]:
        print(f"  - {c['filename']} field={c['field']} op={c['op']} status={st} meta={c['meta']}")
    sys.exit(1)

if errors:
    print("\nVERIFIER ERRORS (FAIL):")
    for c, st, out in errors[:20]:
        print(f"  - {c['filename']} field={c['field']} op={c['op']} status={st}\n{out[:300]}")
    sys.exit(1)

print(f"PASS: forge sweep ({mode}, seed={seed}) classified all {total} forgeries with 0 unexpected survivors")
PYEOF
