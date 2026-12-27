#!/usr/bin/env bash
# Synthetic controls for the test runner only. The real model runs afterward.
set -euo pipefail
work="$(mktemp -d /tmp/ledgerbol-model-check.XXXXXX)"
trap 'rm -rf "$work"' EXIT
mkdir "$work"/{tools,bin}
cp tools/model.sh "$work/tools"
cd "$work"
cat > bin/control <<'CONTROL'
#!/usr/bin/env bash
set -eu
case "${0##*/}" in
    ledgerbol-init) mkdir initialized ;;
    sim-gen) echo "$2 $3" > generated ;;
    ledgerbol-batch) test -s generated ;;
    sim-model)
        test "$(cat generated)" = "$2 $3"
        if [[ $1 == 17 && $2 == 2 ]]; then
            actual=20
            if [[ ${SCENARIO:-} == changed && $PWD == */1 ]]; then actual=21; fi
            echo "DIFF seed=000000017 night=0002 balance 20000002 expected=[10] actual=[$actual]"
            if [[ ${SCENARIO:-} == partial ]]; then exit 1; fi
            count=000001
            if [[ ${SCENARIO:-} == zero ]]; then count=000000; fi
            echo "SIM-MODEL FAIL seed=000000017 night=0002 differences=$count"
            if [[ ${SCENARIO:-} == timeout ]]; then exit 124; fi
            exit 1
        fi
        if [[ $1 == 37 && $2 == 2 ]]; then
            echo "synthetic mismatch"
            seq 1 25
            exit 1
        fi ;;
    ledgerbol-verify) test -d initialized ;;
esac
CONTROL
chmod +x bin/control
for name in ledgerbol-init sim-gen ledgerbol-batch sim-model ledgerbol-verify; do
    ln -s control "bin/$name"
done
export BUILD_JOBS=2
for bad in '' 1 1:0 1:91 -1:2 1000000000:1 08:1 1:01 1:2:3 '1:2+3' '../1:1' $'1:1\n2:2'; do
    status=0
    bash tools/model.sh 37:2 "$bad" >out 2>&1 || status=$?
    [[ $status == 2 ]]
    grep -q '^Expected seed:nights' out
done
bash tools/model.sh 0:1 0:1 999999999:2 >out
grep -Fx 'PASS: 3 seeds, 4 nights equal to the model' out
for spec in 37:90 37:2; do
    status=0
    bash tools/model.sh "$spec" "$spec" 0:1 >out 2>&1 || status=$?
    [[ $status == 1 ]]
    [[ $(grep -Fxc 'Replay with ./build.sh model 37:2' out) == 2 ]]
    [[ $(grep -Fxc 'FAIL: seed 37 night 2: sim-model 37 2 20261203 inbox' out) == 2 ]]
    [[ $(grep -Fxc 'synthetic mismatch' out) == 2 ]]
    [[ $(wc -l <out) == 44 ]]
done
for scenario in same changed partial zero timeout; do
    status=0
    SCENARIO="$scenario" bash tools/model.sh 17:2 17:2 >out 2>&1 || status=$?
    [[ $status == 1 ]]
    if [[ $scenario == same ]]; then
        grep -q '^MATCH:' out
        [[ $(grep -c '^DIFF seed=' out) == 3 ]]
    else
        grep -q '^UNCONFIRMED:' out
    fi
done
echo "PASS: independent model replay controls"
