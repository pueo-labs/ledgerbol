#!/usr/bin/env bash
# Interrupts a close at every write boundary, in turn, and checks that recovery
# always gives the old generation or the complete new one, byte for byte. The
# same is done to recovery itself. Then flips bits in the committed files and
# checks that ledgerbol-verify reports every one.
#
# Three faults are used: the process is killed at the call, the disk is full for
# that one write, or the disk is full from that write on. Loss of power is not
# simulated, but the order in which files are synced to disk is checked.
#
# Usage: tools/faults.sh [seed ...]     default seed: 42
# Needs strace, which stops the close at one chosen system call. Local only,
# no network. Everything is written under one temporary directory and removed.
set -euo pipefail

BIN="$(cd "$(dirname "$0")/.." && pwd)/bin"
for seed in "$@"; do
    [[ "$seed" =~ ^[0-9]{1,9}$ ]] || { echo "USAGE: tools/faults.sh [seed ...]   a seed is a number, not '$seed'" >&2; exit 2; }
done
JOBS="$(nproc 2>/dev/null || echo 2)"
if [ "$JOBS" -gt 4 ]; then JOBS=4; fi
command -v strace >/dev/null 2>&1 || { echo "FAIL: strace is required for the fault simulation" >&2; exit 1; }
WORK="$(mktemp -d "${TMPDIR:-/tmp}/ledgerbol-faults.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
export BIN WORK

# Digest of every file a generation is judged by, ignoring leftovers of a
# generation that never committed. Times differ between runs, so metrics and
# lock text are left out; advice and statements are not ledger evidence.
ledger_digest() { # <dir>
    (
        cd "$1"
        g="$(cut -c1-4 master/control.dat)"
        find master schedules -type f ! -name 'metrics.g*' ! -name batch.lock ! -name '*.tmp' ! -name '*.wrk' \
            | sort | awk -v g="$g" '{ n = $0; sub(/.*\.g/, "", n) } n ~ /^[0-9][0-9][0-9][0-9]$/ && n + 0 > g + 0 { next } { print }' \
            | xargs sha256sum | sha256sum
    )
}
export -f ledger_digest

# One interrupted close. Prints OLD, NEW or a FAIL line.
one_fault() { # <case-dir> <program> <arg> <syscall> <n> <fault>
    local c="$1" prog="$2" arg="$3" sc="$4" n="$5" fault="$6"
    local d="$c/run-$sc-$n-${fault%%=*}-${fault##*=}" rc=0 id="$prog $sc #$n $fault" now when="$n" out
    if [ "$fault" = "error=ENOSPC-ALL" ]; then when="$n+"; fi
    cp -r "$c/before" "$d"
    (cd "$d" && exec strace -f -o /dev/null -e "trace=$sc" -e "inject=$sc:${fault%-ALL}:when=$when" \
        "$BIN/$prog" "$arg") >"$d.log" 2>&1 || rc=$?
    fail() { echo "FAIL: $id: $1"; tail -n 4 "$d.log" "$d.rec" 2>/dev/null | sed 's/^/    /'; }
    # strace passes on the kill, so any other result means the fault never fired
    if [ "$fault" = "signal=KILL" ] && [ "$rc" -ne 137 ]; then fail "the kill did not happen (rc=$rc)"; return 0; fi
    if ! (cd "$d" && "$BIN/ledgerbol-recover" --writer-stopped) >"$d.rec" 2>&1; then
        fail "recovery refused"; return 0
    fi
    now="$(ledger_digest "$d")"
    if [ "$now" = "$(cat "$c/old.sum")" ]; then
        out=OLD
        if [ "$rc" -eq 0 ]; then fail "the close reported success but did not commit"; return 0; fi
        (cd "$d" && "$BIN/$prog" "$arg") >"$d.log" 2>&1 || { fail "rerun after recovery failed"; return 0; }
        now="$(ledger_digest "$d")"
    else
        out=NEW
    fi
    # What recovery tells the operator to do next must be true
    if grep -q "did not commit. Run it again" "$d.rec" && [ "$out" != OLD ]; then
        fail "recovery said to run a committed close again"; return 0
    fi
    if grep -q "Do not run" "$d.rec" && [ "$out" != NEW ]; then
        fail "recovery said a lost close had committed"; return 0
    fi
    if [ "$now" != "$(cat "$c/new.sum")" ]; then fail "neither the old nor the new generation ($out)"; return 0; fi
    if ! (cd "$d" && "$BIN/ledgerbol-verify") >"$d.log" 2>&1; then fail "verify failed after recovery"; return 0; fi
    if grep -q '^LOCKED' "$d/master/batch.lock"; then fail "the lock is still held"; return 0; fi
    if [ -e "$d/master/control.next" ]; then fail "control.next left behind"; return 0; fi
    echo "$out"
    rm -rf "$d" "$d.log" "$d.rec"
}
export -f one_fault

# Every file the commit relies on must be on disk before the next step begins,
# or a power cut could keep the later step and lose the earlier one.
sync_order() { # <trace> <program> ; prints one line per file synced too late
    awk -v p="$2" '
        { sub(/^[0-9]+ +/, "") }
        function base(x) { sub(/.*\//, "", x); sub(/>.*/, "", x); return x }
        function flushed(why,   f) { for (f in dirty) if (f !~ /\.(tmp|wrk)$|^metrics|\.txt$/) print f " not synced before " why }
        /^write\(/ { f = $1; if (f ~ /\/(master|schedules)\//) { dirty[base(f)] = 1; wrote++ } next }
        /^f(data)?sync\(/ { if ($NF == "0") delete dirty[base($1)]; next }
        /^openat\(.*control\.next.*O_TRUNC/ { flushed("control.next is written"); a++ }
        /^openat\(.*control\.dat.*O_TRUNC/ { flushed("control.dat is emptied"); b++ }
        /^unlink(at)?\(.*control\.next/ { flushed("control.next is removed"); c++ }
        END {
            if (!wrote || !b || !c || (p != "ledgerbol-recover" && !a)) print "the trace shows no complete commit"
        }
    ' "$1"
}

# arm64 Linux has no unlink call, only unlinkat, so both names are followed.
sweep() { # <case-dir> <label> <program> <arg>
    local c="$1" label="$2" prog="$3" arg="$4" w o n t0="$SECONDS"
    cp -r "$c/before" "$c/ref"
    (cd "$c/ref" && strace -f -y -o "$c/trace" -e "trace=openat,write,?unlink,unlinkat,fsync,fdatasync" "$BIN/$prog" "$arg" >/dev/null)
    sync_order "$c/trace" "$prog" > "$c/late"
    if [ -s "$c/late" ]; then echo "FAIL: $label: sync order"; cat "$c/late"; return 1; fi
    # Recovery starts from an unfinished commit, so only the new one is right
    if [ "$prog" = ledgerbol-recover ]; then echo none > "$c/old.sum"; else ledger_digest "$c/before" > "$c/old.sum"; fi
    ledger_digest "$c/ref" > "$c/new.sum"
    # A close whose lock did not reach the disk must not go on
    if [ "$prog" != ledgerbol-recover ]; then
        o="$(awk '/ write\(/ { k++ } / write\(.*batch\.lock/ { print k; exit }' "$c/trace")"
        cp -r "$c/before" "$c/nolock"; w=0
        (cd "$c/nolock" && strace -f -o /dev/null -e trace=write -e "inject=write:error=ENOSPC:when=$o" "$BIN/$prog" "$arg") >/dev/null 2>&1 || w=$?
        if [ "$w" -ne 4 ] || [ "$(ledger_digest "$c/nolock")" != "$(cat "$c/old.sum")" ]; then
            echo "FAIL: $label: went on without a lock on disk (rc=$w)"; return 1
        fi
        rm -rf "$c/nolock"
    fi
    # A call number is worth stopping at when it creates, empties, fills or
    # removes a real file. Reads and /dev/null change nothing.
    awk -v p="$prog" -v a="$arg" -v c="$c" '
        { sub(/^[0-9]+ +/, ""); s = $0; sub(/\(.*/, "", s); n[s]++ }
        s == "openat" { fd = $NF; real[fd] = (/O_WRONLY|O_RDWR/ && !/\/dev\//) }
        s == "openat" && real[$NF] { emit("openat", "signal=KILL"); next }
        s == "unlink" || s == "unlinkat" { emit(s, "signal=KILL"); next }
        s == "write" { f = $0; sub(/^write\(/, "", f); sub(/,.*/, "", f)
            if (real[f]) { emit("write", "signal=KILL"); emit("write", "error=ENOSPC"); emit("write", "error=ENOSPC-ALL") } }
        function emit(k, x) { printf "%s\n%s\n%s\n%s\n%s\n%s\n", c, p, a, k, n[k], x }
    ' "$c/trace" > "$c/points"
    # Bash reports each killed close on stderr, which is the point, not an error
    xargs -d '\n' -n 6 -P "$JOBS" bash -c 'one_fault "$@"' _ < "$c/points" > "$c/results" 2>/dev/null || true
    n="$(($(wc -l < "$c/points") / 6))"
    o="$(grep -c '^OLD$' "$c/results" || true)"; w="$(grep -c '^NEW$' "$c/results" || true)"
    if [ "$((o + w))" -ne "$n" ] || [ "$w" -eq 0 ] || { [ "$o" -eq 0 ] && [ "$prog" != ledgerbol-recover ]; }; then
        grep -v '^OLD$\|^NEW$' "$c/results" | head -60 || true
        echo "FAIL: $label: $((o + w)) of $n faults recovered"
        return 1
    fi
    echo "PASS: $label: $((o + w)) faults, $o kept the old generation and $w finished the new one ($((SECONDS - t0)) s)"
}

# Stop a close after it emptied control.dat and before it wrote the new record
crash_in_commit() { # <dir> <program> <arg>
    local n
    cp -r "$1" "$1.probe"
    (cd "$1.probe" && strace -f -o "$1.trace" -e trace=openat,write "$BIN/$2" "$3" >/dev/null)
    n="$(awk '/ write\(/ { k++ } /master\/control.dat.*O_TRUNC/ { print k + 1; exit }' "$1.trace")"
    rm -rf "$1.probe" "$1.trace"
    { (cd "$1" && exec strace -f -o /dev/null -e trace=write -e "inject=write:signal=KILL:when=$n" "$BIN/$2" "$3") || true; } >/dev/null 2>&1
}

corruption_sweep() { # <ledger dir> <seed>
    python3 -I - "$1" "$2" "$BIN" "$JOBS" <<'PYEOF'
import os, random, shutil, subprocess, sys, threading
from concurrent.futures import ThreadPoolExecutor

src, seed, bin_dir, jobs = sys.argv[1], int(sys.argv[2]), sys.argv[3], int(sys.argv[4])
rng, local, lock, made = random.Random(seed), threading.local(), threading.Lock(), [0]
# Known gaps: working files, the lock and timings carry no ledger evidence
skip = lambda f: f == "batch.lock" or f.startswith("metrics.g") or f.endswith((".tmp", ".wrk"))
cases = []
for name in sorted(os.listdir(src + "/master")):
    size = os.path.getsize(f"{src}/master/{name}")
    if skip(name) or size == 0:
        continue
    # The commit record is small and decides everything, so test all of it
    spots = range(size) if name == "control.dat" else {0, size - 1} | {rng.randrange(size) for _ in range(12)}
    cases += [(name, at, 1 << rng.randrange(8)) for at in spots]

def flip(case):
    name, at, bit = case
    if not hasattr(local, "dir"):
        with lock:
            made[0] += 1
            local.dir = f"{src}.flip{made[0]}"
        shutil.copytree(src, local.dir)
    path = f"{local.dir}/master/{name}"
    good = open(path, "rb").read()
    bad = bytearray(good)
    bad[at] ^= bit
    open(path, "wb").write(bad)
    try:
        run = subprocess.run([bin_dir + "/ledgerbol-verify"], cwd=local.dir, capture_output=True, timeout=30)
        result = "missed" if run.returncode == 0 else "caught" if run.returncode == 1 else f"rc={run.returncode}"
    except subprocess.TimeoutExpired:
        result = "hung"
    open(path, "wb").write(good)
    return result, name, at, bit

with ThreadPoolExecutor(jobs) as pool:
    done = list(pool.map(flip, cases))
wrong = [d for d in done if d[0] != "caught"]
for result, name, at, bit in wrong[:20]:
    print(f"FAIL: seed {seed} flip of bit {bit} at byte {at} of {name}: {result}")
if wrong or not done:
    sys.exit(f"FAIL: verify reported {len(done) - len(wrong)} of {len(done)} flipped bits")
print(f"PASS: seed {seed} verify reported all {len(done)} flipped bits in committed files")
PYEOF
}

for seed in "${@:-42}"; do
    c="$WORK/nightly-$seed"; mkdir -p "$c/before"
    # The night under test posts transfers and rotates a signing key
    (
        cd "$c/before"; mkdir -p inbox master schedules reports/advice
        "$BIN/ledgerbol-init" 20261201 >/dev/null
        "$BIN/ledgerbol-gen" RING "$seed" 4 20261202 1 inbox >/dev/null
        "$BIN/ledgerbol-batch" 20261202 >/dev/null
        "$BIN/ledgerbol-gen" RING "$seed" 4 20261203 2 inbox >/dev/null
        "$BIN/ledgerbol-pq" KEYGEN "old-$seed" 01 "$c/old.pub" >/dev/null
        "$BIN/ledgerbol-pq" KEYGEN "new-$seed" 01 "$c/new.pub" >/dev/null
        printf '%-12s|01|%s\n' RESEARCHER "$(cut -d'|' -f3 "$c/old.pub")" > schedules/pq-keys.dat
        printf 'H|RESEARCHER|2|20261203|20000001\nD|ROT-1|ROT|20000001|20000001| |0.00|1|NONE|%s\n' \
            "$(cut -d'|' -f3 "$c/new.pub")" > "$c/rot.pipe"
        "$BIN/ledgerbol-inbox" BUILD "$c/rot.pipe" inbox/RESEARCHER.txn >/dev/null
        "$BIN/ledgerbol-pq" SIGN "old-$seed" 01 0001 RESEARCHER inbox/RESEARCHER.txn inbox/RESEARCHER.sig >/dev/null
    )
    sweep "$c" "seed $seed nightly close" ledgerbol-batch 20261203
    if ! grep -q "$(cut -d'|' -f3 "$c/new.pub")" "$c/ref/schedules/pq-keys.dat"; then
        echo "FAIL: the workload did not rotate a key"; exit 1
    fi

    m="$WORK/period-$seed"; mkdir -p "$m"; cp -r "$c/ref" "$m/before"
    sweep "$m" "seed $seed period close" ledgerbol-close 20261204

    r="$WORK/recover-$seed"; mkdir -p "$r"; cp -r "$c/before" "$r/before"
    crash_in_commit "$r/before" ledgerbol-batch 20261203
    if [ -s "$r/before/master/control.dat" ]; then echo "FAIL: control.dat was not emptied"; exit 1; fi
    sweep "$r" "seed $seed recovery" ledgerbol-recover --writer-stopped
    if [ "$(cat "$r/new.sum")" != "$(cat "$c/new.sum")" ]; then
        echo "FAIL: a recovered commit differs from an uninterrupted one"; exit 1
    fi
    corruption_sweep "$m/ref" "$seed"
done
