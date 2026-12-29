#!/usr/bin/env bash
# ledgerbol benchmark driver (non-product tooling script).
#
# COBOL owns every fixture (bin/ledgerbol-gen) and every result check
# (bin/test-bench-oracle, bin/ledgerbol-verify). This script only creates fresh
# scratch directories, starts processes, waits for them and reads the clock.
#
# usage: tools/bench.sh micro|scaling|hot|growth|pair|smoke
#   BENCH_REPS=5              repetitions per arm (pair defaults to 20, even 2..100)
#   BENCH_OTHER_BIN=path      second trusted build directory for pair
#   BENCH_PAIR_PER_AGENT=200  pair details per agent (5 agents, 1..256)
#   BENCH_DEPTHS="1 30 90 365" growth tip depths, ascending
#   BENCH_PER_AGENT=20        growth details per agent per night (5 agents)
#   BENCH_TMPDIR=/tmp         where scratch goes; this is the filesystem measured
#   BENCH_CSV=path            also append raw rows to this file
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BIN="$ROOT_DIR/bin"
REPS="${BENCH_REPS:-5}"
DEPTHS="${BENCH_DEPTHS:-1 30 90 365}"
PER_AGENT="${BENCH_PER_AGENT:-20}"
CSV="${BENCH_CSV:-}"

now_ms() {
    # bash 5 EPOCHREALTIME: wall clock, microseconds, no fork. Not monotonic.
    local t="${EPOCHREALTIME//[!0-9]/}"
    echo "$((t / 1000))"
}

raw() {
    # suite,arm,rep,item,metric,value
    echo "RAW,$1"
    if [ -n "$CSV" ]; then echo "$1" >> "$CSV"; fi
}

busy_pct() { # share of non-idle CPU over two seconds
    local a b
    a="$(awk '/^cpu /{print $2+$3+$4+$7+$8+$9, $5+$6}' /proc/stat)"; sleep 2
    b="$(awk '/^cpu /{print $2+$3+$4+$7+$8+$9, $5+$6}' /proc/stat)"
    echo "$a $b" | awk '{u=$3-$1; i=$4-$2; printf "%d", (u+i > 0) ? 100*u/(u+i) : 0}'
}

stats() { # min median max of the arguments
    printf '%s\n' "$@" | sort -n | awk '{v[NR]=$1} END {
        m = (NR % 2) ? v[(NR+1)/2] : (v[NR/2] + v[NR/2+1]) / 2
        printf "min=%d med=%g max=%d n=%d", v[1], m, v[NR], NR }'
}
median() { printf '%s\n' "$@" | sort -n | awk '{v[NR]=$1} END {print (NR%2)?v[(NR+1)/2]:(v[NR/2]+v[NR/2+1])/2}'; }

new_node() { # <dir>
    mkdir -p "$1/inbox" "$1/master" "$1/schedules" "$1/reports/advice"
    (cd "$1" && "$BIN/ledgerbol-init" 20261201 >/dev/null)
}

ring_node() { # <dir> <details-per-agent>
    new_node "$1"
    (cd "$1" && "$BIN/ledgerbol-gen" RING 42 "$2" 20261202 1 inbox >/dev/null)
}

phase_ms() { # <dir> <gen4> <phase>
    sed -n "s/^MET-MS.*|$3=0*\([0-9][0-9]*\).*/\1/p" "$1/master/metrics.g$2"
}

seals() { # <dir> <gen4>: digest of everything one close commits
    (cd "$1/master" && sha256sum "master.g$2" "journal.g$2" "manifest.g$2" control.dat | sha256sum | cut -c1-64)
}

environment() {
    echo "HOST: $(uname -srm) cpu=$(sed -n 's/^model name[^:]*: //p' /proc/cpuinfo | head -n1) cores=$(nproc)"
    echo "TOOL: $(cobc --version 2>/dev/null | head -n1) rev=$(git -C "$ROOT_DIR" rev-parse --short HEAD 2>/dev/null || echo unknown)$(git -C "$ROOT_DIR" diff --quiet HEAD 2>/dev/null || echo +dirty)"
    echo "FS:   $(df -T "$WORK" | awk 'NR==2 {print $2}') at $WORK (page cache warm; each close syncs its files; no cache drop is performed)"
    echo "TIME: wall via EPOCHREALTIME (1 ms, not monotonic); phases via COBOL CURRENT-DATE (10 ms steps)"
    local busy; busy="$(busy_pct)"
    echo "LOAD: ${busy}% of host CPU was already busy before the run (2 s sample of /proc/stat)"
    if [ "$busy" -gt "${BENCH_MAX_BUSY:-10}" ]; then
        echo "WARNING: BUSY HOST. Correctness checks stand; do not publish these timings."
    fi
    echo "NOTE: synthetic local closes on one host. Not cross-ledger throughput, not a system qualification."
}

# --- worker entry points, run by xargs -P ------------------------------------
worker_close() {
    local t0 t1
    cd "$1"
    t0="$(now_ms)"; "$BIN/ledgerbol-batch" 20261202 >/dev/null; t1="$(now_ms)"
    echo "$((t1 - t0))" > close.ms
}
worker_verify() {
    local t0 t1
    cd "$1"
    t0="$(now_ms)"; "$BIN/ledgerbol-verify" >/dev/null; t1="$(now_ms)"
    echo "$((t1 - t0))" > verify.ms
}
pool() { # <concurrency> <worker-command> <dir>...
    local c="$1" cmd="$2"; shift 2
    printf '%s\0' "$@" | xargs -0 -n 1 -P "$c" bash "$ROOT_DIR/tools/bench.sh" "$cmd"
}

# --- suites -------------------------------------------------------------------
# Same RING inputs for both builds. Only the batch binary changes.
bench_pair() {
    local other=$1 reps=$2 n=$3 d r arm batch path start stop order field line
    local -a fields
    if ! [[ $reps =~ ^([2468]|[1-9][02468]|100)$ ]] || [[ ! -f $other/ledgerbol-batch || ! -x $other/ledgerbol-batch ]]; then
        echo "pair requires BENCH_OTHER_BIN with ledgerbol-batch and even BENCH_REPS from 2 to 100" >&2
        exit 2
    fi
    if ! [[ $n =~ ^[1-9][0-9]*$ ]] || (( n < 1 || n > 256 )); then
        echo "pair requires BENCH_PAIR_PER_AGENT from 1 to 256" >&2
        exit 2
    fi
    other="$(cd -- "$other" && pwd)"
    echo "PAIR: A=$BIN B=$other RING seed=42 per_agent=$n pairs=$reps"
    ring_node "$WORK/fixture" "$n"
    for ((r=1; r<=reps; r++)); do
        order="A B"
        if (( r % 2 == 0 )); then order="B A"; fi
        for arm in $order; do
            batch="$BIN/ledgerbol-batch"
            if [[ $arm == B ]]; then batch="$other/ledgerbol-batch"; fi
            d="$WORK/pair-$r-$arm"
            cp -r "$WORK/fixture" "$d"
            start="$(now_ms)"
            (cd "$d" && "$batch" 20261202 >/dev/null)
            stop="$(now_ms)"
            (cd "$d" && "$BIN/ledgerbol-verify" >/dev/null)
            "$BIN/test-bench-oracle" ORACLE "$d" "$n" >/dev/null
            for path in master.g0001 journal.g0001 manifest.g0001 control.dat summary.g0001; do
                cmp "$WORK/pair-1-A/master/$path" "$d/master/$path"
            done
            line="$(grep '^MET-MS|' "$d/master/metrics.g0001")" || {
                echo "FAIL: missing MET-MS for $arm pair $r" >&2
                exit 1
            }
            if [[ $line == *$'\n'* ]]; then echo "FAIL: duplicate MET-MS" >&2; exit 1; fi
            IFS='|' read -ra fields <<< "$line"
            for field in "${fields[@]:1}"; do
                echo "pair,$arm,$r,${field%%=*},phase_ms,${field#*=}" >> "$WORK/pairs.csv"
            done
            echo "pair,$arm,$r,WALL,close_wall_ms,$((stop-start))" >> "$WORK/pairs.csv"
        done
    done
    # Publish nothing until all receipts and the complete timing matrix agree.
    awk -v pairs="$reps" -f "$ROOT_DIR/tools/pair-report.awk" "$WORK/pairs.csv"
    while IFS= read -r line; do raw "$line"; done < "$WORK/pairs.csv"
}

bench_micro() {
    echo "=== Cryptographic microbenchmarks (test programs, not close throughput) ==="
    local t r t0 t1 v
    for t in test-pq test-sha256 test-sha512 test-sha3-512; do
        v=()
        for r in $(seq 1 "$REPS"); do
            t0="$(now_ms)"; "$BIN/$t" >/dev/null; t1="$(now_ms)"
            v+=("$((t1 - t0))")
            raw "micro,$t,$r,,wall_ms,$((t1 - t0))"
        done
        echo "[MICRO] $t $(stats "${v[@]}") ms"
    done
}

bench_scaling() {
    echo "=== Weak scaling: 1,000 posts per worker, 1/2/4/8 workers, $REPS repetitions ==="
    echo "REPLAY: ./bin/ledgerbol-gen RING 42 200 20261202 1 <shard>/inbox"
    local r c k t0 t1 d dirs rcpt post legs
    declare -A A
    for r in $(seq 1 "$REPS"); do
        for c in $([ $((r % 2)) -eq 1 ] && echo 1 2 4 8 || echo 8 4 2 1); do
            dirs=()
            t0="$(now_ms)"
            for k in $(seq 1 "$c"); do
                d="$WORK/weak/s$k"; dirs+=("$d"); ring_node "$d" 200
            done
            t1="$(now_ms)"; A[wp$c]+=" $((t1 - t0))"; raw "weak,$c,$r,,prep_ms,$((t1 - t0))"
            t0="$(now_ms)"; pool "$c" _close "${dirs[@]}"; t1="$(now_ms)"
            A[wc$c]+=" $((t1 - t0))"; raw "weak,$c,$r,,close_wall_ms,$((t1 - t0))"
            t0="$(now_ms)"; pool "$c" _verify "${dirs[@]}"; t1="$(now_ms)"
            A[wv$c]+=" $((t1 - t0))"; raw "weak,$c,$r,,replay_wall_ms,$((t1 - t0))"
            for k in $(seq 1 "$c"); do
                raw "weak,$c,$r,shard$k,close_ms,$(cat "$WORK/weak/s$k/close.ms")"
                raw "weak,$c,$r,shard$k,replay_ms,$(cat "$WORK/weak/s$k/verify.ms")"
                A[wk$c]+=" $(cat "$WORK/weak/s$k/close.ms")"
            done
            "$BIN/test-bench-oracle" ORACLE "$WORK/weak/s1" 200 >/dev/null
            rcpt="$("$BIN/test-bench-oracle" AGGREGATE "${dirs[@]}")"
            A[wr$c]="$rcpt"
            rm -rf "$WORK/weak"
        done
    done
    for c in 1 2 4 8; do
        # shellcheck disable=SC2086
        echo "[WEAK workers=$c] prep: $(stats ${A[wp$c]}) | close: $(stats ${A[wc$c]}) | replay: $(stats ${A[wv$c]}) | per-worker close: $(stats ${A[wk$c]})"
        post="$(sed -n 's/.*|POST=0*\([0-9]*\)|.*/\1/p' <<< "${A[wr$c]}")"
        legs="$(sed -n 's/.*|LEGS=0*\([0-9]*\)|.*/\1/p' <<< "${A[wr$c]}")"
        # shellcheck disable=SC2086
        awk -v p="$post" -v l="$legs" -v ms="$(median ${A[wc$c]})" -v b="$(median ${A[wc1]})" 'BEGIN {
            printf "    receipts: post=%d legs=%d | median close rate %.0f posts/s | weak efficiency %.2f\n", p, l, p*1000/ms, b/ms }'
        echo "    ${A[wr$c]}"
    done

    echo "=== Strong scaling: the same 8 frozen shards, concurrency 1/2/4/8, $REPS repetitions ==="
    local ref=() slow
    for k in $(seq 1 8); do ring_node "$WORK/frozen/s$k" 200; done
    cp -r "$WORK/frozen" "$WORK/ref"
    for k in $(seq 1 8); do
        (cd "$WORK/ref/s$k" && "$BIN/ledgerbol-batch" 20261202 >/dev/null && "$BIN/ledgerbol-verify" >/dev/null)
        ref+=("$(seals "$WORK/ref/s$k" 0001)")
    done
    for r in $(seq 1 "$REPS"); do
        # Alternate arm order so drift does not favor one concurrency level
        for c in $([ $((r % 2)) -eq 1 ] && echo 1 2 4 8 || echo 8 4 2 1); do
            cp -r "$WORK/frozen" "$WORK/arm"
            dirs=(); for k in $(seq 1 8); do dirs+=("$WORK/arm/s$k"); done
            t0="$(now_ms)"; pool "$c" _close_verify "${dirs[@]}"; t1="$(now_ms)"
            A[sw$c]+=" $((t1 - t0))"; raw "strong,$c,$r,,last_verified_ms,$((t1 - t0))"
            slow=0
            for k in $(seq 1 8); do
                d="$WORK/arm/s$k"
                if [ "$(seals "$d" 0001)" != "${ref[$((k - 1))]}" ]; then
                    echo "FAIL: shard $k differs from its reference at concurrency $c"; exit 1
                fi
                raw "strong,$c,$r,shard$k,close_ms,$(cat "$d/close.ms")"
                raw "strong,$c,$r,shard$k,replay_ms,$(cat "$d/verify.ms")"
                A[sc$c]+=" $(cat "$d/close.ms")"; A[sv$c]+=" $(cat "$d/verify.ms")"
                t0=$(( $(cat "$d/close.ms") + $(cat "$d/verify.ms") ))
                if [ "$t0" -gt "$slow" ]; then slow="$t0"; fi
            done
            A[sl$c]+=" $slow"
            A[sr$c]="$("$BIN/test-bench-oracle" AGGREGATE "${dirs[@]}")"
            rm -rf "$WORK/arm"
        done
    done
    for c in 1 2 4 8; do
        # shellcheck disable=SC2086
        echo "[STRONG concurrency=$c] to last verified shard: $(stats ${A[sw$c]}) | shard close: $(stats ${A[sc$c]}) | shard replay: $(stats ${A[sv$c]}) | slowest shard: $(stats ${A[sl$c]})"
        # shellcheck disable=SC2086
        awk -v ms="$(median ${A[sw$c]})" -v b="$(median ${A[sw1]})" -v c="$c" 'BEGIN {
            printf "    speedup %.2fx, parallel efficiency %.2f\n", b/ms, b/ms/c }'
        echo "    ${A[sr$c]}"
    done
    echo "PASS: every shard in every arm verified and matched its reference journal, master, manifest and control bytes"
}

restart_check() { # <template> <reference-seal> <label>
    # Kill a close after it wrote a new journal but before it moved control.dat.
    local d="$WORK/restart" pid rc attempt
    for attempt in $(seq 1 20); do
        rm -rf "$d"; cp -r "$1" "$d"
        (cd "$d" && exec "$BIN/ledgerbol-batch" 20261202 >/dev/null 2>&1) &
        pid=$!
        while [ ! -s "$d/master/journal.g0001" ] && kill -0 "$pid" 2>/dev/null; do :; done
        kill -9 "$pid" 2>/dev/null || true
        wait "$pid" 2>/dev/null || true
        if grep -q '^0000' "$d/master/control.dat" && grep -q '^LOCKED' "$d/master/batch.lock"; then break; fi
        if [ "$attempt" -eq 20 ]; then
            echo "FAIL: could not interrupt a close before commit in 20 attempts"; exit 1
        fi
    done
    (
        cd "$d"
        "$BIN/ledgerbol-verify" >/dev/null   # g0000 is still the good tip
        rc=0; "$BIN/ledgerbol-batch" 20261202 >/dev/null 2>&1 || rc=$?
        if [ "$rc" -ne 3 ]; then echo "FAIL: restart over a held lock returned $rc, expected 3"; exit 1; fi
        "$BIN/ledgerbol-recover" --writer-stopped >/dev/null
        "$BIN/ledgerbol-batch" 20261202 >/dev/null
        "$BIN/ledgerbol-verify" >/dev/null
    )
    if [ "$(seals "$d" 0001)" != "$2" ]; then
        echo "FAIL: $3 restart committed different bytes than an uninterrupted close"; exit 1
    fi
    echo "PASS: $3 close killed before commit left g0000 valid, refused the held lock (rc=3), then committed the identical generation"
    rm -rf "$d"
}

bench_hot() { # <details-per-agent>
    local n="${1:-200}" p r t0 t1 d ref rss ph
    echo "=== Hot account: five agents, $((n * 5)) details, uniform accounts versus one account on half of all legs, $REPS repetitions ==="
    declare -A H
    for p in UNIFORM SKEWED; do
        new_node "$WORK/$p"
        (cd "$WORK/$p" && "$BIN/ledgerbol-gen" "$p" 42 "$n" 20261202 1 inbox | sed 's/^/FIXTURE: /')
    done
    for r in $(seq 1 "$REPS"); do
        for p in $([ $((r % 2)) -eq 1 ] && echo UNIFORM SKEWED || echo SKEWED UNIFORM); do
            d="$WORK/run-$p"; rm -rf "$d"; cp -r "$WORK/$p" "$d"
            t0="$(now_ms)"; (cd "$d" && "$BIN/ledgerbol-batch" 20261202 >/dev/null); t1="$(now_ms)"
            H[c$p]+=" $((t1 - t0))"; raw "hot,$p,$r,,close_wall_ms,$((t1 - t0))"
            for ph in LOAD INGEST POST SORT INV COMMIT; do
                H[$ph$p]+=" $(phase_ms "$d" 0001 "$ph")"; raw "hot,$p,$r,$ph,phase_ms,$(phase_ms "$d" 0001 "$ph")"
                rss="$(sed -n "s/^MET-PEAK-KB.*|$ph=\([0-9NA]*\).*/\1/p" "$d/master/metrics.g0001")"
                H[k$ph$p]+=" $rss"; raw "hot,$p,$r,$ph,peak_kb,$rss"
            done
            t0="$(now_ms)"; (cd "$d" && "$BIN/ledgerbol-verify" >/dev/null); t1="$(now_ms)"
            H[v$p]+=" $((t1 - t0))"; raw "hot,$p,$r,,replay_wall_ms,$((t1 - t0))"
            ref="$(seals "$d" 0001)"
            if [ "${H[s$p]:-$ref}" != "$ref" ]; then echo "FAIL: $p repetition $r changed committed bytes"; exit 1; fi
            H[s$p]="$ref"
        done
    done
    "$BIN/test-bench-oracle" HOT "$WORK/run-UNIFORM" "$WORK/run-SKEWED" "$n"
    for p in UNIFORM SKEWED; do
        # shellcheck disable=SC2086
        echo "[HOT $p] close: $(stats ${H[c$p]}) | replay: $(stats ${H[v$p]})"
        printf '    phase medians (ms, 10 ms steps):'
        for ph in LOAD INGEST POST SORT INV COMMIT; do
            # shellcheck disable=SC2086
            printf ' %s=%s' "$ph" "$(median ${H[$ph$p]})"
        done
        echo
        printf '    peak memory after each phase (KB, process high-water, repetitions min..max):'
        for ph in LOAD INGEST POST SORT INV COMMIT; do
            # shellcheck disable=SC2086
            printf ' %s=%s' "$ph" "$(printf '%s\n' ${H[k$ph$p]} | sort -n | sed -n '1p;$p' | sed 's/^0*//' | paste -sd'~' | sed 's/~/../')"
        done
        echo; echo "    repeated committed bytes: ${H[s$p]:0:16}"
        restart_check "$WORK/$p" "${H[s$p]}" "$p"
    done
}

chain_close() { # <dir> <n>: generate and close night n of the chain
    local date
    rm -f "$1"/inbox/*.txn
    date="$(cd "$1" && "$BIN/ledgerbol-gen" CHAIN 42 "$PER_AGENT" 20261202 "$2" inbox | sed -n 's/.*bus-date=\([0-9]*\).*/\1/p')"
    echo "$date"
}

bench_growth() {
    local n=0 depth r t0 t1 date g d files bytes before after ref setup0 last="" chk="$WORK/early.chk" chkgen=0
    echo "=== Growing ledger: $((PER_AGENT * 5)) posted details per night at tip depths $DEPTHS, $REPS repetitions ==="
    echo "RECIPE: init 20261201; empty rates, fees and standing schedules; night N = ledgerbol-gen CHAIN 42 $PER_AGENT 20261202 N inbox"
    new_node "$WORK/chain"
    : > "$WORK/chain/schedules/rates.dat"; : > "$WORK/chain/schedules/fees.dat"; : > "$WORK/chain/schedules/standing.dat"
    for depth in $DEPTHS; do
        setup0="$(now_ms)"
        while [ "$n" -lt "$((depth - 1))" ]; do
            n=$((n + 1)); date="$(chain_close "$WORK/chain" "$n")"
            (cd "$WORK/chain" && "$BIN/ledgerbol-batch" "$date" >/dev/null)
        done
        n=$((n + 1)); date="$(chain_close "$WORK/chain" "$n")"; g="$(printf '%04d' "$n")"
        t1="$(now_ms)"; raw "growth,$depth,,,setup_ms,$((t1 - setup0))"

        local prev_vrd=""
        if [ "$depth" -gt 1 ]; then
            prev_vrd="$WORK/prev-$depth.vrd"
            rm -f "$prev_vrd"
            (cd "$WORK/chain" && "$BIN/ledgerbol-verify" --verdict "$prev_vrd" >/dev/null)
        fi

        local close=() verify=() verdict_ms=() ph; declare -A P=()
        ref=""
        for r in $(seq 1 "$REPS"); do
            d="$WORK/night"; rm -rf "$d"; cp -r "$WORK/chain" "$d"
            t0="$(now_ms)"; (cd "$d" && "$BIN/ledgerbol-batch" "$date" >/dev/null); t1="$(now_ms)"
            close+=("$((t1 - t0))"); raw "growth,$depth,$r,,last_close_ms,$((t1 - t0))"
            for ph in LOAD INGEST POST SORT INV COMMIT; do
                P[$ph]+=" $(phase_ms "$d" "$g" "$ph")"; raw "growth,$depth,$r,$ph,phase_ms,$(phase_ms "$d" "$g" "$ph")"
            done
            if [ -n "$ref" ] && [ "$ref" != "$(seals "$d" "$g")" ]; then echo "FAIL: repeated close of g$g differs"; exit 1; fi
            ref="$(seals "$d" "$g")"
        done
        rm -rf "$WORK/chain"; mv "$WORK/night" "$WORK/chain"

        before="$(cd "$WORK/chain/master" && sha256sum ./* | sha256sum)"
        for r in $(seq 1 "$REPS"); do
            t0="$(now_ms)"; (cd "$WORK/chain" && "$BIN/ledgerbol-verify" > "$WORK/verify.plain"); t1="$(now_ms)"
            verify+=("$((t1 - t0))"); raw "growth,$depth,$r,,full_replay_ms,$((t1 - t0))"
            if [ -n "$prev_vrd" ]; then
                cp "$prev_vrd" "$WORK/run.vrd"
                t0="$(now_ms)"; (cd "$WORK/chain" && "$BIN/ledgerbol-verify" --verdict "$WORK/run.vrd" > "$WORK/verify.vrd"); t1="$(now_ms)"
                verdict_ms+=("$((t1 - t0))"); raw "growth,$depth,$r,,verdict_replay_ms,$((t1 - t0))"
                grep -q '^VERIFY RESULT: PASS' "$WORK/verify.vrd" || { echo "FAIL: verdict replay did not PASS at depth $depth"; exit 1; }
            else
                rm -f "$WORK/run.vrd"
                t0="$(now_ms)"; (cd "$WORK/chain" && "$BIN/ledgerbol-verify" --verdict "$WORK/run.vrd" > "$WORK/verify.vrd"); t1="$(now_ms)"
                verdict_ms+=("$((t1 - t0))"); raw "growth,$depth,$r,,verdict_replay_ms,$((t1 - t0))"
                grep -q '^VERIFY RESULT: PASS' "$WORK/verify.vrd" || { echo "FAIL: cold verdict replay did not PASS at depth $depth"; exit 1; }
            fi
        done
        files="$(find "$WORK/chain/master" -type f | wc -l)"
        bytes="$(find "$WORK/chain/master" -type f -printf '%s\n' | awk '{s+=$1} END {print s}')"
        raw "growth,$depth,,,files,$files"; raw "growth,$depth,,,bytes,$bytes"
        raw "growth,$depth,,,replay_table_bytes,$(wc -c < "$WORK/chain/master/replay.g$g")"
        echo "[GROWTH depth=$depth] last close: $(stats "${close[@]}") ms | full replay: $(stats "${verify[@]}") ms | verdict replay: $(stats "${verdict_ms[@]}") ms | master/: $files files $bytes bytes"
        printf '    phase medians (ms, 10 ms steps):'
        for ph in LOAD INGEST POST SORT INV COMMIT; do
            # shellcheck disable=SC2086
            printf ' %s=%s' "$ph" "$(median ${P[$ph]})"
        done
        echo
        "$BIN/test-bench-oracle" GROWTH "$WORK/chain" "$depth" "$PER_AGENT"

        # A separately held earlier checkpoint is a check, not a resume point
        if [ "$chkgen" -gt 0 ] && [ -z "$last" ]; then
            local with=() without=()
            for r in $(seq 1 "$REPS"); do
                t0="$(now_ms)"; (cd "$WORK/chain" && "$BIN/ledgerbol-verify" > "$WORK/verify.plain"); t1="$(now_ms)"
                without+=("$((t1 - t0))"); raw "checkpoint,$depth,$r,without,full_replay_ms,$((t1 - t0))"
                t0="$(now_ms)"; (cd "$WORK/chain" && "$BIN/ledgerbol-verify" --checkpoint "$chk" > "$WORK/verify.chk"); t1="$(now_ms)"
                with+=("$((t1 - t0))"); raw "checkpoint,$depth,$r,with-g$chkgen,full_replay_ms,$((t1 - t0))"
                cmp "$WORK/verify.plain" "$WORK/verify.chk" || { echo "FAIL: checkpointed replay disagrees"; exit 1; }
            done
            if [ "$(grep -c '^  \[g' "$WORK/verify.chk")" -ne "$((depth + 1))" ]; then
                echo "FAIL: checkpointed replay skipped generations"; exit 1
            fi
            echo "[CHECKPOINT depth=$depth held=g$chkgen] without: $(stats "${without[@]}") ms | with: $(stats "${with[@]}") ms | both replayed g0000..g$g and agree"

            # Negative control: damage a generation older than the checkpoint
            rm -rf "$WORK/bad"; cp -r "$WORK/chain" "$WORK/bad"
            printf '9' | dd of="$WORK/bad/master/journal.g0001" bs=1 seek=60 conv=notrunc 2>/dev/null
            if cmp -s "$WORK/bad/master/journal.g0001" "$WORK/chain/master/journal.g0001"; then
                echo "FAIL: negative control did not change the journal"; exit 1
            fi
            if (cd "$WORK/bad" && "$BIN/ledgerbol-verify" >/dev/null) || (cd "$WORK/bad" && "$BIN/ledgerbol-verify" --checkpoint "$chk" >/dev/null); then
                echo "FAIL: a damaged g0001 journal passed verification"; exit 1
            fi
            echo "PASS: one damaged byte in journal.g0001 fails replay with and without the g$chkgen checkpoint"
            rm -rf "$WORK/bad"; last=done

            # What a held checkpoint adds: a different history that is internally
            # perfect passes plain replay. Only the earlier checkpoint exposes it.
            local fork="$WORK/fork" i fdate
            new_node "$fork"
            : > "$fork/schedules/rates.dat"; : > "$fork/schedules/fees.dat"; : > "$fork/schedules/standing.dat"
            for i in $(seq 1 "$chkgen"); do
                rm -f "$fork"/inbox/*.txn
                fdate="$(cd "$fork" && "$BIN/ledgerbol-gen" CHAIN 42 "$((PER_AGENT + 1))" 20261202 "$i" inbox | sed -n 's/.*bus-date=\([0-9]*\).*/\1/p')"
                (cd "$fork" && "$BIN/ledgerbol-batch" "$fdate" >/dev/null)
            done
            if ! (cd "$fork" && "$BIN/ledgerbol-verify" >/dev/null); then
                echo "FAIL: the substitute history should be internally valid"; exit 1
            fi
            if (cd "$fork" && "$BIN/ledgerbol-verify" --checkpoint "$chk" >/dev/null); then
                echo "FAIL: a substituted history passed the held checkpoint"; exit 1
            fi
            echo "PASS: a complete substitute history passes plain replay and is refused by the held g$chkgen checkpoint"
            rm -rf "$fork"
        fi
        if [ "$chkgen" -eq 0 ] && [ "$depth" -gt 1 ]; then
            (cd "$WORK/chain" && "$BIN/ledgerbol-verify" --write-checkpoint "$chk" >/dev/null); chkgen="$depth"
        fi
        after="$(cd "$WORK/chain/master" && sha256sum ./* | sha256sum)"
        if [ "$before" != "$after" ]; then echo "FAIL: verification modified published artifacts"; exit 1; fi
    done
    echo "PASS: growth chain verified at every depth; verification left master/ byte-identical"
}

case "${1:-}" in
    _close)        worker_close "$2"; exit ;;
    _verify)       worker_verify "$2"; exit ;;
    _close_verify) worker_close "$2"; worker_verify "$2"; exit ;;
esac

WORK="$(mktemp -d "${BENCH_TMPDIR:-/tmp}/ledgerbol-bench.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
if [ -n "$CSV" ] && [ ! -s "$CSV" ]; then echo "suite,arm,rep,item,metric,value" > "$CSV"; fi
environment

case "${1:-}" in
    micro)   bench_micro ;;
    scaling) bench_scaling ;;
    hot)     bench_hot 200 ;;
    growth)  bench_growth ;;
    pair)
        bench_pair "${BENCH_OTHER_BIN:?set BENCH_OTHER_BIN to the second build directory}" "${BENCH_REPS:-20}" "${BENCH_PAIR_PER_AGENT:-200}"
        ;;
    smoke)
        # Correctness only: the same code paths, tiny sizes, no timing gate
        REPS=2; DEPTHS="1 3 5"; PER_AGENT=2
        bench_pair "$BIN" 2 20
        bench_hot 20
        bench_growth
        ;;
    *) echo "usage: tools/bench.sh micro|scaling|hot|growth|pair|smoke" >&2; exit 2 ;;
esac
