#!/usr/bin/env bash
# Runs the batch window experiment (docs/window-experiment.md, issue #15).
# Each seed is closed by the real ledgerbol-batch with limits off and on.
#
# Usage: tools/window.sh [seeds] [csv-file]     default: 100 seeds, table only
# Local only, no network. Works under one temporary directory and removes it.
set -euo pipefail

BIN="$(cd "$(dirname "$0")/.." && pwd)/bin"
SEEDS="${1:-100}"
if [ $# -gt 2 ] || ! [[ "$SEEDS" =~ ^[1-9][0-9]{0,5}$ ]]; then
    echo "USAGE: tools/window.sh [number of seeds, 1 or more] [csv-file]" >&2; exit 2
fi
# Found out now, not after all the trials
if [ -n "${2:-}" ] && ! : >> "$2"; then echo "FAIL: cannot write $2" >&2; exit 4; fi
JOBS="$(nproc 2>/dev/null || echo 2)"
if [ "$JOBS" -gt 4 ]; then JOBS=4; fi
WORK="$(mktemp -d "${TMPDIR:-/tmp}/ledgerbol-window.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
export BIN WORK

# Two banks to copy from: limits as opened, and limits switched off. The
# agent starts with 10,000.00 in both.
for caps in ON OFF; do
    b="$WORK/bank-$caps"; mkdir -p "$b/inbox" "$b/master" "$b/schedules" "$b/reports/advice"
    (
        cd "$b"
        "$BIN/ledgerbol-init" 20261201 >/dev/null
        {
            echo 'H|OPERATOR|1|20261202|12000000'
            echo 'D|FUND|XFR|51000000|20000001| |8990.00|0|NONE|EXPERIMENT FUNDING'
            if [ "$caps" = OFF ]; then
                for lim in TXN DAY HITL; do echo "D|OFF-$lim|LIM|20000001|20000001| |0.00|0|$lim|LIMIT OFF"; done
            fi
        } > fund.pipe
        "$BIN/ledgerbol-inbox" BUILD fund.pipe inbox/OPERATOR.txn >/dev/null
        "$BIN/ledgerbol-batch" 20261202 >/dev/null
        rm inbox/OPERATOR.txn fund.pipe
        if [ -s master/rejects.g0001 ]; then echo "FAIL: the funding night was refused"; cat master/rejects.g0001; exit 1; fi
    )
done

close_day() { # <bank> <day> <inbox file>
    cp "$3" "$1/inbox/RESEARCHER.txn"
    (cd "$1" && "$BIN/ledgerbol-batch" "2026120$(($2 + 2))" >/dev/null)
}
export -f close_day

one_trial() { # <seed> <fault>
    set -euo pipefail
    local t="$WORK/t-$1-$2" caps d n
    mkdir "$t"
    "$BIN/window-lab" GEN "$1" "$2" "$t"
    for caps in OFF ON; do
        cp -r "$WORK/bank-$caps" "$t/$caps"
        for d in 1 2 3 4; do close_day "$t/$caps" "$d" "$t/day$d.txn"; done
        (cd "$t/$caps" && "$BIN/window-lab" SCORE "$1" "$2" "$caps" ..) >> "$t/score"
    done
    mv "$t/score" "$WORK/score-$1-$2"
    # The instant arms rest on this: a payment's outcome does not depend on the
    # payments after it. Close day 2 again without its second half and compare.
    if [ "$1" -le 3 ]; then
        n="$(($(wc -l < "$t/day2.txn") / 2))"
        awk -v n="$n" 'NR == 1 { print "H|RESEARCHER|2|20261204|20000001"; next }
            NR <= n && /^D/ { printf "D|%s|XFR|20000001|%s| |%d.%s|0|NONE|%s\n", substr($0, 2, 12), substr($0, 25, 8),
                substr($0, 34, 13), substr($0, 47, 2), substr($0, 61, 9) }' "$t/day2.txn" > "$t/half.pipe"
        "$BIN/ledgerbol-inbox" BUILD "$t/half.pipe" "$t/half.txn" >/dev/null
        for caps in OFF ON; do
            cp -r "$WORK/bank-$caps" "$t/half-$caps"
            close_day "$t/half-$caps" 1 "$t/day1.txn"; close_day "$t/half-$caps" 2 "$t/half.txn"
            for d in "$caps" "half-$caps"; do
                { grep '^.\{33\}RESEARCHER' "$t/$d/master/journal.g0003" | grep '+[0-9]\{15\}INBX' | grep -o 'ITEM [0-9]*' | sed 's/^/POSTED /'
                  awk '/RESEARCHER/ { print "REFUSED " substr($0, 25, 6) " " substr($0, 43, 4) }' "$t/$d/master/rejects.g0003"
                } | awk -v n="$n" '{ k = ($1 == "POSTED") ? $3 : $2 } k + 0 <= n' | sort > "$t/$d.out"
            done
            if [ ! -s "$t/$caps.out" ] || ! cmp -s "$t/$caps.out" "$t/half-$caps.out"; then
                echo "FAIL: seed $1 $2 limits $caps: a cut-off day gives other outcomes" >&2
                diff "$t/$caps.out" "$t/half-$caps.out" | head -5 >&2
                return 1
            fi
        done
        echo ok > "$WORK/prefix-$1-$2"
    fi
    rm -rf "$t"
}
export -f one_trial

for s in $(seq 1 "$SEEDS"); do for f in CLEAN LOOP PAYEE AMOUNT RETRY LEAK; do echo "$s $f"; done; done \
    | xargs -P "$JOBS" -L 1 bash -c 'one_trial "$@"' _ || { echo "FAIL: window experiment"; exit 1; }
# Sorted by name, so the result does not depend on which trial ended first
find "$WORK" -maxdepth 1 -name 'score-*' | sort | xargs cat > "$WORK/all"
[ "$(wc -l < "$WORK/all")" -eq "$((SEEDS * 124))" ] || { echo "FAIL: missing score lines"; exit 1; }
if [ -n "${2:-}" ]; then "$BIN/window-lab" SUM < "$WORK/all" > "$2"; fi
"$BIN/window-lab" TABLE < "$WORK/all"
echo "PASS: $SEEDS seeds, every payment has exactly one outcome, $(find "$WORK" -name 'prefix-*' | wc -l) cut-off days gave the same outcomes"
