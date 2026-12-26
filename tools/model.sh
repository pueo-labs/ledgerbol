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
        if ! timeout 60 "$bin/$1" "${@:2}" >step.log 2>&1; then
            {
                echo "FAIL: seed $seed night $i: $*"
                echo "Replay with ./build.sh model $seed:$i"
                head -20 step.log
            } > "$work/$index.fail"
            exit 1
        fi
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
    exit 1
fi
shopt -s nullglob
completed=("$work"/*.ok)
if (( ${#completed[@]} != ${#cases[@]} )); then
    echo "FAIL: not every seed finished"
    exit 1
fi
echo "PASS: ${#cases[@]} seeds, $(awk '{ n += $1 } END { print n }' "${completed[@]}") nights equal to the model"
