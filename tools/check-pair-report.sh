#!/usr/bin/env bash
# Synthetic timing controls. Wall times do not decide CI success.
set -euo pipefail
work="$(mktemp -d /tmp/ledgerbol-pair-test.XXXXXX)"
trap 'rm -rf "$work"' EXIT
report() { awk -v pairs=4 -f tools/pair-report.awk "$1"; }
for r in 1 2 3 4; do
    order="A B"
    if ((r%2==0)); then order="B A"; fi
    for arm in $order; do
        for p in LOAD INGEST POST SORT INV COMMIT TOTAL WALL; do
            v=50
            if [[ $arm == B ]]; then
                case "$p" in
                    POST) v=$((70+10*r)) ;;
                    SORT) v=30 ;;
                    INV) v=$((r%2 ? 90 : 40)) ;;
                    WALL) v=51 ;;
                esac
            fi
            metric=phase_ms
            if [[ $p == WALL ]]; then metric=close_wall_ms; fi
            printf 'pair,%s,%s,%s,%s,%07d\n' "$arm" "$r" "$p" "$metric" "$v"
        done
    done
done > "$work/data"
report "$work/data" > "$work/result"
{ echo "suite,arm,rep,item,metric,value"; cat "$work/data"; } | report - > "$work/header"
cmp "$work/result" "$work/header"
grep -Fx "POST all=45 AB=40 BA=50 slower" "$work/result"
grep -Fx "SORT all=-20 AB=-20 BA=-20 faster" "$work/result"
grep -Fx "INV all=15 AB=40 BA=-10 unresolved" "$work/result"
grep -Fx "WALL all=1 AB=1 BA=1 unresolved" "$work/result"
[[ $(sed -n '2p' "$work/result") == POST* ]]
if awk -v pairs=3 -f tools/pair-report.awk "$work/data" > "$work/out" 2>&1; then
    echo "FAIL: accepted unbalanced pair count"
    exit 1
fi
for mutation in '1d' '2p' '1s/LOAD/POST/' '1s/,A,/,B,/' '1s/50$/50x/' '$d'; do
    sed "$mutation" "$work/data" > "$work/bad"
    if report "$work/bad" > "$work/out" 2>&1; then
        echo "FAIL: accepted malformed timing rows ($mutation)"
        exit 1
    fi
    grep -q '^FAIL:' "$work/out"
done
echo "PASS: paired timing controls"
