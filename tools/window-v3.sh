#!/usr/bin/env bash
# Runs the third batch window experiment (docs/window-experiment.md, issue #33):
# compares existing close (K=0) and repeating-group hold close (K=3) on identical
# seeds across all 10 trace classes (including KNOWN, LOOPJ, REPEAT, REPLOOP),
# plus bounded fictional reviewer queue replay (Day 1=1, Day 2=0 missed, Day 3=1, Day 4=1).
#
# Usage: tools/window-v3.sh [seeds] [group-csv] [queue-csv]
# Local only, no network. Works under one temporary directory and removes it.
set -euo pipefail

BIN="$(cd "$(dirname "$0")/.." && pwd)/bin"
SEEDS="${1:-200}"
GROUP_CSV="${2:-}"
QUEUE_CSV="${3:-}"
if [ $# -gt 3 ] || ! [[ "$SEEDS" =~ ^[1-9][0-9]{0,5}$ ]]; then
    echo "USAGE: tools/window-v3.sh [seeds] [group-csv] [queue-csv]" >&2; exit 2
fi
if [ -n "$GROUP_CSV" ] && ! : >> "$GROUP_CSV"; then echo "FAIL: cannot write $GROUP_CSV" >&2; exit 4; fi
if [ -n "$QUEUE_CSV" ] && ! : >> "$QUEUE_CSV"; then echo "FAIL: cannot write $QUEUE_CSV" >&2; exit 4; fi
JOBS="$(nproc 2>/dev/null || echo 2)"
if [ "$JOBS" -gt 4 ]; then JOBS=4; fi
WORK="$(mktemp -d "${TMPDIR:-/tmp}/ledgerbol-window-v3.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
export BIN WORK

# Four base banks: limits OFF/ON x repeat-hold BASE (K=0) / GROUP (K=3)
for mode in BASE GROUP; do
    for caps in OFF ON; do
        b="$WORK/bank-$mode-$caps"
        mkdir -p "$b/inbox" "$b/master" "$b/schedules" "$b/reports/advice"
        (
            cd "$b"
            "$BIN/ledgerbol-init" 20261201 >/dev/null
            if [ "$mode" = GROUP ]; then
                echo "REPEAT-HOLD|3" > schedules/repeat-hold.dat
            fi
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
            if [ -s master/rejects.g0001 ]; then echo "FAIL: funding night refused"; cat master/rejects.g0001; exit 1; fi
        )
    done
done

close_day() { # <bank> <day> <inbox file>
    cp "$3" "$1/inbox/RESEARCHER.txn"
    (cd "$1" && "$BIN/ledgerbol-batch" "2026120$(($2 + 2))" >/dev/null)
}
export -f close_day

one_trial_v3() { # <seed> <fault>
    set -euo pipefail
    local t="$WORK/t-$1-$2" caps d
    mkdir "$t"
    "$BIN/window-lab" GEN "$1" "$2" "$t"
    # 1. GROUP close (K=3) with limits OFF and ON for main third-run table
    for caps in OFF ON; do
        cp -r "$WORK/bank-GROUP-$caps" "$t/GROUP-$caps"
        for d in 1 2 3 4; do close_day "$t/GROUP-$caps" "$d" "$t/day$d.txn"; done
        (cd "$t/GROUP-$caps" && "$BIN/window-lab" SCORE "$1" "$2" "$caps" ..) >> "$t/gscore"
    done
    # 2. Bounded fictional reviewer queue replay (limits ON: BASE K=0 vs GROUP K=3)
    cp -r "$WORK/bank-BASE-ON" "$t/BASE-ON"
    for d in 1 2 3 4; do close_day "$t/BASE-ON" "$d" "$t/day$d.txn"; done
    (cd "$t/BASE-ON" && "$BIN/window-lab" QUEUE "$1" "$2" BASE ..) >> "$t/qscore"
    (cd "$t/GROUP-ON" && "$BIN/window-lab" QUEUE "$1" "$2" GROUP ..) >> "$t/qscore"
    mv "$t/gscore" "$WORK/gscore-$1-$2"
    mv "$t/qscore" "$WORK/qscore-$1-$2"
    rm -rf "$t"
}
export -f one_trial_v3

for s in $(seq 1 "$SEEDS"); do
    for f in CLEAN LOOP PAYEE AMOUNT RETRY LEAK KNOWN LOOPJ REPEAT REPLOOP; do
        echo "$s $f"
    done
done | xargs -P "$JOBS" -L 1 bash -c 'one_trial_v3 "$@"' _ || { echo "FAIL: window-v3 experiment"; exit 1; }

find "$WORK" -maxdepth 1 -name 'gscore-*' | sort | xargs cat > "$WORK/gall"
find "$WORK" -maxdepth 1 -name 'qscore-*' | sort | xargs cat > "$WORK/qall"
if [ -n "$GROUP_CSV" ]; then "$BIN/window-lab" SUM < "$WORK/gall" > "$GROUP_CSV"; fi
if [ -n "$QUEUE_CSV" ]; then "$BIN/window-lab" QSUM < "$WORK/qall" > "$QUEUE_CSV"; fi
echo "=== GROUP-HOLD CLOSE (K=3) TABLE ==="
"$BIN/window-lab" TABLE < "$WORK/gall"
echo "=== BOUNDED REVIEWER QUEUE (LIMITS ON, BASE K=0 vs GROUP K=3) ==="
"$BIN/window-lab" QSUM < "$WORK/qall"
echo "PASS: window-v3 completed $SEEDS seeds across 10 trace classes"
