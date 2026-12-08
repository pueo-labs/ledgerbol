#!/usr/bin/env bash
# ledgerbol build and test tooling (non-product tooling script).
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT_DIR"

# Locate cobc (PATH first, then standard user-space GnuCOBOL 3.2 prefix)
if command -v cobc >/dev/null 2>&1; then
    COBC="$(command -v cobc)"
elif [ -x "$HOME/.local/gnucobol-3.2/bin/cobc" ]; then
    export PATH="$HOME/.local/gnucobol-3.2/bin:$PATH"
    export LD_LIBRARY_PATH="$HOME/.local/gnucobol-3.2/lib:${LD_LIBRARY_PATH:-}"
    COBC="$HOME/.local/gnucobol-3.2/bin/cobc"
else
    echo "ERROR: cobc (GnuCOBOL 3.2) not found in PATH or ~/.local/gnucobol-3.2/bin" >&2
    exit 1
fi

mkdir -p bin build .agents

COBC_FLAGS=(-free -Wall -I src/copy)
if [ -d src/lib ]; then
    COBC_LIB_SRCS=(src/lib/*.cob)
else
    COBC_LIB_SRCS=()
fi

build_audit() {
    echo "=== Building COBOL language-rule auditor ==="
    "$COBC" -x "${COBC_FLAGS[@]}" -o bin/ledgerbol-audit tools/audit/ledgerbol-audit.cob
}

run_audit() {
    echo "=== Running COBOL language-rule auditor on repo ==="
    MANIFEST=".agents/audit-manifest.txt"
    : > "$MANIFEST"
    for dir in src test tools/audit; do
        if [ -d "$dir" ]; then
            find "$dir" -type f ! -path "test/data/*" | sort >> "$MANIFEST"
        fi
    done
    ./bin/ledgerbol-audit "$MANIFEST"
}

test_audit_planted() {
    echo "=== Testing auditor against 6 planted violations ==="
    local bad_files=(
        "test/data/audit-bad/bad-ext.c:RULE-EXT"
        "test/data/audit-bad/bad-call.cob:RULE-CALL"
        "test/data/audit-bad/bad-sql.cob:RULE-SQL"
        "test/data/audit-bad/bad-indexed.cob:RULE-INDEXED"
        "test/data/audit-bad/bad-round.cob:RULE-ROUND"
        "test/data/audit-bad/bad-size.cob:RULE-SIZE"
    )
    local entry file rule out rc
    for entry in "${bad_files[@]}"; do
        file="${entry%%:*}"
        rule="${entry##*:}"
        printf '%s\n' "$file" > .agents/audit-single.txt
        set +e
        out="$(./bin/ledgerbol-audit .agents/audit-single.txt 2>&1)"
        rc=$?
        set -e
        if [ "$rc" -eq 0 ]; then
            echo "FAIL: auditor unexpectedly passed on $file (expected $rule)"
            exit 1
        fi
        if ! printf '%s\n' "$out" | grep -q "\[$rule\]"; then
            echo "FAIL: auditor failed on $file but did not emit [$rule]"
            printf '%s\n' "$out"
            exit 1
        fi
        echo "PASS: auditor caught [$rule] in $file"
    done
}

build_libs() {
    if [ -d src/lib ] && ls src/lib/*.cob >/dev/null 2>&1; then
        echo "=== Building COBOL library modules ==="
        for src in src/lib/*.cob; do
            base="$(basename "$src" .cob)"
            "$COBC" -c "${COBC_FLAGS[@]}" -o "build/${base}.o" "$src"
        done
    fi
}

build_product() {
    local objs=()
    if ls build/*.o >/dev/null 2>&1; then
        objs=(build/*.o)
    fi
    for src in src/*.cob; do
        [ -e "$src" ] || continue
        base="$(basename "$src" .cob)"
        echo "=== Building bin/${base} ==="
        "$COBC" -x "${COBC_FLAGS[@]}" -o "bin/${base}" "$src" "${objs[@]}"
    done
}

build_tests() {
    local objs=()
    if ls build/*.o >/dev/null 2>&1; then
        objs=(build/*.o)
    fi
    for src in test/*.cob; do
        [ -e "$src" ] || continue
        base="$(basename "$src" .cob)"
        echo "=== Building bin/${base} ==="
        "$COBC" -x "${COBC_FLAGS[@]}" -o "bin/${base}" "$src" "${objs[@]}"
    done
}

run_phosphor_test() {
    echo "=== Running phosphor SGR proof ==="
    if [ ! -x bin/phosphor-proof ] || [ ! -x bin/test-phosphor ]; then
        return 0
    fi
    TERM=xterm-256color python3 - <<'PYEOF'
import os, pty, select, subprocess, time

master_fd, slave_fd = pty.openpty()
env = os.environ.copy()
env["TERM"] = "xterm-256color"
env["LINES"] = "24"
env["COLUMNS"] = "80"
proc = subprocess.Popen(
    ["./bin/phosphor-proof"],
    stdin=slave_fd,
    stdout=slave_fd,
    stderr=slave_fd,
    env=env,
    close_fds=True,
)
os.close(slave_fd)

chunks = []
deadline = time.time() + 2.0
sent_enter = False
while time.time() < deadline:
    r, _, _ = select.select([master_fd], [], [], 0.1)
    if r:
        try:
            data = os.read(master_fd, 4096)
            if not data:
                break
            chunks.append(data)
        except OSError:
            break
    if not sent_enter and chunks:
        time.sleep(0.1)
        os.write(master_fd, b"\r")
        sent_enter = True
    if proc.poll() is not None and not r:
        break

proc.wait(timeout=5)
os.close(master_fd)
with open(".agents/phosphor-transcript.bin", "wb") as f:
    f.write(b"".join(chunks))
PYEOF
    ./bin/test-phosphor .agents/phosphor-transcript.bin
}

run_batch_tests() {
    if [ ! -x bin/ledgerbol-init ] || [ ! -x bin/ledgerbol-batch ] || [ ! -x bin/ledgerbol-verify ]; then
        return 0
    fi
    echo "=== Running Wave 3 nightly batch, guardrails, escrow, HITL, dry-run & tamper tests ==="
    local work=".agents/wave3-run"
    rm -rf "$work"
    mkdir -p "$work/inbox" "$work/master" "$work/schedules" "$work/reports/advice"
    (
        cd "$work"
        "$ROOT_DIR/bin/ledgerbol-init" 20261201
        "$ROOT_DIR/bin/test-batch-gen" DAY1

        # 1. Dry-run must leave control.dat at g0000
        "$ROOT_DIR/bin/ledgerbol-batch" 20261202 DRY-RUN
        "$ROOT_DIR/bin/test-batch-assert" DRYRUN

        # 2. Day 1 real close -> g0001
        "$ROOT_DIR/bin/ledgerbol-batch" 20261202
        "$ROOT_DIR/bin/test-batch-assert" DAY1

        # 3. Idempotent re-run with same inbox files -> g0002 (0 inbox txns posted)
        "$ROOT_DIR/bin/ledgerbol-batch" 20261202
        "$ROOT_DIR/bin/test-batch-assert" RERUN

        # 4. Day 2 operator HITL approval, freeze, escrow capture -> g0003
        rm -f inbox/*.txn
        "$ROOT_DIR/bin/test-batch-gen" DAY2
        "$ROOT_DIR/bin/ledgerbol-batch" 20261203
        "$ROOT_DIR/bin/test-batch-assert" DAY2

        # 4b. Wave 4: Generate Day 1 greenbar report and compare byte-for-byte to golden fixture
        "$ROOT_DIR/bin/ledgerbol-report" 0001
        "$ROOT_DIR/bin/test-report" "reports/greenbar.g0001.txt" "$ROOT_DIR/test/data/expected-greenbar-g0001.txt"

        # 5. Independent genesis-to-tip chain replay verification (g0000..g0003)
        "$ROOT_DIR/bin/ledgerbol-verify"

        # 5b. Wave 5: Scripted 3270-style inquiry terminal walk (Main -> Accts -> 20000001 Journal -> Trial -> Holds -> Rejects -> Amber -> Exit)
        if [ -x "$ROOT_DIR/bin/ledgerbol-inquiry" ] && [ -x "$ROOT_DIR/bin/test-inquiry" ]; then
            echo "=== Running Wave 5 scripted 3270-style inquiry walk ==="
            python3 - "$ROOT_DIR/bin/ledgerbol-inquiry" "$ROOT_DIR/.agents/inquiry-transcript.bin" <<'PYEOF'
import os, pty, select, subprocess, sys, time

bin_path, out_path = sys.argv[1], sys.argv[2]
master_fd, slave_fd = pty.openpty()
env = os.environ.copy()
env["TERM"] = "xterm-256color"
env["LINES"] = "24"
env["COLUMNS"] = "80"
proc = subprocess.Popen(
    [bin_path],
    stdin=slave_fd,
    stdout=slave_fd,
    stderr=slave_fd,
    env=env,
    close_fds=True,
)
os.close(slave_fd)

cmds = [b"A\r", b"20000001\r", b"T\r", b"E\r", b"R\r", b"C\r", b"Q\r"]
chunks = []

def drain(wait_s=0.18):
    end = time.time() + wait_s
    while time.time() < end:
        r, _, _ = select.select([master_fd], [], [], 0.04)
        if r:
            try:
                data = os.read(master_fd, 8192)
                if not data:
                    break
                chunks.append(data)
            except OSError:
                break

drain(0.30)
for c in cmds:
    os.write(master_fd, c)
    drain(0.22)

proc.wait(timeout=5)
os.close(master_fd)
with open(out_path, "wb") as f:
    f.write(b"".join(chunks))
PYEOF
            "$ROOT_DIR/bin/test-inquiry" "$ROOT_DIR/.agents/inquiry-transcript.bin"
        fi

        # 6. Tamper detection: corrupt 1 byte in master.g0003 -> batch & verify MUST fail!
        python3 -c '
p = "master/master.g0003"
b = bytearray(open(p, "rb").read())
b[15] ^= 0x01
open(p, "wb").write(b)
'
        set +e
        "$ROOT_DIR/bin/ledgerbol-batch" 20261204 >/dev/null 2>&1
        rc_batch=$?
        "$ROOT_DIR/bin/ledgerbol-verify" >/dev/null 2>&1
        rc_ver=$?
        set -e
        if [ "$rc_batch" -eq 0 ]; then
            echo "FAIL: batch failed to detect tampered master.g0003!"
            exit 1
        fi
        if [ "$rc_ver" -eq 0 ]; then
            echo "FAIL: verifier failed to detect tampered master.g0003!"
            exit 1
        fi
        echo "PASS: SHA-256 tamper detection halted both batch (rc=$rc_batch) and verifier (rc=$rc_ver)"
    )
}

run_sim_7day() {
    if [ ! -x bin/sim-7day-gen ] || [ ! -x bin/sim-7day-assert ]; then
        return 0
    fi
    echo "=== Running Wave 6 7-day multi-agent simulation (g0000..g0007) ==="
    local work=".agents/sim7-run"
    rm -rf "$work"
    mkdir -p "$work/inbox" "$work/master" "$work/schedules" "$work/reports/advice"
    (
        cd "$work"
        "$ROOT_DIR/bin/ledgerbol-init" 20261201
        local days=(
            "DAY1:20261202"
            "DAY2:20261203"
            "DAY3:20261204"
            "DAY4:20261205"
            "DAY5:20261206"
            "DAY6:20261207"
            "DAY7:20261208"
        )
        local item d dt
        for item in "${days[@]}"; do
            d="${item%%:*}"
            dt="${item##*:}"
            rm -f inbox/*.txn
            "$ROOT_DIR/bin/sim-7day-gen" "$d"
            "$ROOT_DIR/bin/ledgerbol-batch" "$dt"
        done
        "$ROOT_DIR/bin/ledgerbol-report"
        "$ROOT_DIR/bin/ledgerbol-verify"
        "$ROOT_DIR/bin/sim-7day-assert"
    )
}

run_security_tests() {
    if [ ! -x bin/test-security-gen ] || [ ! -x bin/test-security-assert ]; then
        return 0
    fi
    echo "=== Running adversarial security guardrail tests ==="
    local work=".agents/sec-run"
    rm -rf "$work"
    mkdir -p "$work/inbox" "$work/master" "$work/schedules" "$work/reports/advice"
    (
        cd "$work"
        "$ROOT_DIR/bin/ledgerbol-init" 20261201
        "$ROOT_DIR/bin/test-security-gen"
        "$ROOT_DIR/bin/ledgerbol-batch" 20261202
        "$ROOT_DIR/bin/ledgerbol-verify"
        "$ROOT_DIR/bin/test-security-assert"
    )
}

run_tests() {
    test_audit_planted
    run_phosphor_test
    for bin_test in bin/test-math bin/test-sha256 bin/test-negzero; do
        if [ -x "$bin_test" ]; then
            echo "=== Running ${bin_test} ==="
            "./${bin_test}"
        fi
    done
    run_batch_tests
    run_security_tests
    run_sim_7day
}

build_audit
run_audit
build_libs
build_product
build_tests

if [ "${1:-}" = "test" ]; then
    run_tests
    echo "=== ALL CHECKS PASSED ==="
fi
