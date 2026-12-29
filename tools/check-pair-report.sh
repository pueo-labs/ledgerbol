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
grep -Fx "DIAGNOSIS phase=POST" "$work/result"
[[ $(sed -n '2p' "$work/result") == POST* ]]

# Wall-only control hides phase rows and leaves phase diagnosis unresolved.
awk -v pairs=4 -v wall_only=1 -f tools/pair-report.awk "$work/data" > "$work/wall"
grep -Fx "WALL all=1 AB=1 BA=1 unresolved" "$work/wall"
grep -Fx "DIAGNOSIS unresolved reason=wall-only wall=unresolved" "$work/wall"
if grep -qE '^(LOAD|INGEST|POST|SORT|INV|COMMIT|TOTAL) ' "$work/wall"; then
    echo "FAIL: wall-only control leaked phase rows"
    exit 1
fi

# Identical / order-reversed / sub-tick shifts stay unresolved (reason=none).
for r in 1 2 3 4; do
    order="A B"
    if ((r%2==0)); then order="B A"; fi
    for arm in $order; do
        for p in LOAD INGEST POST SORT INV COMMIT TOTAL WALL; do
            v=50
            if [[ $arm == B && $p == INV ]]; then v=$((r%2 ? 80 : 40)); fi
            metric=phase_ms
            if [[ $p == WALL ]]; then metric=close_wall_ms; fi
            printf 'pair,%s,%s,%s,%s,%07d\n' "$arm" "$r" "$p" "$metric" "$v"
        done
    done
done > "$work/none"
report "$work/none" > "$work/none.out"
grep -Fx "DIAGNOSIS unresolved reason=none" "$work/none.out"

# Exact tie at top stays unresolved (reason=tie).
for r in 1 2 3 4; do
    order="A B"
    if ((r%2==0)); then order="B A"; fi
    for arm in $order; do
        for p in LOAD INGEST POST SORT INV COMMIT TOTAL WALL; do
            v=50
            if [[ $arm == B && ( $p == LOAD || $p == POST ) ]]; then v=80; fi
            metric=phase_ms
            if [[ $p == WALL ]]; then metric=close_wall_ms; fi
            printf 'pair,%s,%s,%s,%s,%07d\n' "$arm" "$r" "$p" "$metric" "$v"
        done
    done
done > "$work/tie"
report "$work/tie" > "$work/tie.out"
grep -Fx "DIAGNOSIS unresolved reason=tie" "$work/tie.out"

# Two distinct slower phases stay unresolved for single-phase diagnosis (reason=multiple).
for r in 1 2 3 4; do
    order="A B"
    if ((r%2==0)); then order="B A"; fi
    for arm in $order; do
        for p in LOAD INGEST POST SORT INV COMMIT TOTAL WALL; do
            v=50
            if [[ $arm == B && $p == LOAD ]]; then v=90; fi
            if [[ $arm == B && $p == POST ]]; then v=70; fi
            metric=phase_ms
            if [[ $p == WALL ]]; then metric=close_wall_ms; fi
            printf 'pair,%s,%s,%s,%s,%07d\n' "$arm" "$r" "$p" "$metric" "$v"
        done
    done
done > "$work/multi"
report "$work/multi" > "$work/multi.out"
grep -Fx "DIAGNOSIS unresolved reason=multiple" "$work/multi.out"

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
    if awk -v pairs=4 -v wall_only=1 -f tools/pair-report.awk "$work/bad" > "$work/out" 2>&1; then
        echo "FAIL: wall-only mode accepted malformed timing rows ($mutation)"
        exit 1
    fi
    grep -q '^FAIL:' "$work/out"
done
echo "PASS: paired timing controls"
