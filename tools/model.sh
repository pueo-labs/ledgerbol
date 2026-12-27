#!/usr/bin/env bash
# Run each model prefix in a fresh synthetic bank, including repeated seeds.
set -euo pipefail
bin="$(cd "$(dirname "$0")/.." && pwd)/bin"
cases=("$@")
if (( $# == 0 )); then
    for ((seed=1; seed<=24; seed++)); do cases+=("$seed:6"); done
    cases+=(37:40)
fi

# Match sim-gen's PIC 9(9) seed and its 90-night calendar. Validate the
# complete list before any worker starts or uses a value in arithmetic.
for spec in "${cases[@]}"; do
    if ! [[ $spec =~ ^(0|[1-9][0-9]{0,8}):([1-9]|[1-8][0-9]|90)$ ]]; then
        echo "Expected seed:nights (seed 0..999999999, nights 1..90, no leading zeros)" >&2
        exit 2
    fi
done

run_case() {
    local index=$1 seed=$2 nights=$3 i=1 day
    mkdir -p "$work/$index"/{inbox,master,schedules,reports/advice}
    cd "$work/$index"

    step() {
        local rc prefix diff trailer
        if timeout 60 "$bin/$1" "${@:2}" >step.log 2>&1; then
            return 0
        else
            rc=$?
        fi
        # Only a completed model comparison has a replayable first difference.
        # A timeout or a parse failure can also leave a partial step log.
        if [[ $1 == sim-model && $rc == 1 ]]; then
            printf -v prefix 'seed=%09d night=%04d' "$seed" "$i"
            diff="$(grep -m1 '^DIFF ' step.log || true)"
            trailer="$(tail -n1 step.log)"
            if [[ $diff == "DIFF $prefix "?*" expected=["*"] actual=["*"]" &&
                  $trailer =~ ^"SIM-MODEL FAIL $prefix differences="([0-9]{6})$ &&
                  ${BASH_REMATCH[1]} != 000000 ]]; then
                printf '%s\n' "$diff" > "$work/$index.first"
            fi
        fi
        {
            echo "FAIL: seed $seed night $i: $*"
            echo "Replay with ./build.sh model $seed:$i"
            head -20 step.log
        } > "$work/$index.fail"
        exit 1
    }

    step ledgerbol-init 20261201
    for ((i=1; i<=nights; i++)); do
        day="$(date -d "20261201 +$i day" +%Y%m%d)"
        step sim-gen "$seed" "$i" "$day" inbox
        step ledgerbol-batch "$day"
        step sim-model "$seed" "$i" "$day" inbox
    done
    i=$nights
    step ledgerbol-verify
    echo "$nights" > "$work/$index.ok"
}

work="$(mktemp -d /tmp/ledgerbol-model.XXXXXX)"
trap 'rm -rf "$work"' EXIT
export work bin
export -f run_case
if ! for index in "${!cases[@]}"; do
    printf '%s %s\n' "$index" "${cases[index]/:/ }"
done | xargs -P "${BUILD_JOBS:-1}" -n 3 bash -euc 'run_case "$@"' _; then
    for log in "$work"/*.fail; do
        if [[ -f $log ]]; then cat "$log"; fi
    done
    if (( ${#cases[@]} == 2 )) && [[ ${cases[0]} == "${cases[1]}" ]]; then
        if [[ -s $work/0.first && -s $work/1.first ]] && cmp -s "$work/0.first" "$work/1.first"; then
            echo "MATCH: both replays reported the same first model difference"
            cat "$work/0.first"
        else
            echo "UNCONFIRMED: missing or different first model difference"
        fi
    fi
    exit 1
fi
shopt -s nullglob
completed=("$work"/*.ok)
if (( ${#completed[@]} != ${#cases[@]} )); then
    echo "FAIL: not every seed finished"
    exit 1
fi
echo "PASS: ${#cases[@]} seeds, $(awk '{ n += $1 } END { print n }' "${completed[@]}") nights equal to the model"
