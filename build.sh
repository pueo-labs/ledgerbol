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

# Compile independent programs side by side, bounded so small hosts stay responsive
BUILD_JOBS="$(nproc 2>/dev/null || echo 2)"
if [ "$BUILD_JOBS" -gt 8 ]; then BUILD_JOBS=8; fi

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
    echo "=== Testing auditor against 7 planted violations ==="
    local bad_files=(
        "test/data/audit-bad/bad-ext.c:RULE-EXT"
        "test/data/audit-bad/bad-call.cob:RULE-CALL"
        "test/data/audit-bad/bad-sql.cob:RULE-SQL"
        "test/data/audit-bad/bad-indexed.cob:RULE-INDEXED"
        "test/data/audit-bad/bad-round.cob:RULE-ROUND"
        "test/data/audit-bad/bad-size.cob:RULE-SIZE"
        "test/data/audit-bad/bad-scope.cob:RULE-SCOPE"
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
        if ! grep -q "\[$rule\]" <<<"$out"; then
            echo "FAIL: auditor failed on $file but did not emit [$rule]"
            printf '%s\n' "$out"
            exit 1
        fi
        echo "PASS: auditor caught [$rule] in $file"
    done
}

build_libs() {
    echo "=== Building COBOL library modules ==="
    printf '%s\0' src/lib/*.cob | xargs -0 -n 1 -P "$BUILD_JOBS" bash -c '
        "$1" -c -free -Wall -O2 -I src/copy -o "build/$(basename "$2" .cob).o" "$2"
    ' _ "$COBC"
}

build_programs() {
    # xargs exits nonzero if any compile fails, which stops the build (set -e)
    printf '%s\0' "$1"/*.cob | xargs -0 -n 1 -P "$BUILD_JOBS" bash -c '
        base="$(basename "$2" .cob)"
        echo "=== Building bin/${base} ==="
        "$1" -x -free -Wall -I src/copy -o "bin/${base}" "$2" build/*.o
    ' _ "$COBC"
}

build_product() {
    build_programs src
}

build_tests() {
    build_programs test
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

cmds = [b"A\r", b"20000001\r", b"T\r", b"E\r", b"R\r", b"G\r", b"I\r", b"C\r", b"Q\r"]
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

run_v2_tests() {
    if [ ! -x bin/ledgerbol-inbox ] || [ ! -x bin/ledgerbol-close ] || [ ! -x bin/ledgerbol-export ] || [ ! -x bin/test-v2-assert ]; then
        return 0
    fi
    echo "=== Running v2.0 feature tests (OPN/LIM/CLS/SPL/REV, inbox BUILD/CHECK, period close, CSV export) ==="
    local work=".agents/v2-run"
    rm -rf "$work"
    mkdir -p "$work/inbox" "$work/master" "$work/schedules" "$work/reports/advice"
    (
        cd "$work"
        "$ROOT_DIR/bin/ledgerbol-init" 20261201

        # Build Day 1 OPERATOR inbox via ledgerbol-inbox BUILD:
        #   OPN 20000008 (AUDITOR), LIM 20000001 TXN=600.00, CLS 20000007 (non-zero -> must fail E032!)
        cat > op1.pipe <<'EOF'
# Operator Day 1 batch
H|OPERATOR|1|20261202|12000000
D|OPN-AUD-01|OPN|20000008|20000008| |400.00|0|NONE|AUDITOR     AUDITOR OPERATING       OPER000001000000050000000300
D|LIM-R-0001|LIM|20000001|20000001| |600.00|0|TXN |RAISE RESEARCHER TXN CAP TO 600
D|CLS-BAD-01|CLS|20000007|20000007| |0.00|0|NONE|ATTEMPT CLOSE NON-ZERO ACCOUNT
EOF
        "$ROOT_DIR/bin/ledgerbol-inbox" BUILD op1.pipe inbox/OPERATOR.txn
        "$ROOT_DIR/bin/ledgerbol-inbox" CHECK inbox/OPERATOR.txn

        # Build Day 1 RESEARCHER inbox: valid 3-way weighted SPL ($10.00 across 20000002, 20000003, 20000008 weights 50/30/20)
        cat > res1.pipe <<'EOF'
H|RESEARCHER|1|20261202|20000001
D|SPL-R-0001|SPL|20000001|20000002|D|10.00|0|NONE|WEIGHTED BOUNTY SPLIT TO 3 AGENTS
D|SPL-R-0001|SPL|20000001|20000002|C|0.00|50|NONE|CODER 50 PCT SHARE
D|SPL-R-0001|SPL|20000001|20000003|C|0.00|30|NONE|REVIEWER 30 PCT SHARE
D|SPL-R-0001|SPL|20000001|20000008|C|0.00|20|NONE|AUDITOR 20 PCT SHARE
EOF
        "$ROOT_DIR/bin/ledgerbol-inbox" BUILD res1.pipe inbox/RESEARCHER.txn
        "$ROOT_DIR/bin/ledgerbol-inbox" CHECK inbox/RESEARCHER.txn

        # Build Day 1 ROGUE-BOT inbox: adversarial non-op OPN (E031) & over-limit SPL (E018)
        cat > rog1.pipe <<'EOF'
H|ROGUE-BOT|1|20261202|20000007
D|ATK-OPN-01|OPN|20000099|20000099| |500.00|0|NONE|EVIL        EVIL ACCT               OPER
D|ATK-SPL-01|SPL|20000007|20000006|D|600.00|0|NONE|OVER LIMIT SPLIT ATTEMPT
D|ATK-SPL-01|SPL|20000007|20000006|C|0.00|100|NONE|RECEIVER
EOF
        "$ROOT_DIR/bin/ledgerbol-inbox" BUILD rog1.pipe inbox/ROGUE-BOT.txn

        # Also prove ledgerbol-inbox CHECK catches a corrupted trailer
        sed 's/^T000003/T000099/' inbox/ROGUE-BOT.txn > bad-check.txn
        set +e
        "$ROOT_DIR/bin/ledgerbol-inbox" CHECK bad-check.txn >/dev/null 2>&1
        rc_chk=$?
        set -e
        if [ "$rc_chk" -eq 0 ]; then
            echo "FAIL: ledgerbol-inbox CHECK did not catch bad trailer"
            exit 1
        fi
        echo "PASS: ledgerbol-inbox CHECK caught corrupted trailer (rc=$rc_chk)"

        # Run Day 1 batch -> g0001
        "$ROOT_DIR/bin/ledgerbol-batch" 20261202
        "$ROOT_DIR/bin/test-v2-assert" PHASE1

        # Day 2: OPERATOR reverses SPL-R-0001 via REV (returning 20000008 to 0.00!)
        # then safely closes 20000008 via CLS, and RESEARCHER attempts transfer to closed 20000008 (E012!)
        rm -f inbox/*.txn
        cat > op2.pipe <<'EOF'
H|OPERATOR|2|20261203|12000000
D|SPL-R-0001|REV|20000001|20000008| |0.00|0|NONE|REVERSE DAY 1 SPLIT BEFORE CLOSING AUDITOR
D|CLS-AUD-01|CLS|20000008|20000008| |0.00|0|NONE|CLOSE ZERO-BALANCE AUDITOR ACCOUNT
EOF
        "$ROOT_DIR/bin/ledgerbol-inbox" BUILD op2.pipe inbox/OPERATOR.txn

        cat > res2.pipe <<'EOF'
H|RESEARCHER|2|20261203|20000001
D|XFR-CLSD-1|XFR|20000001|20000008| |5.00|0|STD |ATTEMPT PAY CLOSED ACCOUNT (EXPECT E012)
EOF
        "$ROOT_DIR/bin/ledgerbol-inbox" BUILD res2.pipe inbox/RESEARCHER.txn

        "$ROOT_DIR/bin/ledgerbol-batch" 20261203
        "$ROOT_DIR/bin/test-v2-assert" PHASE2

        # Period-end financial close -> g0003 (zeroes Class 4 & 5 into 31000000 Retained Earnings)
        "$ROOT_DIR/bin/ledgerbol-close" 20261203
        "$ROOT_DIR/bin/ledgerbol-report"
        "$ROOT_DIR/bin/ledgerbol-export"
        "$ROOT_DIR/bin/ledgerbol-verify"
        "$ROOT_DIR/bin/test-v2-assert" CLOSE

        # Verify ledgerbol-close releases master/batch.lock on pre-commit abort (tampered master copy)
        cp master/master.g0003 master/master.g0003.bak
        printf 'X' | dd of=master/master.g0003 bs=1 seek=0 conv=notrunc 2>/dev/null
        set +e
        "$ROOT_DIR/bin/ledgerbol-close" 20261204 >/dev/null 2>&1
        rc_cabort=$?
        set -e
        mv master/master.g0003.bak master/master.g0003
        if [ "$rc_cabort" -eq 0 ] || ! grep -q '^FREE|' master/batch.lock; then
            echo "FAIL: ledgerbol-close did not abort cleanly or leaked LOCKED batch.lock (rc=$rc_cabort)"
            exit 1
        fi
        echo "PASS: ledgerbol-close pre-commit abort cleanly released master/batch.lock"
    )
}

run_sim_30day() {
    if [ ! -x bin/sim-7day-gen ] || [ ! -x bin/ledgerbol-close ] || [ ! -x bin/ledgerbol-verify ]; then
        return 0
    fi
    echo "=== Running 30-day continuous close + month-end P&L close stress proof (g0000..g0031) ==="
    local work=".agents/sim30-run"
    rm -rf "$work"
    mkdir -p "$work/inbox" "$work/master" "$work/schedules" "$work/reports/advice"
    (
        cd "$work"
        "$ROOT_DIR/bin/ledgerbol-init" 20261130
        local day_num=1
        while [ "$day_num" -le 30 ]; do
            rm -f inbox/*.txn
            # Every 3rd day submit an active agent transfer built with ledgerbol-inbox
            if [ $((day_num % 3)) -eq 0 ]; then
                printf 'H|RESEARCHER|%d|202612%02d|20000001\nD|M30-%06d|XFR|20000001|20000002| |12.34|0|STD |30-DAY SIM DAY %d\n' \
                    "$day_num" "$day_num" "$day_num" "$day_num" > r30.pipe
                "$ROOT_DIR/bin/ledgerbol-inbox" BUILD r30.pipe inbox/RESEARCHER.txn >/dev/null
            fi
            "$ROOT_DIR/bin/ledgerbol-batch" "$(printf '202612%02d' "$day_num")" >/dev/null
            day_num=$((day_num + 1))
        done
        "$ROOT_DIR/bin/ledgerbol-close" 20261230
        "$ROOT_DIR/bin/ledgerbol-verify" | tail -n 5
        echo "PASS: 30-day continuous close + month-end P&L close proved across g0000..g0031"
    )
}

run_v3_pq_htlc_tests() {
    if [ ! -x bin/ledgerbol-pq ] || [ ! -x bin/ledgerbol-prove ] || [ ! -x bin/test-v3-assert ]; then
        return 0
    fi
    echo "=== Running v3.0 PQ L-LMS-SHA256 auth, ROT, M-of-N quorum, Merkle proof & 2-bank HTLC swap ==="
    local work=".agents/v3-run"
    rm -rf "$work"
    mkdir -p "$work/bank-pq/inbox" "$work/bank-pq/master" "$work/bank-pq/schedules" "$work/bank-pq/reports/advice"
    mkdir -p "$work/bank-a/inbox" "$work/bank-a/master" "$work/bank-a/schedules" "$work/bank-a/reports/advice"
    mkdir -p "$work/bank-b/inbox" "$work/bank-b/master" "$work/bank-b/schedules" "$work/bank-b/reports/advice"

    (
        cd "$work/bank-pq"
        "$ROOT_DIR/bin/ledgerbol-init" 20261201 >/dev/null

        # Generate PQ keys (h=1 -> 2 leaves: leaf 0 for XFR, leaf 1 for ROT)
        "$ROOT_DIR/bin/ledgerbol-pq" KEYGEN "researcher-seed-v1" 01 res1.pub >/dev/null
        "$ROOT_DIR/bin/ledgerbol-pq" KEYGEN "researcher-seed-v2" 01 res2.pub >/dev/null
        local r1_root r2_root
        r1_root="$(cut -d'|' -f3 res1.pub)"
        r2_root="$(cut -d'|' -f3 res2.pub)"

        # Register RESEARCHER's v1 PQ key in schedules/pq-keys.dat
        printf '%-12s|01|%s\n' "RESEARCHER" "$r1_root" > schedules/pq-keys.dat

        # Day 1: Unsigned inbox -> MUST reject E040 (seq stays 0)
        cat > res1.pipe <<'EOF'
H|RESEARCHER|1|20261202|20000001
D|PQ-XFR-001|XFR|20000001|20000002| |25.00|0|NONE|PQ SIGNED RESEARCH BOUNTY
EOF
        "$ROOT_DIR/bin/ledgerbol-inbox" BUILD res1.pipe inbox/RESEARCHER.txn >/dev/null
        "$ROOT_DIR/bin/ledgerbol-batch" 20261202 >/dev/null
        "$ROOT_DIR/bin/test-v3-assert" PQ-FAIL

        # Day 2: Sign with valid v1 leaf 0 -> MUST accept & publish master/merkle.g0002
        "$ROOT_DIR/bin/ledgerbol-pq" SIGN "researcher-seed-v1" 01 0000 RESEARCHER inbox/RESEARCHER.txn inbox/RESEARCHER.sig >/dev/null
        "$ROOT_DIR/bin/ledgerbol-pq" VERIFY "$r1_root" inbox/RESEARCHER.txn inbox/RESEARCHER.sig >/dev/null
        "$ROOT_DIR/bin/ledgerbol-batch" 20261203 >/dev/null
        "$ROOT_DIR/bin/test-v3-assert" PQ-POST

        # Verify standalone Maxwell Merkle Sum inclusion + 0.00 solvency proof
        local mst_root
        mst_root="$(cut -d'|' -f6 master/merkle.g0002)"
        "$ROOT_DIR/bin/ledgerbol-prove" PROVE 20000001 proof-res.txt 0002 >/dev/null
        "$ROOT_DIR/bin/ledgerbol-prove" VERIFY "$mst_root" proof-res.txt >/dev/null
        # Tamper 1 cent in proof-res.txt -> MUST fail!
        sed 's/PRF-LEAF|\([^|]*\)|\(.\)\([0-9]*\)\([0-9]\)|/PRF-LEAF|\1|\2\39|/' proof-res.txt > proof-bad.txt
        if cmp -s proof-res.txt proof-bad.txt; then
            sed 's/PRF-LEAF|\([^|]*\)|\(.\)\([0-9]*\)9|/PRF-LEAF|\1|\2\38|/' proof-res.txt > proof-bad.txt
        fi
        set +e
        "$ROOT_DIR/bin/ledgerbol-prove" VERIFY "$mst_root" proof-bad.txt >/dev/null 2>&1
        rc_mst=$?
        set -e
        if [ "$rc_mst" -eq 0 ]; then
            echo "FAIL: ledgerbol-prove VERIFY failed to catch 1-cent tampered proof"
            exit 1
        fi
        echo "PASS: ledgerbol-prove verified O(log N) inclusion and caught 1-cent lie (rc=$rc_mst)"

        # Day 3: Rotate PQ key (ROT) using v1 leaf 1 (seq=2) -> resets seq to 0!
        rm -f inbox/*
        printf 'H|RESEARCHER|2|20261204|20000001\nD|ROT-RES-01|ROT|20000001|20000001| |0.00|1|NONE|%s\n' "$r2_root" > rot.pipe
        "$ROOT_DIR/bin/ledgerbol-inbox" BUILD rot.pipe inbox/RESEARCHER.txn >/dev/null
        "$ROOT_DIR/bin/ledgerbol-pq" SIGN "researcher-seed-v1" 01 0001 RESEARCHER inbox/RESEARCHER.txn inbox/RESEARCHER.sig >/dev/null
        "$ROOT_DIR/bin/ledgerbol-batch" 20261204 >/dev/null
        "$ROOT_DIR/bin/test-v3-assert" PQ-ROT

        # Day 4: Submit fresh batch seq=1 signed with NEW v2 key leaf 0 -> MUST accept!
        rm -f inbox/*
        cat > res2.pipe <<'EOF'
H|RESEARCHER|1|20261205|20000001
D|PQ-XFR-002|XFR|20000001|20000002| |10.00|0|NONE|POST-ROTATION PQ TRANSFER
EOF
        "$ROOT_DIR/bin/ledgerbol-inbox" BUILD res2.pipe inbox/RESEARCHER.txn >/dev/null
        "$ROOT_DIR/bin/ledgerbol-pq" SIGN "researcher-seed-v2" 01 0000 RESEARCHER inbox/RESEARCHER.txn inbox/RESEARCHER.sig >/dev/null
        "$ROOT_DIR/bin/ledgerbol-batch" 20261205 >/dev/null
        "$ROOT_DIR/bin/test-v3-assert" PQ-ROT-POST

        # Configure 2-of-3 M-of-N PQ operator quorum (OP1, OP2, OP3)
        "$ROOT_DIR/bin/ledgerbol-pq" KEYGEN "op1-quorum-secret" 01 op1.pub >/dev/null
        "$ROOT_DIR/bin/ledgerbol-pq" KEYGEN "op2-quorum-secret" 01 op2.pub >/dev/null
        "$ROOT_DIR/bin/ledgerbol-pq" KEYGEN "op3-quorum-secret" 01 op3.pub >/dev/null
        {
            echo "Q-HDR|02|03"
            printf 'Q-KEY|%-12s|01|%s\n' "OP1" "$(cut -d'|' -f3 op1.pub)"
            printf 'Q-KEY|%-12s|01|%s\n' "OP2" "$(cut -d'|' -f3 op2.pub)"
            printf 'Q-KEY|%-12s|01|%s\n' "OP3" "$(cut -d'|' -f3 op3.pub)"
        } > schedules/quorum.dat

        # Day 5: Duplicate OP1+OP1 signatures on OPERATOR.txn -> MUST reject E041!
        rm -f inbox/*
        cat > opq.pipe <<'EOF'
H|OPERATOR|1|20261206|12000000
D|FRZ-ROG-01|FRZ|20000007|20000007| |0.00|0|NONE|QUORUM FREEZE ROGUE-BOT
EOF
        "$ROOT_DIR/bin/ledgerbol-inbox" BUILD opq.pipe inbox/OPERATOR.txn >/dev/null
        "$ROOT_DIR/bin/ledgerbol-pq" SIGN "op1-quorum-secret" 01 0000 OP1 inbox/OPERATOR.txn op1.sig >/dev/null
        cat op1.sig op1.sig > inbox/OPERATOR.sig
        "$ROOT_DIR/bin/ledgerbol-batch" 20261206 >/dev/null
        "$ROOT_DIR/bin/test-v3-assert" QUORUM-FAIL

        # Day 6: Distinct OP1 + OP2 signatures -> 2-of-3 quorum PASSES and freezes ROGUE-BOT!
        cp op1.sig inbox/OPERATOR.sig
        "$ROOT_DIR/bin/ledgerbol-pq" SIGN "op2-quorum-secret" 01 0000 OP2 inbox/OPERATOR.txn inbox/OPERATOR.sig APPEND >/dev/null
        "$ROOT_DIR/bin/ledgerbol-batch" 20261207 >/dev/null
        "$ROOT_DIR/bin/test-v3-assert" QUORUM-PASS
        "$ROOT_DIR/bin/ledgerbol-verify" >/dev/null
        echo "PASS: Full PQ + ROT + 2-of-3 quorum chain verified genesis-to-tip"
    )

    # Air-gapped 2-bank HTLC atomic swap (bank-a <-> bank-b)
    local preimage="atomic-swap-secret-2026"
    local hashlock
    hashlock="$(printf '%s' "$preimage" | sha256sum | awk '{print $1}')"

    (
        cd "$work/bank-a"
        "$ROOT_DIR/bin/ledgerbol-init" 20261201 >/dev/null
        printf 'H|RESEARCHER|1|20261202|20000001\nD|SWAP-HTLC-01|HLD|20000001|20000002| |100.00|20261207|HTLC|%s\n' "$hashlock" > a1.pipe
        "$ROOT_DIR/bin/ledgerbol-inbox" BUILD a1.pipe inbox/RESEARCHER.txn >/dev/null
        "$ROOT_DIR/bin/ledgerbol-batch" 20261202 >/dev/null
    )

    (
        cd "$work/bank-b"
        "$ROOT_DIR/bin/ledgerbol-init" 20261201 >/dev/null
        printf 'H|CODER|1|20261202|20000002\nD|SWAP-HTLC-01|HLD|20000002|20000001| |100.00|20261205|HTLC|%s\n' "$hashlock" > b1.pipe
        "$ROOT_DIR/bin/ledgerbol-inbox" BUILD b1.pipe inbox/CODER.txn >/dev/null
        "$ROOT_DIR/bin/ledgerbol-batch" 20261202 >/dev/null

        # Day 2 on Bank B: wrong preimage (E042) AND payer early cancel attempt (E022) MUST both fail!
        rm -f inbox/*
        cat > b2-res.pipe <<'EOF'
H|RESEARCHER|1|20261203|20000001
D|SWAP-HTLC-01|CAP|20000002|20000001| |100.00|0|NONE|wrong-preimage-guess
EOF
        cat > b2-cod.pipe <<'EOF'
H|CODER|2|20261203|20000002
D|SWAP-HTLC-01|REL|20000002|20000001| |100.00|0|NONE|ATTEMPT EARLY PAYER CANCEL
EOF
        "$ROOT_DIR/bin/ledgerbol-inbox" BUILD b2-res.pipe inbox/RESEARCHER.txn >/dev/null
        "$ROOT_DIR/bin/ledgerbol-inbox" BUILD b2-cod.pipe inbox/CODER.txn >/dev/null
        "$ROOT_DIR/bin/ledgerbol-batch" 20261203 >/dev/null
        "$ROOT_DIR/bin/test-v3-assert" HTLC-BAD

        # Day 3 on Bank B: RESEARCHER reveals true preimage and trustlessly captures $100.00!
        rm -f inbox/*
        printf 'H|RESEARCHER|2|20261204|20000001\nD|SWAP-HTLC-01|CAP|20000002|20000001| |100.00|0|NONE|%s\n' "$preimage" > b3-res.pipe
        "$ROOT_DIR/bin/ledgerbol-inbox" BUILD b3-res.pipe inbox/RESEARCHER.txn >/dev/null
        "$ROOT_DIR/bin/ledgerbol-batch" 20261204 >/dev/null
        "$ROOT_DIR/bin/test-v3-assert" HTLC-BANKB
        "$ROOT_DIR/bin/ledgerbol-verify" >/dev/null
    )

    # CODER reads the revealed preimage from Bank B's immutable journal and claims Bank A!
    (
        cd "$work/bank-a"
        local revealed
        revealed="$(grep -a -o 'atomic-swap-secret-2026' "../bank-b/master/journal.g0003" | head -n 1)"
        if [ "$revealed" != "$preimage" ]; then
            echo "FAIL: Preimage was not revealed in Bank B journal.g0003"
            exit 1
        fi
        rm -f inbox/*
        printf 'H|CODER|1|20261204|20000002\nD|SWAP-HTLC-01|CAP|20000001|20000002| |100.00|0|NONE|%s\n' "$revealed" > a2-cod.pipe
        "$ROOT_DIR/bin/ledgerbol-inbox" BUILD a2-cod.pipe inbox/CODER.txn >/dev/null
        "$ROOT_DIR/bin/ledgerbol-batch" 20261204 >/dev/null
        "$ROOT_DIR/bin/test-v3-assert" HTLC-BANKA
        "$ROOT_DIR/bin/ledgerbol-verify" >/dev/null
        echo "PASS: Air-gapped 2-bank HTLC atomic swap settled and verified across Bank A & Bank B"
    )
}

run_wave15_tests() {
    if [ ! -x bin/test-wave15-assert ] || [ ! -x bin/ledgerbol-batch ] || [ ! -x bin/ledgerbol-verify ]; then
        return 0
    fi
    echo "=== Running Wave 15 (#1): strict CLI, writer lock, manifest, conflict E044 & checkpoint rollback ==="
    local work=".agents/wave15-run"
    rm -rf "$work"
    mkdir -p "$work/bank/inbox" "$work/bank/master" "$work/bank/schedules" "$work/bank/reports/advice" "$work/scratch"
    (
        cd "$work/bank"
        "$ROOT_DIR/bin/ledgerbol-init" 20261201 >/dev/null
        cat > r1.pipe <<'EOF'
H|RESEARCHER|1|20261202|20000001
D|W15-XFR-01|XFR|20000001|20000002| |15.00|0|NONE|WAVE 15 CRASH-SAFE TEST
EOF
        "$ROOT_DIR/bin/ledgerbol-inbox" BUILD r1.pipe inbox/RESEARCHER.txn >/dev/null

        # 1. Strict CLI parser: misspelled DRY-RU, bad calendar date, bogus flag MUST fail (rc=2) with zero mutation
        local before_hash after_hash
        before_hash="$(sha256sum master/control.dat | awk '{print $1}')"
        for bad_args in "20261202 DRY-RU" "20261399" "20261202 --unknown" "--out-dir ../scratch"; do
            set +e
            # shellcheck disable=SC2086
            "$ROOT_DIR/bin/ledgerbol-batch" $bad_args >/dev/null 2>&1
            rc=$?
            set -e
            if [ "$rc" -ne 2 ]; then
                echo "FAIL: ledgerbol-batch accepted bad args '$bad_args' (rc=$rc)"
                exit 1
            fi
        done
        after_hash="$(sha256sum master/control.dat | awk '{print $1}')"
        if [ "$before_hash" != "$after_hash" ]; then
            echo "FAIL: Bad CLI args mutated control.dat!"
            exit 1
        fi
        echo "PASS: Strict CLI parser rejected all 4 malformed/misspelled invocations (rc=2, 0 mutation)"

        # 2. Isolated DRY-RUN --out-dir leaves master/ byte-identical
        local m_before m_after
        m_before="$(ls -la master | sha256sum | awk '{print $1}')"
        "$ROOT_DIR/bin/ledgerbol-batch" 20261202 DRY-RUN --out-dir ../scratch >/dev/null
        m_after="$(ls -la master | sha256sum | awk '{print $1}')"
        if [ "$m_before" != "$m_after" ] || [ ! -f "../scratch/dryrun.manifest" ]; then
            echo "FAIL: Isolated DRY-RUN --out-dir touched master/ or missed scratch manifest"
            exit 1
        fi
        echo "PASS: Isolated DRY-RUN --out-dir left master/ untouched and wrote scratch manifest"

        # 3. Single-writer lock contention / interrupted close refusal (rc=3)
        echo "LOCKED|START=2026120200000000|WRITER=CRASHED-PEER" > master/batch.lock
        set +e
        "$ROOT_DIR/bin/ledgerbol-batch" 20261202 >/dev/null 2>&1
        rc=$?
        set -e
        if [ "$rc" -ne 3 ]; then
            echo "FAIL: Expected rc=3 on active batch.lock, got rc=$rc"
            exit 1
        fi
        echo "PASS: Single-writer lock blocked concurrent/interrupted close (rc=3)"

        # Clear stale lock after verifying g0000 -> commit g0001 cleanly
        rm -f master/batch.lock
        "$ROOT_DIR/bin/ledgerbol-batch" 20261202 >/dev/null
        "$ROOT_DIR/bin/test-wave15-assert" COMMIT

        # 4. Identical replay -> E003 (g0002)
        "$ROOT_DIR/bin/ledgerbol-batch" 20261203 >/dev/null
        "$ROOT_DIR/bin/test-wave15-assert" REPLAY-OK

        # Save independent external checkpoint at g0002
        "$ROOT_DIR/bin/ledgerbol-verify" --write-checkpoint ../ext-checkpoint.dat >/dev/null

        # 5. Conflicting retry (same seq=1, DIFFERENT amount $99.00!) -> MUST reject E044 (g0003)
        cat > r1-conflict.pipe <<'EOF'
H|RESEARCHER|1|20261204|20000001
D|W15-XFR-99|XFR|20000001|20000002| |99.00|0|NONE|CONFLICTING RETRY SAME SEQ
EOF
        "$ROOT_DIR/bin/ledgerbol-inbox" BUILD r1-conflict.pipe inbox/RESEARCHER.txn >/dev/null
        "$ROOT_DIR/bin/ledgerbol-batch" 20261204 >/dev/null
        "$ROOT_DIR/bin/test-wave15-assert" CONFLICT
        "$ROOT_DIR/bin/ledgerbol-verify" --checkpoint ../ext-checkpoint.dat >/dev/null
        echo "PASS: External checkpoint verification passed at g0003 (anchored to g0002)"

        # 6. Rollback attack against external checkpoint: point control.dat back to g0001 -> MUST FAIL!
        cp master/control.dat ../ctrl.g0003.bak
        sed 's/^0003/0001/' master/control.dat > master/control.tmp && mv master/control.tmp master/control.dat
        set +e
        "$ROOT_DIR/bin/ledgerbol-verify" --checkpoint ../ext-checkpoint.dat >/dev/null 2>&1
        rc=$?
        set -e
        if [ "$rc" -eq 0 ]; then
            echo "FAIL: Verifier failed to catch rollback behind external checkpoint!"
            exit 1
        fi
        echo "PASS: Verifier caught rollback attack against external checkpoint (rc=$rc)"
        mv ../ctrl.g0003.bak master/control.dat

        # 7. Sidecar tamper detection via manifest: corrupt 1 byte of master/rejects.g0003 -> MUST FAIL!
        python3 -c '
p = "master/rejects.g0003"
b = bytearray(open(p, "rb").read())
b[5] ^= 0x01
open(p, "wb").write(b)
'
        set +e
        "$ROOT_DIR/bin/ledgerbol-verify" >/dev/null 2>&1
        rc=$?
        set -e
        if [ "$rc" -eq 0 ]; then
            echo "FAIL: Manifest verifier failed to catch tampered sidecar rejects.g0003!"
            exit 1
        fi
        echo "PASS: Canonical manifest caught 1-bit tamper in sidecar rejects.g0003 (rc=$rc)"
    )
}

run_wave16_tests() {
    if [ ! -x bin/ledgerbol-gen ] || [ ! -x bin/test-wave16-stress ]; then
        return 0
    fi
    echo "=== Running Wave 16 (#4): COBOL seeded generator, burst, over-cap refusal & determinism ==="
    local work=".agents/wave16-run"
    rm -rf "$work"
    mkdir -p "$work/gen1" "$work/gen2" "$work/burst/inbox" "$work/burst/master" "$work/burst/schedules" "$work/burst/reports/advice"
    mkdir -p "$work/overcap/inbox" "$work/overcap/master" "$work/overcap/schedules" "$work/overcap/reports/advice"

    # 1. Deterministic seed reproducibility (same seed -> byte-identical inbox)
    ./bin/ledgerbol-gen BALANCED 42 200 20261202 1 "$work/gen1" >/dev/null
    ./bin/ledgerbol-gen BALANCED 42 200 20261202 1 "$work/gen2" >/dev/null
    if ! cmp -s "$work/gen1/RESEARCHER.txn" "$work/gen2/RESEARCHER.txn"; then
        echo "FAIL: ledgerbol-gen is not byte-reproducible for identical seed!"
        exit 1
    fi
    echo "PASS: ledgerbol-gen reproduced byte-identical 200-txn fixture for seed=42"

    # 2. 200-txn BALANCED burst + exact golden SHA-256 equivalence (baseline vs binary-search + -O2)
    (
        cd "$work/burst"
        "$ROOT_DIR/bin/ledgerbol-init" 20261201 >/dev/null
        cp "../gen1/RESEARCHER.txn" inbox/RESEARCHER.txn
        "$ROOT_DIR/bin/ledgerbol-batch" 20261202 >/dev/null
        "$ROOT_DIR/bin/test-wave16-stress" BURST200
        "$ROOT_DIR/bin/ledgerbol-verify" >/dev/null
        local m_sha j_sha
        m_sha="$(sha256sum master/master.g0001 | awk '{print $1}')"
        j_sha="$(sha256sum master/journal.g0001 | awk '{print $1}')"
        if [ "$m_sha" != "bef098f2a1735549d4520ce367927a00772f1c53b1af35cc341b1450ffaca695" ] || \
           [ "$j_sha" != "5f4a97343368e8dcea0c3c5281f502b27cdab407aedd6f3fc12536ca2bde4981" ]; then
            echo "FAIL: Optimized run diverged from linear baseline! m=$m_sha j=$j_sha"
            exit 1
        fi
        cat master/metrics.g0001
        echo "PASS: Binary-search + -O2 run is byte-for-byte identical to linear baseline"
    )

    # 3. Over-cap refusal (260 txns > 256 cap) MUST reject cleanly E008 without truncating
    (
        cd "$work/overcap"
        "$ROOT_DIR/bin/ledgerbol-init" 20261201 >/dev/null
        "$ROOT_DIR/bin/ledgerbol-gen" OVER-CAP 7 260 20261202 1 inbox >/dev/null
        "$ROOT_DIR/bin/ledgerbol-batch" 20261202 >/dev/null
        "$ROOT_DIR/bin/test-wave16-stress" OVERCAP
        "$ROOT_DIR/bin/ledgerbol-verify" >/dev/null
    )

    # 4. Issue #10: Frozen tiny hand-derived RING oracle (count=2 -> 10 posts, 44 legs)
    #    + full 1,000-post RING fixture byte-for-byte equivalence vs ledgerbol-inbox BUILD
    if [ -x bin/test-bench-oracle ]; then
        mkdir -p "$work/ring-tiny/inbox" "$work/ring-tiny/master" "$work/ring-tiny/schedules" "$work/ring-tiny/reports/advice"
        mkdir -p "$work/ring-full/inbox" "$work/ring-full/master" "$work/ring-full/schedules" "$work/ring-full/reports/advice"
        mkdir -p "$work/ring-ref/inbox"

        (
            cd "$work/ring-tiny"
            "$ROOT_DIR/bin/ledgerbol-init" 20261201 >/dev/null
            "$ROOT_DIR/bin/ledgerbol-gen" RING 42 2 20261202 1 inbox >/dev/null
            "$ROOT_DIR/bin/ledgerbol-batch" 20261202 >/dev/null
            "$ROOT_DIR/bin/ledgerbol-verify" >/dev/null
        )
        ./bin/test-bench-oracle ORACLE "$work/ring-tiny" 2

        (
            cd "$work/ring-full"
            "$ROOT_DIR/bin/ledgerbol-init" 20261201 >/dev/null
            "$ROOT_DIR/bin/ledgerbol-gen" RING 42 200 20261202 1 inbox >/dev/null
            "$ROOT_DIR/bin/ledgerbol-batch" 20261202 >/dev/null
            "$ROOT_DIR/bin/ledgerbol-verify" >/dev/null
        )
        ./bin/test-bench-oracle ORACLE "$work/ring-full" 200

        # Build the prior 5-agent ring via ledgerbol-inbox BUILD (pure bash, zero Python)
        # and verify 100% byte-for-byte equivalence against ledgerbol-gen RING!
        local spec ag src_a dst_a pfx k
        for spec in "RESEARCHER:20000001:20000002:RES" "CODER:20000002:20000003:COD" "REVIEWER:20000003:20000004:REV" "DESIGNER:20000004:20000005:DES" "OPS:20000005:20000001:OPS"; do
            IFS=':' read -r ag src_a dst_a pfx <<< "$spec"
            {
                printf 'H|%s|1|20261202|%s\n' "$ag" "$src_a"
                for k in $(seq 1 200); do
                    printf 'D|BN-%s-%05d|XFR|%s|%s| |0.01|0|NONE|BENCH TXN %d\n' "$pfx" "$k" "$src_a" "$dst_a" "$k"
                done
            } > "$work/ring-ref/${ag}.pipe"
            ./bin/ledgerbol-inbox BUILD "$work/ring-ref/${ag}.pipe" "$work/ring-ref/inbox/${ag}.txn" >/dev/null
            if ! cmp -s "$work/ring-full/inbox/${ag}.txn" "$work/ring-ref/inbox/${ag}.txn"; then
                echo "FAIL: ledgerbol-gen RING diverged from prior ledgerbol-inbox fixture for ${ag}.txn!"
                exit 1
            fi
        done
        echo "PASS: ledgerbol-gen RING 5-agent 1,000-txn fixture is byte-for-byte identical to prior fixture"
    fi
}

run_wave17_tests() {
    if [ ! -x bin/test-sha512 ] || [ ! -x bin/test-wave17-redteam ]; then
        return 0
    fi
    echo "=== Running Wave 17 (#2): NIST SHA-512, durable leaf custody & financial red-team battery ==="
    ./bin/test-sha512

    local work=".agents/wave17-run"
    rm -rf "$work"
    mkdir -p "$work/bank/inbox" "$work/bank/master" "$work/bank/schedules" "$work/bank/reports/advice" "$work/custody"
    (
        cd "$work/bank"
        "$ROOT_DIR/bin/ledgerbol-init" 20261201 >/dev/null

        # Create isolated seed file (NEVER passed on argv!) and initialize h=1 durable state (2 leaves: 0, 1)
        printf 'paranoid-vault-seed-material-2026-isolated\n' > ../custody/res.seed
        "$ROOT_DIR/bin/ledgerbol-pq" KEYGEN-SAFE ../custody/res.seed ../custody/res.state 01 ../custody/res.pub L-LMS >/dev/null
        local res_root
        res_root="$(cut -d'|' -f3 ../custody/res.pub)"

        printf '%-12s|01|%s\n' "RESEARCHER" "$res_root" > schedules/pq-keys.dat
        cat > schedules/pq-policy.dat <<'EOF'
POLICY|STRICT
LEDGER-ID|LEDGERBOL-PARANOID-01
REQUIRE-V2|Y
REQUIRE-DUAL-HASH|Y
EOF

        cat > r1.pipe <<'EOF'
H|RESEARCHER|1|20261202|20000001
D|RT-XFR-001|XFR|20000001|20000002| |20.00|0|NONE|PARANOID V2 DUAL-HASH TRANSFER
EOF
        "$ROOT_DIR/bin/ledgerbol-inbox" BUILD r1.pipe inbox/RESEARCHER.txn >/dev/null

        # Attack 1: Unsigned inbox under POLICY|STRICT -> E047
        "$ROOT_DIR/bin/ledgerbol-batch" 20261202 >/dev/null
        "$ROOT_DIR/bin/test-wave17-redteam" EXPECT-E047

        # Attack 2: Downgrade attack (v1 signature under REQUIRE-V2|Y) -> E047
        "$ROOT_DIR/bin/ledgerbol-pq" SIGN "paranoid-vault-seed-material-2026-isolated" 01 0000 RESEARCHER inbox/RESEARCHER.txn inbox/RESEARCHER.sig >/dev/null
        "$ROOT_DIR/bin/ledgerbol-batch" 20261202 >/dev/null
        "$ROOT_DIR/bin/test-wave17-redteam" EXPECT-E047

        # Generate legitimate v2 dual-hash sig using durable leaf 0 (state advances 0 -> 1)
        "$ROOT_DIR/bin/ledgerbol-pq" SIGN-SAFE ../custody/res.seed ../custody/res.state 01 RESEARCHER LEDGERBOL-PARANOID-01 INBOX-BATCH 20261205 inbox/RESEARCHER.txn ../custody/good-v2.sig >/dev/null

        # Verify standalone ledgerbol-pq VERIFY validates v2 dual-hash SIGN-SAFE envelopes
        "$ROOT_DIR/bin/ledgerbol-pq" VERIFY "$res_root" inbox/RESEARCHER.txn ../custody/good-v2.sig >/dev/null
        echo "PASS: ledgerbol-pq VERIFY validated v2 dual-hash SIGN-SAFE envelope"

        # Verify SIGN-SAFE refuses height mismatch against durable state file (rc=3)
        set +e
        "$ROOT_DIR/bin/ledgerbol-pq" SIGN-SAFE ../custody/res.seed ../custody/res.state 02 RESEARCHER LEDGERBOL-PARANOID-01 INBOX-BATCH 20261205 inbox/RESEARCHER.txn ../custody/bad-h.sig >/dev/null 2>&1
        rc_badh=$?
        set -e
        if [ "$rc_badh" -ne 3 ]; then
            echo "FAIL: SIGN-SAFE did not refuse height mismatch against state file (rc=$rc_badh)"
            exit 1
        fi
        echo "PASS: SIGN-SAFE refused height mismatch against durable state file (rc=3)"

        # Attack 3: Cross-ledger replay (mutate LEDGER-ID header) -> E046
        sed 's/LEDGERBOL-PARANOID-01/OTHER-BANK-LEDGER-999/' ../custody/good-v2.sig > inbox/RESEARCHER.sig
        "$ROOT_DIR/bin/ledgerbol-batch" 20261202 >/dev/null
        "$ROOT_DIR/bin/test-wave17-redteam" EXPECT-E046

        # Attack 4: Purpose confusion (mutate PURPOSE to OPERATOR-QUORUM) -> E046
        sed 's/INBOX-BATCH     /OPERATOR-QUORUM /' ../custody/good-v2.sig > inbox/RESEARCHER.sig
        "$ROOT_DIR/bin/ledgerbol-batch" 20261202 >/dev/null
        "$ROOT_DIR/bin/test-wave17-redteam" EXPECT-E046

        # Attack 5: Expired envelope (run batch date 20261206 > expiry 20261205) -> E046
        # On a copy, because a ledger never closes an earlier date again
        cp ../custody/good-v2.sig inbox/RESEARCHER.sig
        cp -r . ../expired
        (
            cd ../expired
            "$ROOT_DIR/bin/ledgerbol-batch" 20261206 >/dev/null
            "$ROOT_DIR/bin/test-wave17-redteam" EXPECT-E046
        )

        # Attack 6: Tampered SHA-512 dual-hash field -> E047
        sed 's/^SIG-SHA512|./SIG-SHA512|f/' ../custody/good-v2.sig > inbox/RESEARCHER.sig
        if cmp -s ../custody/good-v2.sig inbox/RESEARCHER.sig; then
            sed 's/^SIG-SHA512|./SIG-SHA512|0/' ../custody/good-v2.sig > inbox/RESEARCHER.sig
        fi
        "$ROOT_DIR/bin/ledgerbol-batch" 20261202 >/dev/null
        "$ROOT_DIR/bin/test-wave17-redteam" EXPECT-E047

        # Attack 6b: Tampered FIPS 202 SHA3-512 Keccak sponge field -> E047
        sed 's/^SIG-SHA3|./SIG-SHA3|f/' ../custody/good-v2.sig > inbox/RESEARCHER.sig
        if cmp -s ../custody/good-v2.sig inbox/RESEARCHER.sig; then
            sed 's/^SIG-SHA3|./SIG-SHA3|0/' ../custody/good-v2.sig > inbox/RESEARCHER.sig
        fi
        "$ROOT_DIR/bin/ledgerbol-batch" 20261202 >/dev/null
        "$ROOT_DIR/bin/test-wave17-redteam" EXPECT-E047
        echo "PASS: Tampered FIPS 202 SHA3-512 field rejected fail-closed (E047)"

        # Positive control: Valid v2 dual-hash envelope -> ACCEPTED & POSTED (seq=1)!
        cp ../custody/good-v2.sig inbox/RESEARCHER.sig
        "$ROOT_DIR/bin/ledgerbol-batch" 20261202 >/dev/null
        "$ROOT_DIR/bin/test-wave17-redteam" V2-PASS

        # Attack 7: Durable leaf exhaustion refusal! Sign leaf 1 (last leaf), then 3rd sign MUST fail (rc=3)
        cat > r2.pipe <<'EOF'
H|RESEARCHER|2|20261203|20000001
D|RT-XFR-002|XFR|20000001|20000002| |5.00|0|NONE|SECOND LEAF SIGN
EOF
        "$ROOT_DIR/bin/ledgerbol-inbox" BUILD r2.pipe inbox/RESEARCHER.txn >/dev/null
        "$ROOT_DIR/bin/ledgerbol-pq" SIGN-SAFE ../custody/res.seed ../custody/res.state 01 RESEARCHER LEDGERBOL-PARANOID-01 INBOX-BATCH 20261205 inbox/RESEARCHER.txn inbox/RESEARCHER.sig >/dev/null
        set +e
        "$ROOT_DIR/bin/ledgerbol-pq" SIGN-SAFE ../custody/res.seed ../custody/res.state 01 RESEARCHER LEDGERBOL-PARANOID-01 INBOX-BATCH 20261205 inbox/RESEARCHER.txn ../custody/exhaust.sig >/dev/null 2>&1
        rc_exh=$?
        set -e
        if [ "$rc_exh" -ne 3 ]; then
            echo "FAIL: SIGN-SAFE did not refuse exhausted leaf tree (rc=$rc_exh)"
            exit 1
        fi
        echo "PASS: SIGN-SAFE durable state refused exhausted leaf tree (rc=3)"

        # Attack 8: Explicitly revoke RESEARCHER's key root -> E045 fail-closed!
        printf 'REV-ROOT|%s\n' "$res_root" > schedules/revoked.dat
        "$ROOT_DIR/bin/ledgerbol-batch" 20261203 >/dev/null
        "$ROOT_DIR/bin/test-wave17-redteam" EXPECT-E045

        # Attack 9: Revoked operator quorum member cannot satisfy M-of-N quorum!
        rm -f inbox/*
        printf 'op-alice-seed-2026, for this test only\n' > ../custody/opa.seed
        printf 'op-bob-seed-2026, for this test only\n' > ../custody/opb.seed
        "$ROOT_DIR/bin/ledgerbol-pq" KEYGEN-SAFE ../custody/opa.seed ../custody/opa.state 01 ../custody/opa.pub L-LMS >/dev/null
        "$ROOT_DIR/bin/ledgerbol-pq" KEYGEN-SAFE ../custody/opb.seed ../custody/opb.state 01 ../custody/opb.pub L-LMS >/dev/null
        local opa_root opb_root
        opa_root="$(cut -d'|' -f3 ../custody/opa.pub)"
        opb_root="$(cut -d'|' -f3 ../custody/opb.pub)"
        printf 'Q-HDR|02|02\nQ-KEY|%-12s|01|%s\nQ-KEY|%-12s|01|%s\n' "OP-ALICE" "$opa_root" "OP-BOB" "$opb_root" > schedules/quorum.dat
        printf 'REV-AGENT|OP-ALICE    \n' > schedules/revoked.dat
        cat > opq.pipe <<'EOF'
H|OPERATOR|1|20261204|12000000
D|OPQ-LIM-01|LIM|20000001|20000001| |777.00|0|TXN |QUORUM TEST WITH REVOKED SIGNER
EOF
        "$ROOT_DIR/bin/ledgerbol-inbox" BUILD opq.pipe inbox/OPERATOR.txn >/dev/null
        "$ROOT_DIR/bin/ledgerbol-pq" SIGN-SAFE ../custody/opa.seed ../custody/opa.state 01 OP-ALICE LEDGERBOL-PARANOID-01 INBOX-BATCH 20261208 inbox/OPERATOR.txn inbox/OPERATOR.sig >/dev/null
        "$ROOT_DIR/bin/ledgerbol-pq" SIGN-SAFE ../custody/opb.seed ../custody/opb.state 01 OP-BOB   LEDGERBOL-PARANOID-01 INBOX-BATCH 20261208 inbox/OPERATOR.txn inbox/OPERATOR.sig APPEND >/dev/null
        "$ROOT_DIR/bin/ledgerbol-batch" 20261204 >/dev/null
        local cur_gen
        cur_gen="$(cut -c1-4 master/control.dat)"
        if ! grep -q 'E041' "master/rejects.g${cur_gen}"; then
            echo "FAIL: Revoked quorum operator OP-ALICE was not blocked (expected E041 in rejects.g${cur_gen})"
            exit 1
        fi
        echo "PASS: Revoked quorum operator OP-ALICE blocked under v2 M-of-N quorum (E041)"

        "$ROOT_DIR/bin/ledgerbol-verify" >/dev/null
        echo "PASS: Full Wave 17 beyond-CNSA red-team battery passed and verified"
    )
}

run_wave18_tests() {
    if [ ! -x bin/ledgerbol-mcp ] || [ ! -x bin/test-mcp ]; then
        return 0
    fi
    echo "=== Running Wave 18 (#3): Pure-COBOL MCP 2026-07-28 stdio server & scope isolation ==="
    local work=".agents/wave18-run"
    rm -rf "$work"
    mkdir -p "$work/snap/inbox" "$work/snap/master" "$work/snap/schedules" "$work/snap/reports/advice"
    (
        cd "$work/snap"
        "$ROOT_DIR/bin/ledgerbol-init" 20261201 >/dev/null
        cat > r1.pipe <<'EOF'
H|RESEARCHER|1|20261202|20000001
D|MCP-XFR-01|XFR|20000001|20000002| |10.00|0|NONE|MCP TEST TRANSFER
EOF
        "$ROOT_DIR/bin/ledgerbol-inbox" BUILD r1.pipe inbox/RESEARCHER.txn >/dev/null
        "$ROOT_DIR/bin/ledgerbol-batch" 20261202 >/dev/null
    )

    local before_snap after_snap
    before_snap="$(find "$work/snap" -type f | sort | xargs sha256sum | sha256sum | awk '{print $1}')"

    # clientInfo.name is deliberately a tool name placed before params.name:
    # only a path-aware parser routes these requests correctly.
    local M='"_meta":{"io.modelcontextprotocol/protocolVersion":"2026-07-28","io.modelcontextprotocol/clientInfo":{"name":"post_transfer","version":"1"},"io.modelcontextprotocol/clientCapabilities":{}}'
    local BADV='"_meta":{"io.modelcontextprotocol/protocolVersion":"1900-01-01","io.modelcontextprotocol/clientCapabilities":{}}'
    local NOCAP='"_meta":{"io.modelcontextprotocol/protocolVersion":"2026-07-28"}'
    cat > "$work/mcp-in.jsonl" <<EOF
{"jsonrpc":"2.0","id":1,"method":"server/discover","params":{$M}}
{"jsonrpc":"2.0","method":"notifications/cancelled","params":{"requestId":1}}
{"jsonrpc":"2.0","id":2,"method":"tools/list","params":{$M}}
{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{$M,"name":"get_close_summary","arguments":{}}}
{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{$M,"name":"get_reconciliation_receipt","arguments":{"account":"20000001"}}}
{"jsonrpc":"2.0","id":5,"method":"tools/call","params":{$M,"name":"get_reconciliation_receipt","arguments":{"account":"20000002"}}}
{"jsonrpc":"2.0","id":6,"method":"tools/call","params":{$M,"name":"get_close_summary","arguments":{"generation":"9999"}}}
{"jsonrpc":"2.0","id":7,"method":"tools/call","params":{$M,"name":"post_transfer","arguments":{}}}
not-a-json-frame
{"jsonrpc":"2.0","id":8,"method":"tools/call","params":{$M,"name":"get_close_summary","arguments":{"path":"../../etc/passwd"}}}
{"jsonrpc":"2.0","id":9,"method":"resources/list","params":{$M}}
{"jsonrpc":"2.0","id":10,"method":"tools/list","params":{$BADV}}
{"jsonrpc":"2.0","id":11,"method":"tools/list"}
{"jsonrpc":"2.0","id":12,"method":"tools/list","params":{$NOCAP}}
{"jsonrpc":"2.0","id":13,"method":"tools/call","params":{$M,"name":"get_close_summary","arguments":{"verbose":"1"}}}
{"jsonrpc":"2.0","id":14,"method":"tools/call","params":{$M,"name":"get_reconciliation_receipt","arguments":{"account":20000001}}}
{"jsonrpc":"2.0","id":"s-1","method":"tools/call","params":{"arguments":{},"name":"get_close_summary",$M}}
{"jsonrpc":"2.0","id":15,"method":"tools/list","params":{$M},}
{"jsonrpc":"2.0","id":16,"method":"tools/list","params":{$M}
{"jsonrpc":"2.0","id":null,"method":"tools/list","params":{$M}}
{"jsonrpc":"2.0","id":17,"method":"tools/list","method":"tools/call","params":{$M}}
{"jsonrpc":"2.0","id":20,"method":"initialize","params":{"protocolVersion":"2025-11-25","capabilities":{},"clientInfo":{"name":"legacy","version":"1"}}}
{"jsonrpc":"2.0","method":"notifications/initialized"}
{"jsonrpc":"2.0","id":21,"method":"ping"}
{"jsonrpc":"2.0","id":22,"method":"tools/call","params":{"name":"get_close_summary","arguments":{}}}
EOF

    ./bin/ledgerbol-mcp --snapshot "$work/snap" --principal RESEARCHER < "$work/mcp-in.jsonl" > "$work/mcp-out.jsonl" 2> "$work/mcp-err.log"

    # Verify every stdout line is strictly valid JSON (zero banners/chatter on stdout!)
    python3 - "$work/mcp-out.jsonl" <<'PYEOF'
import json, sys
lines = [l for l in open(sys.argv[1], "r", encoding="utf-8").read().splitlines() if l.strip()]
assert len(lines) == 23, f"Expected 23 JSON-RPC responses (25 frames minus 2 notifications), got {len(lines)}"
for i, line in enumerate(lines, 1):
    obj = json.loads(line)
    assert obj.get("jsonrpc") == "2.0", f"Line {i} missing jsonrpc 2.0"
print(f"PASS: All {len(lines)} MCP stdout frames are strictly valid JSON-RPC 2.0 (0 banner chatter)")
PYEOF

    ./bin/test-mcp PROTOCOL "$work/mcp-out.jsonl"

    # Regression: unowned principal requesting receipt without account MUST receive SCOPE_DENIED (-32003), never Vault #1!
    printf '{"jsonrpc":"2.0","id":99,"method":"tools/call","params":{%s,"name":"get_reconciliation_receipt","arguments":{}}}\n' "$M" \
        | ./bin/ledgerbol-mcp --snapshot "$work/snap" --principal ROGUE-GHOST > "$work/mcp-rogue.jsonl" 2>/dev/null
    python3 - "$work/mcp-rogue.jsonl" <<'PYEOF'
import json, sys
obj = json.loads(open(sys.argv[1], "r", encoding="utf-8").read().strip())
assert obj.get("error", {}).get("code") == -32003, f"Expected SCOPE_DENIED (-32003), got {obj}"
print("PASS: MCP unowned principal denied SCOPE_DENIED (-32003), zero account-1 vault leak")
PYEOF

    after_snap="$(find "$work/snap" -type f | sort | xargs sha256sum | sha256sum | awk '{print $1}')"
    if [ "$before_snap" != "$after_snap" ]; then
        echo "FAIL: ledgerbol-mcp mutated immutable snapshot!"
        exit 1
    fi
    echo "PASS: Immutable snapshot files byte-identical before and after MCP session"
}

mcp_evidence_case() {
    # mcp_evidence_case <snapshot> <mode> <cli-state> <cli-reason> <cli-token> <test-mcp args...>
    local snap="$1" mode="$2" state="$3" reason="$4" cli_token="$5"
    shift 5
    local M='"_meta":{"io.modelcontextprotocol/protocolVersion":"2026-07-28","io.modelcontextprotocol/clientCapabilities":{}}'
    local principal="${MCP_PRINCIPAL:-RESEARCHER}" before after
    before="$(find "$snap" -type f | sort | xargs sha256sum | sha256sum)"
    {
        printf '{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{%s,"name":"get_close_summary","arguments":{}}}\n' "$M"
        printf '{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{%s,"name":"get_reconciliation_receipt","arguments":{}}}\n' "$M"
    } | ./bin/ledgerbol-mcp --snapshot "$snap" --principal "$principal" > "$snap.out" 2> "$snap.err"
    ./bin/ledgerbol status --workspace "$snap" --json > "$snap.json"
    after="$(find "$snap" -type f | sort | xargs sha256sum | sha256sum)"
    if [ "$before" != "$after" ]; then
        echo "FAIL: read-only inspection changed files in $snap"
        exit 1
    fi
    ./bin/test-mcp "$mode" "$snap.out" "$@" > "$snap.log" || { cat "$snap.log"; exit 1; }
    ./bin/test-mcp CLI "$snap.json" "$state" "$reason" "$cli_token" > "$snap.log" || { cat "$snap.log" "$snap.json"; exit 1; }
    echo "PASS: $(basename "$snap") as $principal -> $state/$reason (MCP stdio and CLI agree, files unchanged)"
}

run_wave21_tests() {
    echo "=== Running Wave 21 (#11): snapshot evidence states over real MCP stdio and CLI ==="
    local work=".agents/wave21-run" d k
    rm -rf "$work"
    mkdir -p "$work"

    # Real closes: one posted transfer, a genuinely empty night, 128 and 129 rejects, 256 accounts
    for d in posted empty rej128 rej129 acct256; do
        mkdir -p "$work/$d/inbox" "$work/$d/master" "$work/$d/schedules" "$work/$d/reports/advice"
        (
            cd "$work/$d"
            "$ROOT_DIR/bin/ledgerbol-init" 20261201 >/dev/null
            inbox=RESEARCHER
            case "$d" in
                posted)
                    printf 'H|RESEARCHER|1|20261202|20000001\nD|EV-XFR-001|XFR|20000001|20000002| |10.00|0|NONE|EVIDENCE\n' > in.pipe
                    ;;
                rej*)
                    printf 'H|RESEARCHER|1|20261202|20000001\n' > in.pipe
                    for k in $(seq 1 "${d#rej}"); do
                        printf 'D|EV-REJ-%04d|XFR|20000002|20000001| |0.01|0|NONE|NOT MY ACCOUNT\n' "$k" >> in.pipe
                    done
                    ;;
                acct256)
                    inbox=OPERATOR
                    printf 'H|OPERATOR|1|20261202|12000000\n' > in.pipe
                    for k in $(seq 1 236); do
                        printf 'D|EV-OPN-%04d|OPN|%d|%d| |400.00|0|NONE|AUDITOR     CAP BOUNDARY ACCOUNT    OPER000001000000050000000300\n' \
                            "$k" "$((20001000 + k))" "$((20001000 + k))" >> in.pipe
                    done
                    ;;
            esac
            if [ -f in.pipe ]; then
                "$ROOT_DIR/bin/ledgerbol-inbox" BUILD in.pipe "inbox/$inbox.txn" >/dev/null
            fi
            "$ROOT_DIR/bin/ledgerbol-batch" 20261202 >/dev/null
            "$ROOT_DIR/bin/ledgerbol-verify" >/dev/null
        )
    done

    mcp_evidence_case "$work/posted" VERIFIED VERIFIED-MANIFEST NONE '"posted":1' " posted=1 held=0 rejected=0" " noticeCode=NONE"
    mcp_evidence_case "$work/empty" VERIFIED VERIFIED-MANIFEST NONE '"posted":0' " posted=0 held=0 rejected=0" " rejectRegister=COMPLETE rejectRows=0"
    mcp_evidence_case "$work/rej128" VERIFIED VERIFIED-MANIFEST NONE '"rejected":128' " rejectRegister=COMPLETE rejectRows=128" " noticeCode=E013" " noticeScope=COMPLETE"
    mcp_evidence_case "$work/rej129" VERIFIED VERIFIED-MANIFEST NONE '"rejected":129' " rejectRegister=PARTIAL rejectRows=129" " noticeCode=E013" " noticeScope=PARTIAL"
    MCP_PRINCIPAL=CODER mcp_evidence_case "$work/rej129" VERIFIED VERIFIED-MANIFEST NONE '"rejected":129' " noticeCode=UNKNOWN" " noticeScope=PARTIAL"
    mcp_evidence_case "$work/acct256" VERIFIED VERIFIED-MANIFEST NONE '"posted":236' " trialBalance=0.00" " noticeCode=NONE"

    # Throwaway copies, one fault each
    fault() { rm -rf "$work/$1"; cp -r "$work/${2:-posted}" "$work/$1"; }
    withheld() { mcp_evidence_case "$work/$1" WITHHELD "$2" "$3" "$4" "$2" "$3"; }

    for k in summary rejects holds merkle journal; do
        fault "no-$k"
        rm "$work/no-$k/master/$k.g0001"
    done
    withheld no-summary INCOMPLETE MISSING_SUMMARY '"posted":null,"held":null,"rejected":null,"skipped":null'
    withheld no-rejects INCOMPLETE MISSING_REJECTS '"manifestSeal":"NONE"'
    withheld no-holds   INCOMPLETE MISSING_HOLDS   '"manifestSeal":"NONE"'
    withheld no-merkle  INCOMPLETE MISSING_MERKLE  '"manifestSeal":"NONE"'
    withheld no-journal INCOMPLETE MISSING_JOURNAL '"manifestSeal":"NONE"'

    fault no-manifest; rm "$work/no-manifest/master/manifest.g0001"
    withheld no-manifest UNVERIFIED-NO-MANIFEST MISSING_MANIFEST '"manifestSeal":"NONE"'
    fault short-seal; sed -i 's/^MF-SEAL|..../MF-SEAL|/' "$work/short-seal/master/manifest.g0001"
    withheld short-seal INVALID MALFORMED_SEAL '"manifestSeal":"NONE"'
    fault wrong-seal; sed -i 's/^MF-SEAL|.*/MF-SEAL|0000000000000000000000000000000000000000000000000000000000000000/' "$work/wrong-seal/master/manifest.g0001"
    withheld wrong-seal INVALID MANIFEST_SEAL_MISMATCH '"manifestSeal":"NONE"'
    # An earlier CLI called this file verified: a lone, well-formed seal line
    fault seal-only; sed -i '1,19d' "$work/seal-only/master/manifest.g0001"
    withheld seal-only INVALID MALFORMED_MANIFEST '"manifestSeal":"NONE"'

    # control.dat points at g0002 while the renamed artifacts still describe g0001
    fault wrong-gen
    for k in "$work"/wrong-gen/master/*.g0001; do mv "$k" "${k%1}2"; done
    sed -i 's/^0001/0002/' "$work/wrong-gen/master/control.dat"
    withheld wrong-gen INVALID GENERATION_MISMATCH '"manifestSeal":"NONE"'

    fault bad-summary; sed -i 's/^0001/0009/' "$work/bad-summary/master/summary.g0001"
    withheld bad-summary INVALID DIGEST_MISMATCH_SUMMARY '"manifestSeal":"NONE"'
    fault bad-rejects; echo tampered >> "$work/bad-rejects/master/rejects.g0001"
    withheld bad-rejects INVALID DIGEST_MISMATCH_REJECTS '"manifestSeal":"NONE"'

    # One account over the 256-row cap (one 115-byte record appended)
    fault acct257 acct256
    tail -c 115 "$work/acct256/master/master.g0001" >> "$work/acct257/master/master.g0001"
    withheld acct257 INCOMPLETE ACCOUNT_CAP_EXCEEDED '"manifestSeal":"NONE"'
    echo "PASS: Wave 21 evidence matrix: 6 verified views, 13 withheld faults, no silent defaults"
}

run_wave19_tests() {
    if [ ! -x bin/ledgerbol-reconcile ]; then
        return 0
    fi
    echo "=== Running Wave 19 (#5): 2-node crypto-style reconciliation (FINAL, REFUNDED, UNRESOLVED) ==="
    local work=".agents/wave19-run"
    rm -rf "$work"
    mkdir -p "$work/node-a/inbox" "$work/node-a/master" "$work/node-a/schedules" "$work/node-a/reports/advice"
    mkdir -p "$work/node-b/inbox" "$work/node-b/master" "$work/node-b/schedules" "$work/node-b/reports/advice"
    mkdir -p "$work/ref-a/inbox" "$work/ref-a/master" "$work/ref-a/schedules" "$work/ref-a/reports/advice"
    mkdir -p "$work/ref-b/inbox" "$work/ref-b/master" "$work/ref-b/schedules" "$work/ref-b/reports/advice"

    local secret="space-relay-htlc-secret-2026"
    local hlock
    hlock="$(printf '%s' "$secret" | sha256sum | awk '{print $1}')"

    # Lock SWAP-SPACE-1 on Node A (SYN-USD) and Node B (SYN-JOULE)
    (
        cd "$work/node-a"
        "$ROOT_DIR/bin/ledgerbol-init" 20261201 >/dev/null
        printf 'H|RESEARCHER|1|20261202|20000001\nD|SWAP-SPACE-1|HLD|20000001|20000002| |75.00|20261207|HTLC|%s\n' "$hlock" > a1.pipe
        "$ROOT_DIR/bin/ledgerbol-inbox" BUILD a1.pipe inbox/RESEARCHER.txn >/dev/null
        "$ROOT_DIR/bin/ledgerbol-batch" 20261202 >/dev/null
    )
    (
        cd "$work/node-b"
        "$ROOT_DIR/bin/ledgerbol-init" 20261201 >/dev/null
        printf 'H|CODER|1|20261202|20000002\nD|SWAP-SPACE-1|HLD|20000002|20000001| |75.00|20261205|HTLC|%s\n' "$hlock" > b1.pipe
        "$ROOT_DIR/bin/ledgerbol-inbox" BUILD b1.pipe inbox/CODER.txn >/dev/null
        "$ROOT_DIR/bin/ledgerbol-batch" 20261202 >/dev/null
    )

    # Fault case 1: Asymmetric mid-swap (Node B captured, Node A still open!) -> MUST return UNRESOLVED (rc=3)!
    (
        cd "$work/node-b"
        rm -f inbox/*
        printf 'H|RESEARCHER|1|20261203|20000001\nD|SWAP-SPACE-1|CAP|20000002|20000001| |75.00|0|NONE|%s\n' "$secret" > b2.pipe
        "$ROOT_DIR/bin/ledgerbol-inbox" BUILD b2.pipe inbox/RESEARCHER.txn >/dev/null
        "$ROOT_DIR/bin/ledgerbol-batch" 20261203 >/dev/null
    )
    set +e
    ./bin/ledgerbol-reconcile "$work/node-a" SYN-USD "$work/node-b" SYN-JOULE SWAP-SPACE-1 --json > "$work/unres.json"
    rc_unres=$?
    set -e
    if [ "$rc_unres" -ne 3 ]; then
        echo "FAIL: Expected UNRESOLVED (rc=3) on asymmetric swap, got rc=$rc_unres"
        exit 1
    fi
    python3 -c 'import json; d=json.load(open(".agents/wave19-run/unres.json")); assert d["verdict"]=="UNRESOLVED" and d["hashlockMatch"] is True'
    echo "PASS: Asymmetric mid-swap cleanly reported UNRESOLVED (rc=3, valid JSON, no false FINAL)"

    # Case 2: Complete Node A capture -> MUST return FINAL (rc=0) with matching dual receipts!
    (
        cd "$work/node-a"
        rm -f inbox/*
        printf 'H|CODER|1|20261203|20000002\nD|SWAP-SPACE-1|CAP|20000001|20000002| |75.00|0|NONE|%s\n' "$secret" > a2.pipe
        "$ROOT_DIR/bin/ledgerbol-inbox" BUILD a2.pipe inbox/CODER.txn >/dev/null
        "$ROOT_DIR/bin/ledgerbol-batch" 20261203 >/dev/null
    )
    ./bin/ledgerbol-reconcile "$work/node-a" SYN-USD "$work/node-b" SYN-JOULE SWAP-SPACE-1 --json > "$work/final.json"
    python3 -c 'import json; d=json.load(open(".agents/wave19-run/final.json")); assert d["verdict"]=="FINAL" and d["nodeA"]["unit"]=="SYN-USD" and d["nodeB"]["unit"]=="SYN-JOULE" and d["nodeA"]["trialBalance"]=="0.00" and d["nodeB"]["trialBalance"]=="0.00"'
    echo "PASS: Dual-node swap settled FINAL across SYN-USD & SYN-JOULE (per-asset TB=0.00)"

    # Case 3: Timeout/delayed evidence on both nodes -> automatic expiry -> MUST return REFUNDED (rc=0)!
    (
        cd "$work/ref-a"
        "$ROOT_DIR/bin/ledgerbol-init" 20261201 >/dev/null
        printf 'H|RESEARCHER|1|20261202|20000001\nD|SWAP-EXP-001|HLD|20000001|20000002| |40.00|20261205|HTLC|%s\n' "$hlock" > ra1.pipe
        "$ROOT_DIR/bin/ledgerbol-inbox" BUILD ra1.pipe inbox/RESEARCHER.txn >/dev/null
        "$ROOT_DIR/bin/ledgerbol-batch" 20261202 >/dev/null
        rm -f inbox/*
        "$ROOT_DIR/bin/ledgerbol-batch" 20261206 >/dev/null
    )
    (
        cd "$work/ref-b"
        "$ROOT_DIR/bin/ledgerbol-init" 20261201 >/dev/null
        printf 'H|CODER|1|20261202|20000002\nD|SWAP-EXP-001|HLD|20000002|20000001| |40.00|20261204|HTLC|%s\n' "$hlock" > rb1.pipe
        "$ROOT_DIR/bin/ledgerbol-inbox" BUILD rb1.pipe inbox/CODER.txn >/dev/null
        "$ROOT_DIR/bin/ledgerbol-batch" 20261202 >/dev/null
        rm -f inbox/*
        "$ROOT_DIR/bin/ledgerbol-batch" 20261205 >/dev/null
    )
    ./bin/ledgerbol-reconcile "$work/ref-a" SYN-USD "$work/ref-b" SYN-JOULE SWAP-EXP-001 --json > "$work/refund.json"
    python3 -c 'import json; d=json.load(open(".agents/wave19-run/refund.json")); assert d["verdict"]=="REFUNDED"'
    echo "PASS: Delayed/non-arriving swap cleanly expired and reconciled REFUNDED on both nodes"
}

run_wave20_tests() {
    if [ ! -x bin/ledgerbol-lab ] || [ ! -x bin/test-lab-oracle ]; then
        return 0
    fi
    echo "=== Running Wave 20 (#6 & #9): Auditable COBOL Money-Mechanics Lab & Independent Oracle ==="
    local work=".agents/wave20-run"
    rm -rf "$work"
    mkdir -p "$work"

    ./bin/ledgerbol-lab LOAN-CREATION BASE > "$work/loan-base.txt"
    ./bin/ledgerbol-lab LOAN-CREATION STRESS > "$work/loan-stress.txt"

    set +e
    ./bin/ledgerbol-lab LOAN-CREATION MERCHANT-SHORT > "$work/loan-merch-short.txt"
    rc_ms=$?
    ./bin/ledgerbol-lab LOAN-CREATION RESERVE-SHORT > "$work/loan-res-short.txt"
    rc_rs=$?
    ./bin/ledgerbol-lab LOAN-CREATION BAD-POST >/dev/null 2>&1
    rc_bad=$?
    set -e

    if [ "$rc_ms" -ne 3 ]; then
        echo "FAIL: MERCHANT-SHORT expected rc=3, got rc=$rc_ms"
        exit 1
    fi
    if [ "$rc_rs" -ne 3 ]; then
        echo "FAIL: RESERVE-SHORT expected rc=3, got rc=$rc_rs"
        exit 1
    fi
    if [ "$rc_bad" -eq 0 ]; then
        echo "FAIL: ledgerbol-lab BAD-POST did not catch unbalanced creation!"
        exit 1
    fi

    ./bin/test-lab-oracle "$work/loan-base.txt" "$work/loan-merch-short.txt" \
        "$work/loan-res-short.txt" "$work/loan-stress.txt"

    ./bin/ledgerbol-lab ILLIQUIDITY BASE >/dev/null
    ./bin/ledgerbol-lab ILLIQUIDITY STRESS >/dev/null
    ./bin/ledgerbol-lab AUDIT-SCOPE >/dev/null
    echo "PASS: All 3 money-mechanics lab experiments + #9 COBOL oracle verified"
}

run_wave8_ux_tests() {
    if [ ! -x bin/ledgerbol ] || [ ! -x bin/ledgerbol-inquiry ]; then
        return 0
    fi
    echo "=== Running Issue #8 UX: safe CLI front-door, space paths, JSON receipts & 3270 shift cockpit ==="
    local work=".agents/wave8 ux"
    local bank="$work/my synthetic bank"
    rm -rf "$work"
    mkdir -p "$bank/inbox" "$bank/master" "$bank/schedules" "$bank/reports/advice"

    # 1. Zero args = help (no workspace mutation), bad flags = rc=2
    ./bin/ledgerbol >/dev/null
    ./bin/ledgerbol version >/dev/null
    ./bin/ledgerbol explain E044 >/dev/null
    ./bin/ledgerbol explain E047 >/dev/null
    for bad in "unknown-cmd" "status --jsn" "status --workspace"; do
        set +e
        # shellcheck disable=SC2086
        ./bin/ledgerbol $bad >/dev/null 2>&1
        rc=$?
        set -e
        if [ "$rc" -ne 2 ]; then
            echo "FAIL: ledgerbol accepted bad CLI '$bad' (rc=$rc)"
            exit 1
        fi
    done
    echo "PASS: ledgerbol safe CLI help/version/explain OK and bad flags rejected (rc=2)"

    # 2. Seed workspace WITH SPACES containing 1 posted, 1 held (H001), 1 rejected (E014)
    (
        cd "$bank"
        "$ROOT_DIR/bin/ledgerbol-init" 20261201 >/dev/null
        cat > res.pipe <<'EOF'
H|RESEARCHER|1|20261202|20000001
D|UX-POST-01|XFR|20000001|20000002| |25.00|0|NONE|POSTED NORMAL TRANSFER
D|UX-HELD-01|XFR|20000001|20000002| |350.00|0|NONE|EXCEEDS 300 HITL LIMIT
D|UX-REJ-001|XFR|20000001|20000002| |450.00|0|NONE|EXCEEDS 400 SINGLE TXN CAP
EOF
        "$ROOT_DIR/bin/ledgerbol-inbox" BUILD res.pipe inbox/RESEARCHER.txn >/dev/null
        "$ROOT_DIR/bin/ledgerbol-batch" 20261202 >/dev/null
        "$ROOT_DIR/bin/ledgerbol-verify" >/dev/null
    )

    # 3. Verify read-only status & receipt JSON on path WITH SPACES (zero master mutation!)
    local before_h after_h
    before_h="$(sha256sum "$bank/master/control.dat" | awk '{print $1}')"
    ./bin/ledgerbol status --workspace "$bank" --json > "$work/status.json"
    ./bin/ledgerbol receipt --workspace "$bank" --out "$work/cli-receipt.json" --json >/dev/null
    after_h="$(sha256sum "$bank/master/control.dat" | awk '{print $1}')"
    if [ "$before_h" != "$after_h" ]; then
        echo "FAIL: read-only CLI mutated workspace!"
        exit 1
    fi

    # 4. Run scripted 3270 shift-handoff walk (Close Cockpit -> X Exceptions -> Y Plain Receipt -> C Amber -> C Mono -> Q)
    (
        cd "$bank"
        python3 - "$ROOT_DIR/bin/ledgerbol-inquiry" "$ROOT_DIR/$work/pty-cockpit.bin" <<'PYEOF'
import os, pty, select, subprocess, sys, time
bin_path, out_path = sys.argv[1], sys.argv[2]
master_fd, slave_fd = pty.openpty()
env = os.environ.copy()
env["TERM"] = "xterm-256color"
env["LINES"] = "24"
env["COLUMNS"] = "80"
proc = subprocess.Popen([bin_path], stdin=slave_fd, stdout=slave_fd, stderr=slave_fd, env=env, close_fds=True)
os.close(slave_fd)
chunks = []
def drain(w=0.18):
    end = time.time() + w
    while time.time() < end:
        r, _, _ = select.select([master_fd], [], [], 0.04)
        if r:
            try:
                d = os.read(master_fd, 8192)
                if not d: break
                chunks.append(d)
            except OSError:
                break
drain(0.30)
for c in [b"X\r", b"Y\r", b"C\r", b"C\r", b"Q\r"]:
    os.write(master_fd, c)
    drain(0.22)
proc.wait(timeout=5)
os.close(master_fd)
open(out_path, "wb").write(b"".join(chunks))
PYEOF
    )

    # 5. Assert "One receipt, two readers": CLI JSON & 3270 plain receipt bind exact same seals, 0 ANSI in plain receipt!
    python3 - "$work/status.json" "$bank/reports/shift-receipt.g0001.txt" "$work/pty-cockpit.bin" <<'PYEOF'
import json, sys
st = json.load(open(sys.argv[1], "r", encoding="utf-8"))
assert st["schema"] == "ledgerbol.receipt.v1"
assert st["syntheticOnly"] is True and st["readOnly"] is True
assert st["evidenceState"] == "VERIFIED-MANIFEST"
assert st["trialBalance"] == "0.00"
assert st["counts"]["posted"] == 1 and st["counts"]["held"] == 1 and st["counts"]["rejected"] == 1
rcpt = open(sys.argv[2], "r", encoding="utf-8").read()
assert "\x1b" not in rcpt, "Plain shift receipt must contain ZERO ANSI control codes!"
assert st["chainSeal"] in rcpt, "Shift receipt chain seal mismatch with CLI JSON!"
assert st["manifestSeal"] in rcpt, "Shift receipt manifest seal mismatch with CLI JSON!"
assert "[E014]" in rcpt and "[H001]" in rcpt, "Shift receipt missing exception items!"
pty_raw = open(sys.argv[3], "rb").read()
assert b"EXCEPTION" in pty_raw or b"COCKPIT" in pty_raw
assert b"MONOCHROME" in pty_raw or b"[B]" in pty_raw
print("PASS: CLI JSON & 3270 plain shift receipt bind identical seals (0 ANSI, Green/Amber/Mono verified)")
PYEOF
}

run_evidence_hardening_tests() {
    echo "=== Running evidence hardening: resealed forgeries, hostile MCP input, bounded cockpit views ==="
    local work=".agents/hardening-run" d
    rm -rf "$work"
    for d in base quoted rej129 acct256; do
        mkdir -p "$work/$d/inbox" "$work/$d/master" "$work/$d/schedules" "$work/$d/reports/advice"
        (
            cd "$work/$d"
            "$ROOT_DIR/bin/ledgerbol-init" 20261201 >/dev/null
            inbox=RESEARCHER
            printf 'H|RESEARCHER|1|20261202|20000001\n' > in.pipe
            case "$d" in
                base)
                    printf 'D|HD-POST-001|XFR|20000001|20000002| |10.00|0|NONE|POSTED\n' >> in.pipe
                    printf 'D|HD-HOLD-001|XFR|20000001|20000002| |350.00|0|NONE|NEEDS APPROVAL\n' >> in.pipe
                    ;;
                quoted)
                    inbox=OPERATOR
                    printf 'H|OPERATOR|1|20261202|12000000\n' > in.pipe
                    printf '%s\n' 'D|HD-OPEN-001|OPN|20001001|20001001| |400.00|0|NONE|A"B\C       QUOTED AGENT NAME       OPER000001000000050000000300' >> in.pipe
                    ;;
                rej129)
                    for k in $(seq 1 129); do
                        printf 'D|HD-REJ-%04d|XFR|20000002|20000001| |0.01|0|NONE|NOT MY ACCOUNT\n' "$k" >> in.pipe
                    done
                    ;;
                acct256)
                    inbox=OPERATOR
                    printf 'H|OPERATOR|1|20261202|12000000\n' > in.pipe
                    for k in $(seq 1 236); do
                        printf 'D|HD-OPN-%04d|OPN|%d|%d| |400.00|0|NONE|AUDITOR     CAP BOUNDARY ACCOUNT    OPER000001000000050000000300\n' \
                            "$k" "$((20001000 + k))" "$((20001000 + k))" >> in.pipe
                    done
                    ;;
            esac
            "$ROOT_DIR/bin/ledgerbol-inbox" BUILD in.pipe "inbox/$inbox.txn" >/dev/null
            "$ROOT_DIR/bin/ledgerbol-batch" 20261202 >/dev/null
            "$ROOT_DIR/bin/ledgerbol-verify" >/dev/null
        )
    done
    python3 - "$work" "$ROOT_DIR/bin" <<'PYEOF'
import hashlib, json, os, pty, select, shutil, subprocess, sys, time
from concurrent.futures import ThreadPoolExecutor
work, bins = os.path.abspath(sys.argv[1]), sys.argv[2]
KEYS = ["master", "journal", "holds", "pending", "rejects", "htlc", "merkle", "pq-keys", "replay", "summary", "rates", "fees", "standing"]
sha = lambda b: hashlib.sha256(b).hexdigest()
bad = []
def check(ok, name, got=""):
    if not ok:
        bad.append(name)
        print("FAIL:", name, got)

def art(d, k): return os.path.join(work, d, "master", k + ".g0001")
def rd(p): return open(p, "rb").read()
def wr(p, b): open(p, "wb").write(b)
def ctrl(d): return os.path.join(work, d, "master", "control.dat")
def clone(name, src="base"):
    shutil.copytree(os.path.join(work, src), os.path.join(work, name))
    return name

def reseal(d, parent=None, keep_chain=False):
    """Recompute every unkeyed digest, as anyone able to write the files could."""
    lines = rd(art(d, "manifest")).decode().splitlines()
    val = [l.rsplit("|", 1)[1] for l in lines]
    ver = val[0]
    keys = KEYS if ver == "2" else KEYS[:10]
    cidx = len(val) - 2
    if parent: val[4] = parent
    val[5], val[6] = sha(rd(art(d, "master"))), sha(rd(art(d, "journal")))
    if not keep_chain:
        val[cidx] = sha("|".join([val[4], val[2], val[3], val[5], val[6]]).encode())
    c, s = bytearray(rd(ctrl(d))), bytearray(rd(art(d, "summary")))
    c[12:76], c[76:140] = val[5].encode(), val[cidx].encode()
    s[208:272], s[272:336], s[336:400] = val[5].encode(), val[6].encode(), val[cidx].encode()
    wr(ctrl(d), c); wr(art(d, "summary"), s)
    for i, k in enumerate(keys): val[5 + i] = sha(rd(art(d, k)))
    val[-1] = sha("|".join(["MF-V" + ver, val[1]] + val[2:-1]).encode())
    wr(art(d, "manifest"), "".join(l.rsplit("|", 1)[0] + "|" + v + "\n" for l, v in zip(lines, val)).encode())

def patch(p, at, new):
    b = bytearray(rd(p)); b[at:at + len(new)] = new; wr(p, b)
def verdict(*dirs):
    r = subprocess.run([bins + "/test-snap-check", *[os.path.join(work, d) for d in dirs]], capture_output=True, text=True)
    return r.stdout.strip() or r.stderr.strip()

# 1. Forgeries whose digests all agree: only the ledger rules can refuse them.
clone("same"); reseal("same")
clone("chain"); reseal("chain", parent="ab" * 32, keep_chain=True)
clone("sumdate"); patch(art("sumdate", "summary"), 4, b"20261203"); reseal("sumdate")
clone("inv"); patch(art("inv", "summary"), 75, b"N"); reseal("inv")
clone("tb"); m = rd(art("tb", "master"))[57]; patch(art("tb", "master"), 57, bytes([(m + 0x10) if m < 0x90 else m - 0x10])); reseal("tb")
clone("owner"); patch(art("owner", "master"), 8, b"MALLORY     "); reseal("owner")
clone("root"); patch(art("root", "merkle"), 39, b"0" * 64); reseal("root")
clone("accts"); patch(ctrl("accts"), 140, b"000019")
clone("holds"); patch(ctrl("holds"), 146, b"000001")
clone("pends"); patch(ctrl("pends"), 152, b"000000")
clone("pendx"); patch(ctrl("pendx"), 152, b"0000X1")
clone("extra"); wr(ctrl("extra"), rd(ctrl("extra")) * 2)
clone("stale"); patch(ctrl("stale"), 0, b"0002")
expect = {
    ("base",): "VERIFIED-MANIFEST/NONE",
    ("same",): "VERIFIED-MANIFEST/NONE",
    ("chain",): "INVALID/CHAIN_SEAL_MISMATCH",
    ("sumdate",): "INVALID/SUMMARY_MISMATCH",
    ("inv",): "INVALID/INVARIANT_FAILED",
    ("tb",): "INVALID/TRIAL_BALANCE_NONZERO",
    ("owner",): "INVALID/MERKLE_ROOT_MISMATCH",
    ("root",): "INVALID/MERKLE_ROOT_MISMATCH",
    ("accts",): "INVALID/ACCOUNT_COUNT_MISMATCH",
    ("holds",): "INVALID/OPEN_ITEM_COUNT_MISMATCH",
    ("pends",): "INVALID/OPEN_ITEM_COUNT_MISMATCH",
    ("pendx",): "INVALID/MALFORMED_CONTROL",
    ("extra",): "INVALID/MALFORMED_CONTROL",
    ("base", "stale"): "INVALID/SNAPSHOT_CHANGED",
}
with ThreadPoolExecutor(4) as pool:
    for (dirs, want), got in zip(expect.items(), pool.map(lambda d: verdict(*d), expect)):
        check(got == want, "snapshot " + "+".join(dirs), f"want {want} got {got}")
if not bad: print(f"PASS: {len(expect)} snapshot verdicts, including 6 forgeries with every digest recomputed")

# 1b. Generations sealed before the Merkle node change stay valid history, but a
# ledger that has used format 2 can never fall back to format 1.
def old_root(d):
    sg = lambda n: ("-" if n < 0 else "+") + f"{abs(n):015d}"
    m, nodes = rd(art(d, "master")), []
    for i in range(0, len(m), 115):
        r = m[i:i + 115]
        h = r[50:58].hex()
        v = int(h[:-1]) * (-1 if h[-1] == "d" else 1)
        nodes.append((sha(f"MST-LEAF|{r[:8].decode()}|{sg(v)}|{r[49:50].decode()}|{r[8:20].decode()}".encode()), v))
    size = 2
    while size < len(nodes): size *= 2
    nodes += [(sha(f"MST-PAD|{i:04d}".encode()), 0) for i in range(len(nodes) + 1, size + 1)]
    while len(nodes) > 1:
        nodes = [(sha(f"MST-NODE|{a[0]}|{b[0]}|{sg(a[1] + b[1])}".encode()), a[1] + b[1]) for a, b in zip(nodes[::2], nodes[1::2])]
    patch(art(d, "merkle"), 0, b"MST-ROOT|"); patch(art(d, "merkle"), 39, nodes[0][0].encode())
def run(d, *cmd):
    r = subprocess.run([bins + "/" + cmd[0], *cmd[1:]], cwd=os.path.join(work, d), capture_output=True, text=True)
    return r.returncode, r.stdout + r.stderr
clone("old"); old_root("old"); reseal("old")
check(verdict("old") == "VERIFIED-MANIFEST/NONE", "format 1 snapshot", verdict("old"))
rc, out = run("old", "ledgerbol-prove", "PROVE", "20000001", "p.txt")
check(rc == 1 and "format 1" in out and not os.path.exists(os.path.join(work, "old", "p.txt")), "no proof from a format 1 root", out)
check(run("old", "ledgerbol-prove", "ROOT")[0] == 1 and rd(art("old", "merkle"))[:9] == b"MST-ROOT|", "a sealed root is never replaced")
rc, out = run("old", "ledgerbol-batch", "20261203"); check(rc == 0, "close on top of format 1", out)
g2 = art("old", "merkle").replace("g0001", "g0002")
check(rd(g2)[:9] == b"MST-RTV2|", "new closes use format 2")
rc, out = run("old", "ledgerbol-verify"); check(rc == 0, "mixed history replays", out)
rc, out = run("old", "ledgerbol-prove", "PROVE", "20000001", "p.txt"); check(rc == 0, "format 2 proof", out)
rc, out = run("old", "ledgerbol-prove", "VERIFY", rd(g2)[39:103].decode(), "p.txt"); check(rc == 0 and "balance" in out, "format 2 proof verifies", out)
patch(os.path.join(work, "old", "p.txt"), 0, b"PRF-HDR|")
rc, out = run("old", "ledgerbol-prove", "VERIFY", rd(g2)[39:103].decode(), "p.txt"); check(rc == 1 and "format 1" in out, "format 1 proof refused", out)
clone("down"); rc, out = run("down", "ledgerbol-batch", "20261203"); check(rc == 0, "second close", out)
patch(art("down", "merkle").replace("g0001", "g0002"), 0, b"MST-ROOT|")
rc, out = run("down", "ledgerbol-verify"); check(rc == 1 and "[g0002]: Merkle" in out, "format downgrade refused", out)
clone("gap"); run("gap", "ledgerbol-batch", "20261203")
for k in ("merkle", "manifest"): os.remove(art("gap", k).replace("g0001", "g0002"))
rc, out = run("gap", "ledgerbol-verify"); check(rc == 1 and "Merkle root missing" in out and "Manifest missing" in out, "deleted evidence refused", out)
if not bad: print("PASS: format 1 history replays, cannot issue inclusion proofs, and cannot follow format 2")

# 1c. The proof tool: full ledgers, sealed files, strict proof files
def tree(d):
    return {f: rd(os.path.join(r, f)) for r, _, fs in os.walk(os.path.join(work, d, "master")) for f in fs}
root = lambda d: rd(art(d, "merkle"))[39:103].decode()
m = rd(art("acct256", "master"))
for n in (0, 127, 254, 255):
    a = m[n * 115:n * 115 + 8].decode()
    rc, out = run("acct256", "ledgerbol-prove", "PROVE", a, f"p{n}.txt"); check(rc == 0, f"prove account {n + 1} of 256", out)
    rc, out = run("acct256", "ledgerbol-prove", "VERIFY", root("acct256"), f"p{n}.txt"); check(rc == 0 and a in out, f"verify account {n + 1} of 256", out)
rc, out = run("acct256", "ledgerbol-prove", "PROVE", "99999999", "none.txt"); check(rc == 1 and "not found" in out, "unknown account of 256", out)
before = tree("base")
for args, want in ((["PROVE", "20000001", "master/merkle.g0001"], 1), (["PROVE", "20000001", "./inbox/../master/control.dat"], 1),
                   (["PROVE", "20000001", "no/such/dir/p.txt"], 1), (["PROVE", "20000001"], 2), (["PROVE", "2000001", "x.txt"], 2),
                   (["PROVE", "20000001", "x.txt", "12"], 2), (["ROOT", "00012"], 2), (["ROOT"], 0)):
    rc, out = run("base", "ledgerbol-prove", *args); check(rc == want and "PROVE OK" not in out, "prove " + " ".join(args), f"rc={rc} {out}")
rc, out = run("base", "ledgerbol", "receipt", "--out", "master/master.g0001"); check(rc == 4, "receipt over a sealed file", f"rc={rc} {out}")
for _ in range(2):
    rc, out = run("base", "ledgerbol", "receipt", "--out", "r.json", "--json"); check(rc == 0, "receipt replaces a receipt", out)
wr(os.path.join(work, "base", "blank.json"), b"")
rc, out = run("base", "ledgerbol", "receipt", "--out", "blank.json", "--json"); check(rc == 0, "receipt into an empty file", out)
rc, out = run("base", "ledgerbol", "receipt", "--out", "/dev/null"); check(rc == 0, "receipt to a device", out)
rc, out = run("base", "ledgerbol", "receipt", "--out", "master/htlc.g0001"); check(rc == 4, "receipt over an empty sealed file", out)
rc, out = run("base", "ledgerbol-prove", "PROVE", "20000001", "master/merkle.g0000"); check(rc == 1, "proof inside master/", out)
clone("early"); run("early", "ledgerbol-batch", "20261203")
for g in "12":
    for k in ("merkle", "manifest"): os.remove(art("early", k)[:-1] + g)
rc, out = run("early", "ledgerbol-prove", "ROOT", "0001"); check(rc == 0 and "NOT PUBLISHED" in out and not os.path.exists(art("early", "merkle")), "no root inside an old history", out)
rc, out = run("early", "ledgerbol-verify"); check(rc == 0, "history from before manifests", out)
rc, out = run("early", "ledgerbol-prove", "ROOT"); check(rc == 0, "root for the latest generation", out)
rc, out = run("early", "ledgerbol-verify"); check(rc == 0, "old history with a root at the tip", out)
check(tree("base") == before, "proof and receipt tools leave master/ unchanged")
clone("extra-root"); wr(art("extra-root", "merkle"), rd(art("extra-root", "merkle")) + b"extra\n")
clone("head-root"); patch(art("head-root", "merkle"), 9, b"0009")
clone("empty-root"); wr(art("empty-root", "merkle"), b"")
for d in ("extra-root", "head-root", "empty-root"):
    was = tree(d)
    for args in (["ROOT"], ["PROVE", "20000001", "p.txt"]):
        rc, out = run(d, "ledgerbol-prove", *args); check(rc == 1, f"{d} {args[0]}", f"rc={rc} {out}")
    check(tree(d) == was, d + " unchanged")
good = rd(os.path.join(work, "acct256", "p0.txt")).decode().splitlines()
amount = good[1].split("|")[2]
hostile = {
    "extra step": good + [good[-1]], "missing step": good[:-1], "two leaves": good[:1] + [good[1].replace("|A|", "|F|")] + good[1:],
    "other header root": [good[0][:16] + "de" * 32] + good[1:], "letters in balance": [good[0], good[1].replace(amount, amount[0] + "p" * 15)] + good[2:],
    "text after leaf": [good[0], good[1].ljust(60) + "paid"] + good[2:], "depth 9": [good[0].replace("|08|", "|09|")] + good[1:], "empty": [], "leaf first": good[1:],
}
for name, lines in hostile.items():
    wr(os.path.join(work, "acct256", "bad.txt"), "".join(l + "\n" for l in lines).encode())
    rc, out = run("acct256", "ledgerbol-prove", "VERIFY", root("acct256"), "bad.txt"); check(rc == 1, "proof file with " + name, f"rc={rc} {out}")
if not bad: print(f"PASS: proofs across a full 256-account ledger, {len(hostile)} malformed proof files refused, sealed files never written")

# 1d. A trial balance that could not be read is null, never 0.00
clone("m-empty"); wr(art("m-empty", "master"), b"")
clone("m-short"); wr(art("m-short", "master"), rd(art("m-short", "master"))[:50])
clone("m-junk"); wr(art("m-junk", "master"), b"x" * 2300)
clone("m-dir"); os.remove(art("m-dir", "master")); os.mkdir(art("m-dir", "master"))
for d in ("m-empty", "m-short", "m-junk", "m-dir"):
    r = subprocess.run([bins + "/ledgerbol", "status", "--json"], cwd=os.path.join(work, d), capture_output=True, text=True, timeout=20)
    ok = r.returncode == 4 if r.returncode else json.loads(r.stdout)["trialBalance"] is None and json.loads(r.stdout)["evidenceState"] != "VERIFIED-MANIFEST"
    check(ok, "status with " + d, f"rc={r.returncode} {r.stdout}{r.stderr}")
    for tool in ("ledgerbol-verify",) + (("ledgerbol-prove",) if d == "m-dir" else ()):
        r = subprocess.run([bins + "/" + tool] + (["ROOT"] if tool.endswith("prove") else []), cwd=os.path.join(work, d), capture_output=True, text=True, timeout=20)
        check(r.returncode == 1, f"{tool} with {d}", f"rc={r.returncode} {r.stdout[-200:]}")
check(json.loads(run("base", "ledgerbol", "status", "--json")[1])["trialBalance"] == "0.00", "status with a real zero")
if not bad: print("PASS: unreadable masters give a null trial balance and an error, without hanging")

# 2. Hostile MCP input
META = {"io.modelcontextprotocol/protocolVersion": "2026-07-28", "io.modelcontextprotocol/clientCapabilities": {}}
def req(i, method="tools/call", name="get_close_summary", args=None, meta=META, **top):
    p = {"_meta": meta}
    if name: p["name"] = name
    p["arguments"] = {} if args is None else args
    return json.dumps({"jsonrpc": "2.0", "id": i, "method": method, "params": p, **top})
def mcp(d, principal, lines):
    r = subprocess.run([bins + "/ledgerbol-mcp", "--snapshot", os.path.join(work, d), "--principal", principal],
                       input="".join(l + "\n" for l in lines), capture_output=True, text=True, timeout=60)
    try: return r.returncode, [json.loads(l) for l in r.stdout.splitlines()]
    except ValueError as e: return r.returncode, [{"bad": r.stdout[:600], "why": str(e)}]
code = lambda o: o.get("error", {}).get("code")
name_meta = {**META, "io.modelcontextprotocol/clientInfo": {"name": "../../client", "version": "1..2"}}
cases = [
    ("one character id",      req("a"), lambda o: o.get("id") == "a" and "result" in o),
    ("numeric id",            req(0), lambda o: o.get("id") == 0 and "result" in o),
    ("jsonrpc missing",       '{"id":1,"method":"tools/list","params":{}}', lambda o: code(o) == -32600),
    ("jsonrpc 1.0",           req(2, jsonrpc="1.0"), lambda o: code(o) == -32600),
    ("jsonrpc number",        req(3, jsonrpc=2.0), lambda o: code(o) == -32600),
    ("arguments string",      req(4, args="x"), lambda o: code(o) == -32602),
    ("arguments array",       req(5, args=["x"]), lambda o: code(o) == -32602),
    ("params array",          '{"jsonrpc":"2.0","id":6,"method":"tools/call","params":[]}', lambda o: code(o) == -32602),
    ("duplicate params",      req(7)[:-1] + ',"params":{}}', lambda o: code(o) == -32600),
    ("key with space",        req(8).replace('"id"', '"id "') , None),
    ("method with space",     req(9, method="tools/call "), lambda o: code(o) in (-32600, -32601)),
    ("tool with space",       req(10, name="get_close_summary "), lambda o: code(o) == -32602),
    ("dots in clientInfo",    req(11, meta=name_meta), lambda o: "result" in o),
    ("dots in an argument",   req(12, args={"generation": "../1"}), lambda o: code(o) == -32602),
    ("line over 1800",        req(13, args={"generation": "9" * 1900}), lambda o: "error" in o and "result" not in o),
    ("smuggled second frame", '{"jsonrpc":"2.0","id":14,"x":"' + "a" * 60000 + req(666), lambda o: "error" in o and o.get("id") != 666),
    ("next frame still served", req(15), lambda o: o.get("id") == 15 and "result" in o),
]
# Every split position: no tail of an oversized line may be taken as a request
sweep = [" " * n + req(666) for n in range(1990, 2110, 7)] + [" " * n + req(666) for n in range(4060, 4110, 7)]
rc, out = mcp("base", "RESEARCHER", [c[1] for c in cases])
want = [c for c in cases if c[2]]
check(rc == 0 and len(out) == len(want), "one reply per request", f"rc={rc} want={len(want)} got={len(out)} {out[:1] if len(out) < 2 else ''}")
if len(out) == len(want):
    for (label, _, ok), o in zip(want, out): check(ok(o), "mcp " + label, str(o)[:300])
rc, out = mcp("base", "RESEARCHER", sweep)
check(len(out) == len(sweep) and all("error" in o and o.get("id") is None for o in out), "oversized line sweep", f"{len(out)} replies for {len(sweep)} lines")
last = subprocess.run([bins + "/ledgerbol-mcp", "--snapshot", work + "/base", "--principal", "RESEARCHER"], input=" " * 5000 + req(666), capture_output=True, text=True).stdout
check(last.count("\n") == 1 and '"error"' in last and "666" not in last, "oversized last line without newline", last[:300])

rc, out = mcp("quoted", 'A"B\\C', [req(1, name="get_reconciliation_receipt")])
text = out[0].get("result", {}).get("content", [{}])[0].get("text", "") if out else ""
check(rc == 0 and len(out) == 1 and 'A"B\\C' in text and "20001001" in text, "quoted principal", str(out)[:400])
rej = rd(art("rej129", "rejects")); at = rej.index(b"E013")
for code_bytes in (b'E"13', b"E\\13"):
    d = clone("code" + str(code_bytes[1]), "rej129"); patch(art(d, "rejects"), at, code_bytes); reseal(d)
    check(verdict(d) == "VERIFIED-MANIFEST/NONE", d + " verifies", verdict(d))
    rc, out = mcp(d, "RESEARCHER", [req(1, name="get_reconciliation_receipt")])
    text = out[0].get("result", {}).get("content", [{}])[0].get("text", "") if out else ""
    check(code_bytes.decode() in text, "hostile reject code escaped", str(out)[:300])
raw = b"".join(b'{"jsonrpc":"2.0","id":"' + i + b'","method":"nope","params":{}}\n' for i in (b"\xff", b"\xc0\xaf", b"\xed\xa0\x80", b"\xf5\x80\x80\x80", b"\xe2\x82", "\u20ac\u00e9".encode()))
r = subprocess.run([bins + "/ledgerbol-mcp", "--snapshot", work + "/base", "--principal", "RESEARCHER"], input=raw, capture_output=True)
try:
    out = [json.loads(l) for l in r.stdout.decode("utf-8").splitlines()]
    check([code(o) for o in out[:5]] == [-32700] * 5 and len(out) == 6 and out[5]["id"] == "\u20ac\u00e9", "invalid UTF-8 refused, valid UTF-8 echoed", str(out)[:400])
except ValueError as e: check(False, "replies are valid UTF-8 JSON", str(e))
rc, out = mcp("base", "RESEARCHERXYZ", [req(1)])
check(rc == 2 and not out, "principal longer than 12", f"rc={rc}")
if not bad: print(f"PASS: {len(cases)} hostile MCP frames, {len(sweep)} oversized split positions, quoted and overlong principals")

# 3. Cockpit receipts never turn missing or cut-off data into a zero
clone("no-rej"); os.remove(art("no-rej", "rejects"))
clone("no-sum"); os.remove(art("no-sum", "summary"))
clone("acct257", "acct256"); m = rd(art("acct257", "master")); wr(art("acct257", "master"), m + m[-115:])
def cockpit(d):
    mfd, sfd = pty.openpty()
    env = {**os.environ, "TERM": "xterm-256color", "LINES": "24", "COLUMNS": "80"}
    p = subprocess.Popen([bins + "/ledgerbol-inquiry"], stdin=sfd, stdout=sfd, stderr=sfd, env=env, cwd=os.path.join(work, d), close_fds=True)
    os.close(sfd)
    screen = b""
    def drain(quiet=0.4, limit=8):
        nonlocal screen
        end = time.time() + limit
        while time.time() < end and select.select([mfd], [], [], quiet)[0]:
            try: got = os.read(mfd, 65536)
            except OSError: return
            if not got: return
            screen += got
    drain(3)
    for key in (b"X\r", b"Y\r", b"Q\r"):
        if p.poll() is None:
            os.write(mfd, key); drain()
    try: rc = p.wait(10)
    except subprocess.TimeoutExpired: p.kill(); rc = "timeout"
    os.close(mfd)
    path = os.path.join(work, d, "reports", "shift-receipt.g0001.txt")
    return rc, screen, open(path, encoding="utf-8").read() if os.path.exists(path) else ""
clone("half"); wr(art("half", "master"), rd(art("half", "master"))[:1150])
names = ["same", "half", "acct256", "no-rej", "no-sum", "rej129", "acct257"]
with ThreadPoolExecutor(7) as pool: seen = dict(zip(names, pool.map(cockpit, names)))
def row(d): return next((l for l in seen[d][2].splitlines() if l.startswith("EXCEPTIONS")), "")
for d in names: check(seen[d][0] == 0, f"cockpit {d} exits cleanly", f"rc={seen[d][0]} {seen[d][1][-300:]!r}")
check("UNKNOWN" in row("no-rej"), "cockpit missing rejects", row("no-rej"))
check("129 (PARTIAL" in row("rej129"), "cockpit 129 rejects", row("rej129"))
check("UNVERIFIED" in row("no-sum"), "cockpit missing summary", row("no-sum"))
check(b"TB:UNKNOWN" in seen["half"][1] and b"PARTIAL VIEW" in seen["half"][1], "cockpit half a master", seen["half"][1][-300:])
check("UNVERIFIED" in row("acct257"), "cockpit 257 accounts", row("acct257"))
check(b"PARTIAL VIEW" in seen["acct257"][1] and b"TB:UNKNOWN" in seen["acct257"][1], "cockpit 257 accounts screen", seen["acct257"][1][-400:])
check(": 0 (source" in row("acct256"), "cockpit verified zero", row("acct256"))
check(": 1 (source" in row("same"), "cockpit held item listed", row("same"))
check(all(b"NO EXCEPTIONS IN THIS" not in seen[d][1] for d in ("no-rej", "no-sum", "acct257")), "cockpit false all clear")
if bad: sys.exit(f"{len(bad)} hardening checks failed")
print("PASS: cockpit receipts label missing, partial and unverified registers; 257 accounts do not crash the view")
PYEOF
    rm -rf "$work"
}

run_file_block_tests() {
    if [ ! -x bin/test-file-block ]; then
        return 0
    fi
    echo "=== Running block-read hashing against independent SHA-256, SHA-512 and SHA3-512 ==="
    local work
    work="$(mktemp -d /tmp/ledgerbol-block.XXXXXX)"
    python3 - "$work" "$ROOT_DIR/bin/test-file-block" <<'PYEOF'
import hashlib, os, subprocess, sys
from concurrent.futures import ThreadPoolExecutor
work, exe = sys.argv[1], sys.argv[2]
sizes = [0, 1, 2, 55, 56, 63, 64, 65, 71, 72, 73, 111, 112, 127, 128, 129,
         4095, 4096, 4097, 8191, 8192, 8193, 12345]
# Last bytes: both fills, both possible paddings, newline, plain text, 0xFF
tails = [b"\x01", b"\x02", b"\x01\x01\x01", b"\x02\x01", b" ", b"   ", b"\x00", b"\x00\x00", b"\n", b"A", b"\xff"]
bodies = {"mix": bytes((i * 131 + 17) % 256 for i in range(12345)), "one": b"\x01" * 12345, "nul": bytes(12345), "spc": b" " * 12345}
paths = []
for n in sizes:
    for bn, body in bodies.items():
        for t, tail in enumerate(tails):
            p = os.path.join(work, f"{bn}-{n}-{t}")
            with open(p, "wb") as f:
                f.write((body + tail)[-n:] if n else b"")
            paths.append(p)
bad = 0
chunks = [paths[i:i + 64] for i in range(0, len(paths), 64)]
with ThreadPoolExecutor(min(8, os.cpu_count() or 1)) as pool:
    runs = list(pool.map(lambda c: subprocess.run([exe, *c], capture_output=True, text=True), chunks))
for chunk, out in zip(chunks, runs):
    assert out.returncode == 0, out.stderr
    lines = out.stdout.splitlines()
    assert len(lines) == len(chunk)
    for line, p in zip(lines, chunk):
        data = open(p, "rb").read()
        want = " ".join([hashlib.sha256(data).hexdigest(), hashlib.sha512(data).hexdigest(), hashlib.sha3_512(data).hexdigest(), p])
        if line != want:
            bad += 1
            print("FAIL:", os.path.basename(p))
miss = subprocess.run([exe, os.path.join(work, "absent")], capture_output=True, text=True)
assert miss.returncode == 1, "a missing file must report an error"
assert bad == 0, f"{bad} digests differ"
print(f"PASS: {len(paths)} files x 3 hashes match hashlib at every block boundary and ambiguous final byte")
PYEOF
    rm -rf "$work"
}

run_recovery_tests() {
    echo "=== Running interrupted-close recovery decisions (#19) ==="
    local work rc d
    # Every reason code the close can write must have an explanation
    for d in $(grep -oE '"[EH]0[0-9]{2}"' src/ledgerbol-batch.cob | tr -d '"' | sort -u); do
        bin/ledgerbol explain "$d" >/dev/null || { echo "FAIL: no explanation for $d"; exit 1; }
    done
    echo "PASS: every reason code in the close has an explanation"
    work="$(mktemp -d /tmp/ledgerbol-recover.XXXXXX)"
    mkdir -p "$work/base/inbox" "$work/base/master" "$work/base/schedules" "$work/base/reports/advice"
    (
        cd "$work/base"
        "$ROOT_DIR/bin/ledgerbol-init" 20261201 >/dev/null
        "$ROOT_DIR/bin/ledgerbol-batch" 20261202 >/dev/null
        printf '%-12s|01|%064d\n' RESEARCHER 1 > schedules/pq-keys.dat
        "$ROOT_DIR/bin/ledgerbol-batch" 20261203 >/dev/null
        cp master/control.dat ../new.ctl
        "$ROOT_DIR/bin/ledgerbol-recover" | grep "nothing to do" >/dev/null
        rc=0; "$ROOT_DIR/bin/ledgerbol-recover" --force >/dev/null 2>&1 || rc=$?
        [ "$rc" -eq 2 ] || { echo "FAIL: unknown option returned $rc, expected 2"; exit 1; }
    )
    # Usage: expect_recovery <case> <rc> <text> ; the case directory is prepared first
    expect_recovery() {
        rc=0; (cd "$work/$1" && "$ROOT_DIR/bin/ledgerbol-recover" --writer-stopped) > "$work/$1.out" 2>&1 || rc=$?
        if [ "$rc" -ne "$2" ] || ! grep -q "$3" "$work/$1.out"; then
            echo "FAIL: recovery of $1 returned $rc, expected $2 and '$3'"; cat "$work/$1.out"; exit 1
        fi
        if [ "$2" -eq 0 ]; then
            (cd "$work/$1" && "$ROOT_DIR/bin/ledgerbol-verify" >/dev/null && grep -q '^FREE|' master/batch.lock && [ ! -e master/control.next ])
        else
            grep -q '^LOCKED|' "$work/$1/master/batch.lock" || { echo "FAIL: $1 released the lock after a refusal"; exit 1; }
        fi
        echo "PASS: recovery of $1: $3"
    }
    for d in torn unchecked damaged gone stale-key no-lock broken; do
        cp -r "$work/base" "$work/$d"
        echo "LOCKED|START=2026120300000000|WRITER=LEDGERBOL-BATCH" > "$work/$d/master/batch.lock"
        cp "$work/new.ctl" "$work/$d/master/control.next"
    done
    : > "$work/torn/master/control.dat"
    : > "$work/unchecked/master/control.dat"
    printf '0009' | dd of="$work/damaged/master/control.dat" conv=notrunc 2>/dev/null
    printf 'X' | dd of="$work/damaged/master/control.dat" bs=1 seek=2 conv=notrunc 2>/dev/null
    rm "$work/gone/master/control.dat"
    printf '%-12s|01|%064d\n' RESEARCHER 9 > "$work/stale-key/schedules/pq-keys.dat"
    cp "$work/stale-key/schedules/pq-keys.dat" "$work/no-lock/schedules/pq-keys.dat"
    rm "$work/no-lock/master/batch.lock"
    : > "$work/broken/master/control.dat"
    echo x >> "$work/broken/master/journal.g0002"

    rc=0; (cd "$work/unchecked" && "$ROOT_DIR/bin/ledgerbol-recover" >/dev/null 2>&1) || rc=$?
    if [ "$rc" -ne 3 ] || [ -s "$work/unchecked/master/control.dat" ]; then
        echo "FAIL: recovery without --writer-stopped changed the ledger or returned $rc"; exit 1
    fi
    echo "PASS: without --writer-stopped recovery only reports"
    rc=0; (cd "$work/no-lock" && "$ROOT_DIR/bin/ledgerbol-batch" 20261204 >/dev/null 2>&1) || rc=$?
    [ "$rc" -eq 3 ] || { echo "FAIL: a close started over an unfinished commit (rc=$rc)"; exit 1; }

    expect_recovery torn 0 "ROLL-FORWARD"
    cmp "$work/torn/master/control.dat" "$work/new.ctl"
    expect_recovery stale-key 0 "pq-keys.dat restored"
    expect_recovery no-lock 0 "pq-keys.dat restored"
    cmp "$work/no-lock/schedules/pq-keys.dat" "$work/base/schedules/pq-keys.dat"
    expect_recovery damaged 1 "missing or damaged"
    expect_recovery gone 1 "missing or damaged"
    expect_recovery broken 1 "DIGEST_MISMATCH_JOURNAL"

    # From here the lock names the generation its close started from (OPEN=)
    for d in early late edited bare-older older-edit older-empty no-manifests one-manifest; do
        cp -r "$work/base" "$work/$d"
        echo "LOCKED|START=2026120300000000|WRITER=LEDGERBOL-BATCH|OPEN=0001" > "$work/$d/master/batch.lock"
    done
    for d in bare-older older-edit older-empty; do
        echo "LOCKED|START=2026120300000000|WRITER=LEDGERBOL-BATCH" > "$work/$d/master/batch.lock"
    done
    sed -i 's/OPEN=0001/OPEN=0002/' "$work/early/master/batch.lock"
    printf '%-12s|01|%064d\n' RESEARCHER 9 > "$work/edited/schedules/pq-keys.dat"
    cp "$work/edited/schedules/pq-keys.dat" "$work/older-edit/schedules/pq-keys.dat"
    : > "$work/older-empty/schedules/pq-keys.dat"
    rm "$work/no-manifests"/master/manifest.g*
    rm "$work/one-manifest/master/manifest.g0002"
    expect_recovery early 0 "did not commit. Run it again"
    expect_recovery late 0 "committed. Do not run it again"
    expect_recovery edited 0 "committed. Do not run it again"
    expect_recovery bare-older 0 "Do not run that date again"
    expect_recovery older-edit 0 "RECOVER WARNING"
    for d in edited older-edit; do
        grep -q '9$' "$work/$d/schedules/pq-keys.dat" || { echo "FAIL: $d: recovery overwrote the operator's key registry"; exit 1; }
    done
    expect_recovery older-empty 0 "pq-keys.dat restored"
    expect_recovery no-manifests 0 "Do not run it again"
    expect_recovery one-manifest 1 "UNVERIFIED-NO-MANIFEST"
    cp -r "$work/base" "$work/older-bad"
    rm "$work/older-bad"/master/manifest.g*
    echo "LOCKED|START=2026120300000000|WRITER=LEDGERBOL-BATCH|OPEN=0002" > "$work/older-bad/master/batch.lock"
    printf 'X' | dd of="$work/older-bad/master/master.g0002" bs=1 seek=20 conv=notrunc 2>/dev/null
    expect_recovery older-bad 1 "UNVERIFIED-NO-MANIFEST"
    # A period close of an older release that stopped before its commit
    cp -r "$work/base" "$work/older-period"
    echo "LOCKED|WRITER=LEDGERBOL-CLOSE" > "$work/older-period/master/batch.lock"
    expect_recovery older-period 0 "did not commit. Run it again"

    # GnuCOBOL reads a file that ends in a bare carriage return without end
    for d in journal.g0001 journal.g0002 holds.g0002 manifest.g0002 control.dat; do
        cp -r "$work/base" "$work/cr"; printf '\r' >> "$work/cr/master/$d"
        rc=0; (cd "$work/cr" && timeout 20 "$ROOT_DIR/bin/ledgerbol-verify" >/dev/null 2>&1) || rc=$?
        [ "$rc" -eq 1 ] || { echo "FAIL: verify returned $rc on $d with a trailing carriage return, expected 1"; exit 1; }
        rm -rf "$work/cr"
    done
    echo "PASS: verify reports a trailing carriage return and ends"
    rm -rf "$work"
}

run_approval_tests() {
    echo "=== Running approval binding and payment lookup (#20) ==="
    local work L D old i a acct pending lookup
    work="$(mktemp -d /tmp/ledgerbol-approval.XXXXXX)"
    L="$ROOT_DIR/bin/ledgerbol"
    # Usage: send <agent> <file-number> <date> <account> ; detail lines on standard input
    send() {
        { echo "H|$1|$2|$3|$4"; cat; } > drop.pipe
        "$ROOT_DIR/bin/ledgerbol-inbox" BUILD drop.pipe "inbox/$1.txn" >/dev/null
    }
    night() { "$ROOT_DIR/bin/ledgerbol-batch" "$1" > night.log 2>&1 || { echo "FAIL: close $1"; tail -5 night.log; exit 1; }; }
    # Usage: expect <answer gNNNN code> <agent> <file-number> <ref>
    expect() {
        local got
        got="$("$L" lookup --agent "$2" --seq "$3" --ref "$4" | sed -n '1s/ *$//p')" || true
        [ "$got" = "$1" ] || { echo "FAIL: lookup $2 $3 $4 gave '$got', expected '$1'"; exit 1; }
    }
    digest_of() { grep "^$1 " "$2" | tr -d '\n' | sha256sum | cut -d' ' -f1; }
    (
        mkdir -p "$work/a/inbox" "$work/a/master" "$work/a/schedules" "$work/a/reports/advice"; cd "$work/a"
        "$ROOT_DIR/bin/ledgerbol-init" 20261201 >/dev/null
        # Genesis has no manifest, so it is no evidence that something is missing
        expect "" RESEARCHER 1 PAY-1 2>/dev/null

        # An agent restarted before the drop, after it, and after the close
        send RESEARCHER 1 20261202 20000001 <<'IN'
D|PAY-1|XFR|20000001|20000002| |25.00|0|NONE|SMALL PAYMENT
D|BIG-1|XFR|20000001|20000002| |350.00|0|NONE|FIRST LARGE PAYMENT
D|TOO-BIG|XFR|20000001|20000002| |450.00|0|NONE|OVER THE CAP
D|ESC-1|HLD|20000001|20000002| |10.00|20261220|NONE|HOLD FOR LATER
IN
        send CODER 1 20261202 20000002 <<'IN'
D|BIG-2|XFR|20000002|20000003| |380.00|0|NONE|SECOND LARGE PAYMENT
D|BIG-3|XFR|20000002|20000003| |370.00|0|NONE|LEFT ALONE
IN
        expect "" RESEARCHER 1 PAY-1 2>/dev/null
        night 20261202
        expect "POSTED g0001" RESEARCHER 1 PAY-1
        expect "POSTED g0001" RESEARCHER 1 ESC-1
        expect "HELD g0001 H001" RESEARCHER 1 BIG-1
        expect "REFUSED g0001 E014" RESEARCHER 1 TOO-BIG
        expect "NOT-SEEN g0001" RESEARCHER 1 PAY-9
        expect "NOT-SEEN g0001" RESEARCHER 2 PAY-1
        expect "UNKNOWN g0001" NOBODY 1 PAY-1
        expect "UNKNOWN g0001" researcher 1 PAY-1
        echo "PASS: lookup before the drop, before the close and after it"

        # What the approver sees is the held row, and the digest matches sha256sum
        "$L" pending > pending.txt
        D="$(digest_of BIG-1 master/pending.g0001)"
        for a in "Reference : BIG-1" "Agent     : RESEARCHER" "Pay from  : 20000001   to: 20000002" "Amount    : 350.00" \
                 "Sent      : 20261202   expires: 20261205" "Memo      : FIRST LARGE PAYMENT" "Digest    : $D" \
                 "D|BIG-1|APR|20000001|20000002| |350.00|0|NONE|$D"; do
            grep -qF "$a" pending.txt || { echo "FAIL: ledgerbol pending does not show: $a"; cat pending.txt; exit 1; }
        done
        python3 - "$ROOT_DIR/bin/ledgerbol-inquiry" "$D" pending.txt <<'PYEOF'
import os, pty, re, select, subprocess, sys, time
import struct, fcntl, termios
master, slave = pty.openpty()
fcntl.ioctl(slave, termios.TIOCSWINSZ, struct.pack("HHHH", 24, 80, 0, 0))
proc = subprocess.Popen([sys.argv[1]], stdin=slave, stdout=slave, stderr=slave, close_fds=True,
                        env=dict(os.environ, TERM="xterm-256color", LINES="24", COLUMNS="80"))
os.close(slave)
def read_until(want, limit=10):
    out, end = b"", time.time() + limit
    while time.time() < end and want not in out:
        if select.select([master], [], [], 0.05)[0]:
            try:
                out += os.read(master, 8192)
            except OSError:
                break
    return out
read_until(b"EVIDENCE")
os.write(master, b"V\r")
screen = read_until(sys.argv[2].encode()).decode("latin-1")
os.write(master, b"Q\r")
proc.wait(timeout=5)
after = re.search(r"Payer has : (\S+)\s+after this: (\S+)", open(sys.argv[3]).read())
for want in ("BIG-1", "RESEARCHER", "20000001", "20000002", "350.00", "20261202", "20261205",
             "FIRST LARGE PAYMENT", after[1], after[2], sys.argv[2]):
    if want not in screen:
        sys.exit(f"FAIL: the approval screen does not show {want}")
before, left = (float(x.replace(",", "")) for x in after.groups())
if round(before - left, 2) != 350:
    sys.exit(f"FAIL: balance goes from {before} to {left}")
PYEOF
        echo "PASS: list and screen show every field, the balance after, and the digest sha256sum gives"

        # Approvals for other details: none, another amount, another item, one digit off
        sed 's/000000000035000/000000000034900/' master/pending.g0001 > changed
        ! cmp -s changed master/pending.g0001 || { echo "FAIL: the test did not change the amount"; exit 1; }
        old="$(digest_of BIG-1 changed)"
        send OPERATOR 1 20261203 12000000 <<IN
D|BIG-1|APR|20000001|20000002| |350.00|0|NONE|LOOKS FINE TO ME
D|BIG-1|APR|20000001|20000002| |349.00|0|NONE|$old
D|BIG-1|APR|20000001|20000002| |350.00|0|NONE|$(digest_of BIG-2 master/pending.g0001)
D|BIG-1|APR|20000001|20000002| |350.00|0|NONE|${D:0:63}
D|BIG-1|APR|20000001|20000002| |350.00|0|NONE|${D}0
IN
        rm inbox/RESEARCHER.txn inbox/CODER.txn
        night 20261203
        [ "$(grep -c 'OPERATOR .*BIG-1 *E034' master/rejects.g0002)" -eq 5 ] || { echo "FAIL: not all five approvals got E034"; cat master/rejects.g0002; exit 1; }
        ! grep -q BIG-1 master/journal.g0002 || { echo "FAIL: a refused approval posted"; exit 1; }
        expect "HELD g0002 H001" RESEARCHER 1 BIG-1
        [ "$(digest_of BIG-1 master/pending.g0002)" = "$D" ] || { echo "FAIL: the digest changed while the item waited"; exit 1; }
        echo "PASS: an approval without the digest or for other details is refused with E034"

        # The printed line approves it, and the operator denies the other one
        { "$L" pending | sed -n 's/^  \(D|BIG-1|APR.*\)/\1/p'; echo "D|BIG-2|REJ|20000002|20000003| |380.00|0|NONE|NO"; } | send OPERATOR 2 20261204 12000000
        # The approval posts BIG-1 in the same close that refuses another BIG-1
        send RESEARCHER 2 20261204 20000001 <<'IN'
D|BIG-1|XFR|20000001|20000002| |450.00|0|NONE|SAME REFERENCE, TOO LARGE
IN
        night 20261204
        expect "REFUSED g0003 E035" RESEARCHER 2 BIG-1
        [ "$(grep -c 'BIG-1' master/journal.g0003)" -eq 2 ] || { echo "FAIL: the printed line did not approve BIG-1"; cat master/rejects.g0003; exit 1; }
        expect "POSTED g0003" RESEARCHER 1 BIG-1
        expect "REFUSED g0003 H001" CODER 1 BIG-2
        expect "HELD g0003 H001" CODER 1 BIG-3
        # Not a payment row, so the lookup must not guess
        expect "UNKNOWN g0003" OPERATOR 2 BIG-2

        # The same approval again, and the same references again
        pending="$("$L" pending)"
        grep -q 'BIG-3' <<<"$pending" && ! grep -q 'BIG-1' <<<"$pending" || { echo "FAIL: pending list after the decisions"; exit 1; }
        send OPERATOR 3 20261205 12000000 <<IN
D|BIG-1|APR|20000001|20000002| |350.00|0|NONE|$D
IN
        send RESEARCHER 3 20261205 20000001 <<'IN'
D|BIG-1|XFR|20000001|20000003| |350.00|0|NONE|SAME REFERENCE, OTHER PAYEE
D|PAY-1|XFR|20000001|20000002| |450.00|0|NONE|SAME REFERENCE, TOO LARGE
IN
        night 20261205
        ! grep -q BIG-1 master/journal.g0004 || { echo "FAIL: an old approval posted a reused reference"; exit 1; }
        expect "REFUSED g0004 E035" RESEARCHER 3 BIG-1
        expect "POSTED g0003" RESEARCHER 1 BIG-1
        expect "REFUSED g0004 E035" RESEARCHER 3 PAY-1
        expect "POSTED g0001" RESEARCHER 1 PAY-1
        expect "REFUSED g0004 H001" CODER 1 BIG-3
        echo "PASS: approved, denied, expired and reused references are told apart"

        # Resent file, unused lower number, other content under a used number, broken file
        rm inbox/*.txn
        send RESEARCHER 6 20261206 20000001 <<'IN'
D|PAY-5|XFR|20000001|20000002| |5.00|0|NONE|SKIPS NUMBERS
IN
        expect "NOT-SEEN g0004" RESEARCHER 6 PAY-5
        night 20261206
        night 20261206
        expect "POSTED g0005" RESEARCHER 6 PAY-5
        send RESEARCHER 4 20261207 20000001 <<'IN'
D|PAY-4|XFR|20000001|20000002| |5.00|0|NONE|TOO LATE
IN
        night 20261207
        expect "SKIPPED g0007 E003" RESEARCHER 4 PAY-4
        expect "NOT-SEEN g0007" RESEARCHER 5 PAY-3
        send RESEARCHER 6 20261207 20000001 <<'IN'
D|PAY-6|XFR|20000001|20000002| |6.00|0|NONE|OTHER CONTENT
IN
        send CODER 2 20261207 20000002 <<'IN'
D|PAY-7|XFR|20000002|20000003| |7.00|0|NONE|BROKEN TRAILER
IN
        sed 's/^T000001/T000002/' inbox/CODER.txn > t && mv t inbox/CODER.txn
        night 20261207
        expect "REFUSED g0008 E044" RESEARCHER 6 PAY-6
        expect "POSTED g0005" RESEARCHER 6 PAY-5
        expect "REFUSED g0008 E005" CODER 2 PAY-7
        send CODER 2 20261208 20000002 <<'IN'
D|PAY-7|XFR|20000002|20000003| |7.00|0|NONE|REPAIRED
IN
        night 20261208
        expect "POSTED g0009" CODER 2 PAY-7
        echo "PASS: resent, late, conflicting and broken files are told apart"

        # A period close carries the evidence forward
        "$ROOT_DIR/bin/ledgerbol-close" 20261209 >/dev/null
        [ "$(tail -n 1 master/replay.g0010)" = "FILES-ACCEPTED|000" ] || { echo "FAIL: a period close claims to have accepted files"; exit 1; }
        expect "POSTED g0009" CODER 2 PAY-7
        expect "POSTED g0001" RESEARCHER 1 PAY-1
        "$L" lookup --agent CODER --seq 2 --ref PAY-7 --json | python3 -c '
import json, sys
d = json.load(sys.stdin)
assert (d["answer"], d["generation"], d["checkedUpTo"], d["reasonCode"]) == ("POSTED", "g0009", "g0010", ""), d'
        for a in "lookup" "lookup --agent CODER --seq 2" "lookup --agent CODER --seq 0 --ref X" "lookup --agent CODER --seq 2x --ref X" \
                 "lookup --agent CODER --seq 1234567 --ref X" "lookup --agent CODER --seq 2 --ref THIRTEEN-LONG" "lookup --agent CODER --seq 2 --ref" \
                 "pending --json" "status --seq 1"; do
            i=0
            # shellcheck disable=SC2086
            "$L" $a >/dev/null 2>&1 || i=$?
            [ "$i" -eq 2 ] || { echo "FAIL: 'ledgerbol $a' returned $i, expected 2"; exit 1; }
        done

        # A key rotation starts file numbers again. What was sent before must stay visible.
        send RESEARCHER 7 20261210 20000001 <<'IN'
D|ROT-1|XFR|20000001|20000002| |4.00|0|NONE|SAME CLOSE AS THE ROTATION
D|TWICE|XFR|20000001|20000002| |450.00|0|NONE|REFUSED
D|TWICE|XFR|20000001|20000002| |340.00|0|NONE|THEN HELD
IN
        send OPERATOR 4 20261210 12000000 <<'IN'
D|OPEN-L|OPN|20000050|20000050| |0.00|0|NONE|helper      LOWERCASE NAME          OPER000000500000030000000200
D|FUND-L|XFR|51000000|20000050| |50.00|0|NONE|START
IN
        night 20261210
        expect "HELD g0011 H001" RESEARCHER 7 TWICE
        { "$L" pending | sed -n 's/^  \(D|TWICE|APR.*\)/\1/p'
          echo "D|ROT-R|ROT|20000001|20000001| |0.00|4|NONE|$(printf '%064d' 7)"
          echo "D|OPEN-M|OPN|20000040|20000040| |0.00|0|NONE|helper      LOWER ACCOUNT NUMBER    OPER000000500000030000000200"; } | send OPERATOR 5 20261211 12000000
        rm inbox/RESEARCHER.txn
        send helper 1 20261211 20000050 <<'IN'
D|LOW-1|XFR|20000050|20000002| |20.00|0|NONE|FROM A LOWERCASE AGENT
IN
        night 20261211
        for i in 1 2; do
            expect "POSTED g0011" RESEARCHER 7 ROT-1
            expect "POSTED g0012" RESEARCHER 7 TWICE
            expect "POSTED g0001" RESEARCHER 1 PAY-1
            expect "REFUSED g0001 E014" RESEARCHER 1 TOO-BIG
            expect "POSTED g0012" helper 1 LOW-1
            # The file stays in the inbox after a lower account was opened
            night 20261212
            [ "$(grep -l LOW-1 master/journal.g* | wc -l)" -eq 1 ] || { echo "FAIL: opening a lower account posted a file twice"; exit 1; }
        done
        ! grep -q ' SEQ=' reports/advice/*.txt 2>/dev/null || { echo "FAIL: cut file number in an advice file"; exit 1; }
        echo "PASS: rotation, a reference used twice, lowercase names and a new lower account"

        # Damaged evidence: never an answer about a payment
        cp -r . ../b; cd ../b
        echo "x" >> master/journal.g0001
        expect "UNKNOWN g0001" RESEARCHER 1 PAY-1
        expect "POSTED g0009" CODER 2 PAY-7
        echo "x" >> master/rejects.g0004
        expect "UNKNOWN g0004" RESEARCHER 9 PAY-9
        echo "x" >> master/pending.g0014
        for a in "pending" "lookup --agent RESEARCHER --seq 9 --ref PAY-9" "lookup --agent CODER --seq 2 --ref PAY-7"; do
            i=0
            # shellcheck disable=SC2086
            "$L" $a > out.txt 2>&1 || i=$?
            [ "$i" -eq 1 ] && grep -q '^WITHHELD' out.txt && ! grep -q 'NOT-SEEN\|POSTED\|Digest' out.txt \
                || { echo "FAIL: 'ledgerbol $a' on a changed snapshot returned $i"; cat out.txt; exit 1; }
        done
        { "$L" lookup --agent CODER --seq 2 --ref PAY-7 --json 2>/dev/null || true; } | python3 -c 'import json, sys; assert json.load(sys.stdin)["answer"] == "WITHHELD"'
        echo "PASS: changed files give UNKNOWN or nothing, never NOT-SEEN"
    )
    (
        # The replay register keeps 256 files. The first one must still be found.
        mkdir -p "$work/c/inbox" "$work/c/master" "$work/c/schedules" "$work/c/reports/advice"; cd "$work/c"
        "$ROOT_DIR/bin/ledgerbol-init" 20261201 >/dev/null
        for i in $(seq 1 38); do
            while read -r a acct; do
                echo "D|N$i|XFR|$acct|20000006| |1.00|0|NONE|NIGHT $i" | send "$a" "$i" 20261202 "$acct"
            done <<'IN'
RESEARCHER 20000001
CODER 20000002
REVIEWER 20000003
DESIGNER 20000004
OPS 20000005
ROGUE-BOT 20000007
OPERATOR 12000000
IN
            night 20261202
        done
        ! grep -q '^RESEARCHER  |000001|' master/replay.g0038 || { echo "FAIL: the first file is still in the register"; exit 1; }
        expect "POSTED g0001" RESEARCHER 1 N1
        expect "POSTED g0038" RESEARCHER 38 N38
        echo "PASS: a file older than the replay register is still found"
    )
    (
        # File 1 before a rotation posts. File 1 after it uses the same references.
        mkdir -p "$work/r/inbox" "$work/r/master" "$work/r/schedules" "$work/r/reports/advice"; cd "$work/r"
        note() {
            local got
            got="$("$L" lookup --agent "$2" --seq "$3" --ref "$4")" || true
            grep -qF "$1" <<< "$got" || { echo "FAIL: note of $2 $3 $4 lacks '$1': $got"; exit 1; }
        }
        "$ROOT_DIR/bin/ledgerbol-init" 20261201 >/dev/null
        "$ROOT_DIR/bin/ledgerbol-pq" KEYGEN test-seed-rotation 01 key.pub >/dev/null
        send RESEARCHER 1 20261202 20000001 <<'IN'
D|W|XFR|20000001|20000002| |5.00|0|NONE|FIRST
D|X|XFR|20000001|20000002| |5.00|0|NONE|FIRST
D|V|XFR|20000001|20000002| |5.00|0|NONE|FIRST
IN
        send OPERATOR 1 20261202 12000000 <<'IN'
D|FRZ-1|FRZ|20000003|20000003| |0.00|0|NONE|FREEZE
IN
        night 20261202
        send RESEARCHER 2 20261203 20000001 <<IN
D|ROT-1|ROT|20000001|20000001| |0.00|1|NONE|$(cut -d'|' -f3 key.pub)
IN
        night 20261203
        rm inbox/*.txn
        # A reference is free again after 30 generations
        for i in $(seq 3 31); do night 20261203; done
        expect "NOT-SEEN g0031" RESEARCHER 2 ROT-1
        note "a key rotation leaves no row" RESEARCHER 2 ROT-1
        note "still to be processed" RESEARCHER 1 NEW-1
        send RESEARCHER 1 20261204 20000001 <<'IN'
D|W|XFR|20000001|20000002| |450.00|0|NONE|OVER THE CAP
D|X|XFR|20000001|20000002| |310.00|0|NONE|DENIED LATER
D|V|XFR|20000001|20000002| |311.00|0|NONE|EXPIRES
IN
        "$ROOT_DIR/bin/ledgerbol-pq" SIGN test-seed-rotation 01 0000 RESEARCHER inbox/RESEARCHER.txn inbox/RESEARCHER.sig >/dev/null
        night 20261204
        expect "HELD g0032 H001" RESEARCHER 1 X
        expect "POSTED g0001" RESEARCHER 1 W
        note "did not post (g0032 E014)" RESEARCHER 1 W
        send OPERATOR 2 20261205 12000000 <<'IN'
D|X|REJ|20000001|20000002| |310.00|0|NONE|NO
IN
        for i in 20261205 20261206 20261207 20261208; do night "$i"; done
        for a in "X g0033" "V g0035"; do
            expect "POSTED g0001" RESEARCHER 1 "${a% *}"
            note "did not post (${a#* } H001)" RESEARCHER 1 "${a% *}"
            lookup="$("$L" lookup --agent RESEARCHER --seq 1 --ref "${a% *}")"
            ! grep -q "Held first" <<<"$lookup" || { echo "FAIL: ${a% *} is called posted and denied"; exit 1; }
        done
        # Before v5.2.0 there was no list of accepted files
        sed '/^FILES-ACCEPTED/,$d' master/replay.g0001 > t && mv t master/replay.g0001
        sed "s/^MF-SHA|REPLAY|.*/MF-SHA|REPLAY|$(sha256sum master/replay.g0001 | cut -d' ' -f1)/" master/manifest.g0001 > t && mv t master/manifest.g0001
        expect "UNKNOWN g0036" OPERATOR 1 FRZ-1
        note "Generations from before v5.2.0" OPERATOR 1 FRZ-1
        expect "UNKNOWN g0001" RESEARCHER 1 W
        echo "PASS: a number and references used again after a rotation"
    )
    rm -rf "$work"
}

# Complete ledgers with a known verdict and the reason for it (#18)
run_ledger_corpus() {
    echo "=== Judging the ledgers in vectors/ledgers (#18) ==="
    local name verdict rule text out rc n=0 args work
    work="$(mktemp -d /tmp/ledgerbol-corpus.XXXXXX)"
    while IFS='|' read -r name verdict rule text; do
        name="${name%% *}"; verdict="${verdict%% *}"; args=(); rc=0
        tar xzf "vectors/ledgers/$name.tar.gz" -C "$work"
        [ ! -f "$work/$name/checkpoint" ] || args=(--checkpoint checkpoint)
        out="$(cd "$work/$name" && timeout 60 "$ROOT_DIR/bin/ledgerbol-verify" "${args[@]}" 2>&1)" || rc=$?
        if [ "$verdict" = PASS ]; then
            [ "$rc" -eq 0 ] && grep -q '^VERIFY RESULT: PASS' <<< "$out"
        else
            [ "$rc" -eq 1 ] && ! grep -q 'RESULT: PASS' <<< "$out" && grep -qF -- "$text" <<< "$out"
        fi || { echo "FAIL: $name: exit $rc, expected $verdict, rule $rule: $text"; echo "$out"; exit 1; }
        n=$((n + 1))
    done < vectors/ledgers/expected.txt
    [ "$n" -eq "$(find vectors/ledgers -name '*.tar.gz' | wc -l)" ] || { echo "FAIL: $n ledgers judged, but there are others"; exit 1; }
    rm -rf "$work"
    echo "PASS: $n ledgers have the expected verdict for the expected reason"
}

# Functions for tests that write a ledger in $work, night by night
ledger_helpers() {
    # Usage: bank <dir> ; send <agent> <file-number> <date> <account> ; night <date>
    bank() {
        mkdir -p "$work/$1/inbox" "$work/$1/master" "$work/$1/schedules" "$work/$1/reports/advice"; cd "$work/$1"
        "$ROOT_DIR/bin/ledgerbol-init" 20261201 >/dev/null
    }
    send() {
        { echo "H|$1|$2|$3|$4"; cat; } > drop.pipe
        "$ROOT_DIR/bin/ledgerbol-inbox" BUILD drop.pipe "inbox/$1.txn" >/dev/null
    }
    night() { "$ROOT_DIR/bin/ledgerbol-batch" "$1" > night.log 2>&1 || { echo "FAIL: close $1"; tail -5 night.log; exit 1; }; }
    # Usage: paid <reference> <debit legs of agents in all journals> ; code <generation> <agent> <reference> <codes>
    paid() {
        got="$(cat master/journal.g* | grep -c "$1 .*+" || true)"
        [ "$got" -eq "$2" ] || { echo "FAIL: $1 has $got debit legs, expected $2"; grep -h "$1" master/journal.g*; exit 1; }
    }
    code() {
        got="$(awk -v a="$2" -v r="$3" '{ x = substr($0, 13, 12); y = substr($0, 31, 12); gsub(/ /, "", x); gsub(/ /, "", y)
            if (x == a && y == r) printf "%s", substr($0, 43, 4) }' "master/rejects.$1")"
        [ "$got" = "$4" ] || { echo "FAIL: $1 $2 $3 was refused with '$got', expected '$4'"; cat "master/rejects.$1"; exit 1; }
    }
    # Usage: refused <exit> <text> <program and arguments> ; the ledger must stay as it was
    refused() {
        local want="$1" text="$2" rc=0 before
        shift 2
        before="$(cat master/control.dat 2>&1; ls master)"
        "$@" > night.log 2>&1 || rc=$?
        [ "$rc" -eq "$want" ] && grep -qF "$text" night.log || { echo "FAIL: $* returned $rc, expected $want and '$text'"; cat night.log; exit 1; }
        [ "$before" = "$(cat master/control.dat 2>&1; ls master)" ] || { echo "FAIL: $* changed the ledger"; exit 1; }
    }
}

# What the hunt before v5.5.0 found in the batch and in init. Each group of checks here fails on the code before it.
run_batch_hardening_tests() {
    echo "=== Running the checks of the batch engine and init from the v5.5.0 review ==="
    local work i a f got
    work="$(mktemp -d /tmp/ledgerbol-hard.XXXXXX)"
    ledger_helpers
    # Usage: raw <agent> <file-number> <date> <account> ; writes records that 'inbox BUILD' would refuse
    raw() {
        python3 -c '
import sys
agent, seq, date, acct = sys.argv[1:]
rows = [l.rstrip("\n").split("|") for l in sys.stdin]
num = lambda x: int(x) if x.isdigit() else 0
print(("H%-12s%06d%s%s" % (agent, int(seq), date, acct)).ljust(128))
for r in rows:
    print(("D%-12s%-3s%8s%8s%1s%015d%08d%-4s%s" % (r[1], r[2], r[3].zfill(8), r[4].zfill(8), r[5], int(r[6]), int(r[7]), r[8], r[9])).ljust(128))
print(("T%06d%015d%016d" % (len(rows), sum(int(r[6]) for r in rows), sum(num(r[3]) + num(r[4]) for r in rows))).ljust(128))
' "$@" > "inbox/$1.txn"
    }
    has() { grep -qF -- "$2" "$1" || { echo "FAIL: $1 lacks '$2'"; cat "$1"; exit 1; }; }
    (
        # init
        bank i
        cp -r . ../i0
        refused 3 "a ledger is never replaced" "$ROOT_DIR/bin/ledgerbol-init" 20261201
        rm master/control.dat
        refused 3 "a ledger is never replaced" "$ROOT_DIR/bin/ledgerbol-init" 20261201
        diff -r schedules ../i0/schedules
        mkdir ../n; cd ../n
        for a in 20261301 20260229 2026120 202612011 today "20261201 20261202" "--help"; do
            i=0; mkdir -p master schedules
            # shellcheck disable=SC2086
            "$ROOT_DIR/bin/ledgerbol-init" $a > out 2>&1 || i=$?
            [ "$i" -eq 2 ] && [ -z "$(ls master schedules | grep dat)" ] || { echo "FAIL: init $a gave $i"; cat out; exit 1; }
        done
        rm -r master schedules; i=0; "$ROOT_DIR/bin/ledgerbol-init" > out 2>&1 || i=$?
        [ "$i" -eq 1 ]; has out "mkdir -p"
        mkdir master; i=0; "$ROOT_DIR/bin/ledgerbol-init" > out 2>&1 || i=$?
        [ "$i" -eq 1 ] && [ ! -e master/control.dat ]; has out "cannot write schedules/rates.dat"
        mkdir schedules; "$ROOT_DIR/bin/ledgerbol-init" >/dev/null; rm -r schedules
        rm -r master; mkdir -p master schedules; cp ../i0/schedules/rates.dat schedules; sed -i 1d schedules/rates.dat; cp schedules/rates.dat keep
        "$ROOT_DIR/bin/ledgerbol-init" >/dev/null; cmp keep schedules/rates.dat
        echo "PASS: init takes one real date, never replaces a ledger or a schedule, and says what it cannot write"
    )
    (
        # A dry run beside a close uses files of its own
        bank d
        echo 'D|P-1|XFR|20000001|20000002| |5.00|0|NONE|PAY' | send RESEARCHER 1 20261202 20000001
        echo mine > master/jrn-unsorted.tmp; echo mine > master/sort.wrk
        "$ROOT_DIR/bin/ledgerbol-batch" 20261202 DRY-RUN >/dev/null
        [ "$(cat master/jrn-unsorted.tmp master/sort.wrk)" = "$(printf 'mine\nmine')" ] || { echo "FAIL: a dry run wrote the working files of the close"; exit 1; }
        night 20261202
        "$ROOT_DIR/bin/ledgerbol-verify" >/dev/null
        echo "PASS: a dry run does not touch the working files of a close"

        # An emptied journal balances, but it is not the one that was sealed
        night 20261203; night 20261204
        for f in ": >" "grep -v P-1 ../d/master/journal.g0001 >"; do
            rm -rf ../e; cp -r . ../e; cd ../e; eval "$f master/journal.g0001"
            refused 2 "is missing or damaged" "$ROOT_DIR/bin/ledgerbol-batch" 20261205
            cd ../d
        done
        echo "PASS: an emptied journal among the last 30 stops the close"
    )
    (
        # One word used by two agents, and reversals of more than 64 payments
        bank r
        echo 'D|LUNCH|XFR|20000001|20000003| |5.00|0|NONE|A' | send RESEARCHER 1 20261202 20000001
        printf '%s\n' 'D|LUNCH|XFR|20000002|20000003| |7.00|0|NONE|B' 'D|LONGNAME-1|XFR|20000002|20000003| |1.00|0|NONE|C' 'D|LONGNAME-2|XFR|20000002|20000003| |2.00|0|NONE|C' | send CODER 1 20261202 20000002
        echo 'D|LUNCH|XFR|51000000|20000003| |500.00|0|NONE|FROM THE BANK' | send OPERATOR 9 20261202 12000000
        night 20261202; rm inbox/*.txn; cp -r . ../r2
        echo 'D|LUNCH|REV|0|0| |0.00|0|NONE|WHOSE' | send OPERATOR 10 20261203 12000000
        night 20261203
        code g0002 OPERATOR LUNCH E033
        cd ../r2
        printf '%s\n' 'D|LUNCH|REV|0|0| |0.00|0|NONE|AGENT=CODER NOT HUNGRY' 'D|LUNCH|REV|0|0| |0.00|0|NONE|AGENT=CODER' 'D|LUNCH|REV|0|0| |0.00|0|NONE|AGENT=RESEARCHER' \
            'D|LONGNAME-1|REV|0|0| |0.00|0|NONE|ONE' 'D|LONGNAME-2|REV|0|0| |0.00|0|NONE|TWO' 'D|LUNCH|REV|0|0| |0.00|0|NONE|AGENT=OPERATOR' 'D|LUNCH|REV|0|0| |0.00|0|NONE|AGENT=REVIEWER' | send OPERATOR 10 20261203 12000000
        night 20261203
        code g0002 OPERATOR LUNCH E021E033; code g0002 OPERATOR LONGNAME-2 ''
        [ "$(grep -c 'REV-LUN.*+0*700REVS' master/journal.g0002)" -eq 1 ] && [ "$(grep -c 'REV-LUN.*+0*500REVS' master/journal.g0002)" -eq 1 ] && [ "$(grep -c 'REV-LUN.*+0*50000REVS' master/journal.g0002)" -eq 1 ] || { echo "FAIL: reversals of LUNCH"; grep REV- master/journal.g0002; exit 1; }
        [ "$(grep -o 'REV-LONG[^ ]*' master/journal.g0002 | sort -u | wc -l)" -eq 2 ] || { echo "FAIL: two reversals share one name"; exit 1; }
        "$ROOT_DIR/bin/ledgerbol-verify" >/dev/null
        rm inbox/*
        # 80 payments, each reversed once
        { for i in $(seq 101 180); do echo "D|N$i|XFR|51000000|20000003| |1.00|0|NONE|MANY"; done; } | send OPERATOR 12 20261204 12000000
        night 20261204
        { for i in $(seq 101 180) 180; do echo "D|N$i|REV|0|0| |0.00|0|NONE|MANY"; done; } | send OPERATOR 13 20261205 12000000
        night 20261205
        code g0004 OPERATOR N180 E021
        echo "PASS: a reversal names one payment of one agent, and none is made twice"
    )
    (
        # Schedules with rows that say something else than was meant
        bank c
        while IFS='~' read -r f a; do
            rm -rf ../x; cp -r . ../x; cd ../x
            sed -i "$a" "schedules/$f.dat"
            i=0; "$ROOT_DIR/bin/ledgerbol-batch" 20261202 > out 2>&1 || i=$?
            [ "$i" -eq 2 ] && cmp -s ../c/master/control.dat master/control.dat || { echo "FAIL: $f with $a gave $i"; cat out; exit 1; }
            has out "schedules/$f.dat"
            cd ../c
        done <<'IN'
rates~1s/0035000/0.03500/
rates~1s/OPERC/OPERX/
rates~1s/50000000/50000009/
rates~1s/50000000/29000000/
rates~1s/OPER/OPRE/
rates~1s/0035000/\t035000/
fees~1s/^XFR/XFX/
fees~1s/400000000070420000000030/400000000000420000000000/
standing~1s/51000000/29000000/
fees~1s/^\(XFR\).\{15\}/\1           0.05/
fees~1s/40000000/40000009/
standing~1s/DAILY /WEEKLY/
standing~1s/STIPEND/A\tB/
standing~1s/51000000/5100000X/
standing~1s/$/ AND SO ON AND SO ON AND SO ON AND SO ON AND SO ON AND SO ON AND SO ON AND SO ON/
IN
        night 20261202
        echo "PASS: a schedule row that cannot be read as meant stops the close"

        # A standing order stops at the credit limit. ROGUE-BOT has 500.00 and no credit.
        printf '%-12s%-8s%s%s%015d%s\n' STND-000001 DAILY 20000007 20000001 30000 RENT > schedules/standing.dat
        night 20261203; code g0002 SYSTEM STND-000001 ''
        night 20261204; code g0003 SYSTEM STND-000001 E016
        "$ROOT_DIR/bin/ledgerbol-verify" >/dev/null
        echo "PASS: a standing order does not take an agent past its credit limit"
    )
    (
        # Dates of holds and approvals
        bank h
        printf '%s\n' 'D|H-OK|HLD|20000001|20000002| |5.00|20261210|NONE|ON THE DAY' 'D|H-LATE|HLD|20000001|20000002| |5.00|20261209|NONE|A DAY BEFORE' \
            'D|BIG|XFR|20000001|20000002| |310.00|0|NONE|WAITS' | send RESEARCHER 1 20261202 20000001
        night 20261202; rm inbox/*
        "$ROOT_DIR/bin/ledgerbol" pending | sed -n 's/^  \(D|BIG|APR.*\)/\1/p' > apr
        { cat apr; for i in H-OK H-LATE; do echo "D|$i|CAP|20000001|20000002| |5.00|0|NONE|CAPTURE"; done; } | send OPERATOR 1 20261210 12000000
        night 20261210
        code g0002 OPERATOR BIG E030; code g0002 OPERATOR H-LATE E020; code g0002 OPERATOR H-OK ''
        rm inbox/OPERATOR.txn
        raw RESEARCHER 2 20261211 20000001 <<'IN'
D|H-BAD1|HLD|20000001|20000002| |500|20261131|NONE|NO SUCH DAY
D|H-BAD2|HLD|20000001|20000002| |500|99999999|NONE|NO SUCH DAY
D|H-EVER|HLD|20000001|20000002| |500|0|NONE|NO LAST DAY
IN
        night 20261211
        code g0003 RESEARCHER H-BAD1 E008; code g0003 RESEARCHER H-BAD2 E008; code g0003 RESEARCHER H-EVER ''
        raw RESEARCHER 3 2026121X 20000001 <<< 'D|LOST|XFR|20000001|20000002| |500|0|NONE|DATE'
        night 20261212; code g0004 RESEARCHER HEADER E001
        raw RESEARCHER 3 20261213 2000000X <<< 'D|LOST|XFR|20000001|20000002| |500|0|NONE|ACCOUNT'
        night 20261213; code g0005 RESEARCHER HEADER E001
        echo "PASS: nothing is captured or approved after its last day, also when nights were skipped"
    )
    (
        # New accounts: limits that are not digits, and the 65th agent
        bank o
        { for i in $(seq -w 1 55); do printf 'D|OPN-%s|OPN|200001%s|0| |0|0|NONE|%-12s%-24s%-4s%8s%8s%8s\n' "$i" "$i" "AGENT-$i" NEW OPER 00001000 "" ""; done
          printf 'D|SPACE|OPN|20000301|0| |0|0|NONE|MY BOT      NEW\nD|SLASH|OPN|20000302|0| |0|0|NONE|A/B         NEW\n'; } | raw OPERATOR 1 20261202 12000000
        night 20261202
        code g0001 OPERATOR OPN-55 ''; code g0001 OPERATOR SPACE E008; code g0001 OPERATOR SLASH E008
        { printf 'D|A|OPN|20000201|0| |0|0|NONE|%-12s%-24s%-4s%8s%8s%8s\n' AGENT-56 NEW OPER "" "" 1,000.00
          printf 'D|B|OPN|20000202|0| |0|0|NONE|%-12s%-24s%-4s%8s%8s%8s\n' AGENT-56 NEW OPER 00001000 "" ""
          printf 'D|C|OPN|20000203|0| |0|0|NONE|%-12s%-24s%-4s\n' AGENT-57 NEW OPER
          printf 'D|D|OPN|20000204|0| |0|0|NONE|%-12s%-24s%-4s\n' AGENT-56 SECOND OPER; } | raw OPERATOR 2 20261203 12000000
        night 20261203
        code g0002 OPERATOR A E008; code g0002 OPERATOR B ''; code g0002 OPERATOR C E008; code g0002 OPERATOR D ''
        "$ROOT_DIR/bin/ledgerbol-verify" >/dev/null
        echo "PASS: an account opens with readable limits, and only for an agent whose files a close can read"
    )
    (
        # A group that is paid from two accounts: the funds of each count, not those of both
        bank g
        raw RESEARCHER 1 20261202 20000001 <<'IN'
D|BOTH|CMP|21000001|20000003|D|30000|0|NONE|FROM THE RESERVE
D|BOTH|CMP|20000001|20000003|D|29000|0|NONE|FROM OPERATING
D|BOTH|CMP|20000001|20000003|C|59000|0|NONE|TO REVIEWER
D|OVER|CMP|21000002|20000003|D|100|0|NONE|NOT THE OWNER
D|OVER|CMP|21000002|20000003|C|100|0|NONE|NOT THE OWNER
IN
        night 20261202; code g0001 RESEARCHER BOTH ''; code g0001 RESEARCHER OVER E018E018
        raw RESEARCHER 2 20261203 20000001 <<'IN'
D|TWICE|CMP|21000001|20000003|D|15000|0|NONE|FROM THE RESERVE
D|TWICE|CMP|21000001|20000003|D|15000|0|NONE|FROM THE RESERVE
D|TWICE|CMP|20000001|20000003|C|30000|0|NONE|MORE THAN IT HAS
IN
        night 20261203; code g0002 RESEARCHER TWICE E018E018E018
        echo "PASS: a group is checked against the limits and funds of each account that pays"
    )
    (
        # The end of the calendar
        mkdir -p "$work/z/inbox" "$work/z/master" "$work/z/schedules" "$work/z/reports/advice"; cd "$work/z"
        "$ROOT_DIR/bin/ledgerbol-init" 99991231 >/dev/null
        cp master/control.dat before; i=0; "$ROOT_DIR/bin/ledgerbol-batch" > out 2>&1 || i=$?
        [ "$i" -eq 2 ] && cmp -s before master/control.dat || { echo "FAIL: close after 99991231 gave $i"; cat out; exit 1; }
        has out "no business date after"
        echo "PASS: no close after the last date of the calendar"
    )
    rm -rf "$work"
}

# One reference, one payment (#24), and what a close checks before it starts (#23)
run_reference_tests() {
    echo "=== Running one payment per reference, shares, and the checks before a close (#24, #23) ==="
    local work i a f got
    work="$(mktemp -d /tmp/ledgerbol-refs.XXXXXX)"
    ledger_helpers
    (
        bank a
        pay() { cat <<'IN'
D|RENT|XFR|20000001|20000002| |20.00|0|NONE|RENT
D|GROUP|CMP|20000001|20000002|D|9.00|0|NONE|TWO PAYEES
D|GROUP|CMP|20000001|20000002|C|4.00|0|NONE|TWO PAYEES
D|GROUP|CMP|20000001|20000003|C|5.00|0|NONE|TWO PAYEES
D|SHARE|SPL|20000001|20000002|D|8.00|0|NONE|SPLIT
D|SHARE|SPL|20000001|20000002|C|0.00|1|NONE|SPLIT
D|SHARE|SPL|20000001|20000003|C|0.00|3|NONE|SPLIT
D|ESCROW|HLD|20000001|20000002| |7.00|20270101|NONE|HOLD
D|LARGE|XFR|20000001|20000002| |310.00|0|NONE|WAITS FOR APPROVAL
D|REFUSED|XFR|20000001|20000002| |450.00|0|NONE|OVER THE CAP
IN
        }
        # Sent, then resent by an agent that restarted and only knows the next number
        pay | send RESEARCHER 1 20261202 20000001
        echo 'D|RENT|XFR|20000002|20000003| |3.00|0|NONE|SAME WORD, OTHER AGENT' | send CODER 1 20261202 20000002
        night 20261202
        code g0001 RESEARCHER LARGE H001; code g0001 RESEARCHER REFUSED E014
        rm inbox/CODER.txn
        pay | send RESEARCHER 2 20261203 20000001
        night 20261203
        for a in "RENT E035" "GROUP E035E035E035" "SHARE E035E035E035" "ESCROW E035" "LARGE E035" "REFUSED E014"; do code g0002 RESEARCHER $a; done
        paid RENT 2; paid GROUP 1; paid SHARE 1; paid ESCROW 1; paid LARGE 0
        echo "PASS: the same payments under a new file number are not made again, waiting ones included"

        # The operator decides first, then the agent's file. CAP and REL use the hold's reference.
        { "$ROOT_DIR/bin/ledgerbol" pending | sed -n 's/^  \(D|LARGE|APR.*\)/\1/p'; echo 'D|ESCROW|CAP|20000001|20000002| |7.00|0|NONE|CAPTURE'; } | send OPERATOR 1 20261204 12000000
        pay | send RESEARCHER 3 20261204 20000001
        night 20261204
        for a in "LARGE E035" "ESCROW E035" "RENT E035"; do code g0003 RESEARCHER $a; done
        code g0003 OPERATOR ESCROW ''
        paid LARGE 1; paid ESCROW 2
        grep -q 'LARGE  *E035.*g0003' master/rejects.g0003 || { echo "FAIL: the refusal does not say when it was paid"; cat master/rejects.g0003; exit 1; }

        # What was refused, denied or has expired was never paid
        send RESEARCHER 4 20261205 20000001 <<'IN'
D|REFUSED|XFR|20000001|20000002| |45.00|0|NONE|CORRECTED
D|DENIED|XFR|20000001|20000002| |311.00|0|NONE|WAITS
D|LAPSED|XFR|20000001|20000002| |312.00|0|NONE|WAITS
D|TWICE|XFR|20000001|20000002| |1.00|0|NONE|FIRST
D|TWICE|XFR|20000001|20000003| |2.00|0|NONE|OTHER PAYEE
D|MIXED|HLD|20000001|20000002| |1.00|20270101|NONE|FIRST
D|MIXED|XFR|20000001|20000002| |1.00|0|NONE|OTHER CODE
IN
        rm inbox/OPERATOR.txn
        night 20261205
        code g0004 RESEARCHER TWICE E035; code g0004 RESEARCHER MIXED E035; code g0004 RESEARCHER REFUSED ''
        rm inbox/RESEARCHER.txn
        echo 'D|DENIED|REJ|20000001|20000002| |311.00|0|NONE|NO' | send OPERATOR 2 20261206 12000000
        for i in 20261206 20261207 20261208 20261209; do night "$i"; done
        send RESEARCHER 5 20261210 20000001 <<'IN'
D|DENIED|XFR|20000001|20000002| |31.00|0|NONE|SMALLER
D|LAPSED|XFR|20000001|20000002| |32.00|0|NONE|SMALLER
IN
        night 20261210
        paid REFUSED 1; paid TWICE 1; paid DENIED 1; paid LAPSED 1
        echo "PASS: refused, denied and expired payments leave their reference free"

        # 30 generations: RENT was paid in g0001
        for i in $(seq 10 30); do night 20261211; done
        echo 'D|RENT|XFR|20000001|20000002| |20.00|0|NONE|RENT' | send RESEARCHER 6 20261212 20000001
        night 20261212
        code g0031 RESEARCHER RENT E035
        echo 'D|RENT|XFR|20000001|20000002| |20.00|0|NONE|RENT' | send RESEARCHER 7 20261212 20000001
        night 20261212
        paid RENT 3
        echo "PASS: a reference is refused for 30 generations and free in the 31st"

        # An old journal that cannot be read must not look like one without payments
        for f in "rm master/journal.g0020" "sed -i 1d master/journal.g0004" "sed -i 1s/+0/+1/ master/journal.g0009" "cp master/journal.g0010 master/journal.g0009"; do
            rm -rf ../d; cp -r . ../d; cd ../d
            $f
            refused 2 "is missing or damaged" "$ROOT_DIR/bin/ledgerbol-batch" 20261213
            cd ../a
        done
        "$ROOT_DIR/bin/ledgerbol-verify" >/dev/null || { echo "FAIL: verify"; exit 1; }
        echo "PASS: a missing or damaged journal among the last 30 stops the close"
    )
    (
        # The daily limit of RESEARCHER is 500.00 per date, however many closes there are
        bank l
        echo "D|DAY-1|XFR|20000001|20000002| |290.00|0|NONE|FIRST PART" | send RESEARCHER 1 20261202 20000001
        echo 'D|FUND|XFR|51000000|20000001| |5000.00|0|NONE|FUNDING' | send OPERATOR 1 20261202 12000000
        night 20261202
        rm inbox/OPERATOR.txn
        printf '%s\n' 'D|DAY-4|XFR|20000001|20000002| |210.01|0|NONE|ONE CENT TOO MUCH' 'D|DAY-5|HLD|20000001|20000002| |210.00|20270101|NONE|EXACTLY' | send RESEARCHER 2 20261202 20000001
        night 20261202
        code g0002 RESEARCHER DAY-4 E015; code g0002 RESEARCHER DAY-5 ''
        rm inbox/RESEARCHER.txn
        night 20261202
        echo 'D|DAY-6|XFR|20000001|20000002| |0.01|0|NONE|LIMIT USED UP' | send RESEARCHER 3 20261202 20000001
        night 20261202
        code g0004 RESEARCHER DAY-6 E015
        echo 'D|DAY-7|XFR|20000001|20000002| |290.00|0|NONE|NEXT DATE' | send RESEARCHER 4 20261203 20000001
        night 20261203
        code g0005 RESEARCHER DAY-7 ''
        echo "PASS: several closes for one date share one daily limit"
    )
    (
        # 64 open holds and 64 waiting approvals for each agent
        bank s
        { for i in $(seq 1 65); do echo "D|H$i|HLD|20000001|20000002| |0.01|20270101|NONE|HOLD"; done; } | send RESEARCHER 1 20261202 20000001
        { for i in $(seq 1 65); do echo "D|O$i|HLD|12000000|20000002| |0.01|20270101|NONE|HOLD"; done; } | send OPERATOR 1 20261202 12000000
        echo 'D|MINE|HLD|20000002|20000003| |0.01|20270101|NONE|ANOTHER AGENT' | send CODER 1 20261202 20000002
        night 20261202
        code g0001 RESEARCHER H64 ''; code g0001 RESEARCHER H65 E021; code g0001 OPERATOR O65 ''; code g0001 CODER MINE ''
        # One released, one free place
        rm inbox/CODER.txn
        echo 'D|H1|REL|20000001|20000002| |0.01|0|NONE|RELEASE' | send OPERATOR 2 20261203 12000000
        printf '%s\n' 'D|H66|HLD|20000001|20000002| |0.01|20270101|NONE|FITS' 'D|H67|HLD|20000001|20000002| |0.01|20270101|NONE|DOES NOT' | send RESEARCHER 2 20261203 20000001
        night 20261203
        code g0002 RESEARCHER H66 ''; code g0002 RESEARCHER H67 E021
        for i in 1 2 3; do echo "D|DAY-$i|LIM|20000001|20000001| |0.00|0|DAY|NO DAILY LIMIT"; done | send OPERATOR 3 20261204 12000000
        { for i in $(seq 1 65); do echo "D|P$i|XFR|20000001|20000002| |300.01|0|NONE|WAITS"; done; } | send RESEARCHER 3 20261204 20000001
        night 20261204
        code g0003 RESEARCHER P64 H001; code g0003 RESEARCHER P65 E021
        echo "PASS: 64 holds and 64 approvals for each agent, and no share for the operator's holds"
    )
    (
        # Files of the newest generation that were changed since the last close
        bank o
        printf '%s\n' 'D|ESC-1|HLD|20000001|20000002| |10.00|20270101|NONE|HOLD' 'D|BIG-1|XFR|20000001|20000002| |350.00|0|NONE|WAITS' | send RESEARCHER 1 20261202 20000001
        night 20261202; night 20261203
        rm inbox/*.txn
        for f in holds pending replay journal rejects manifest; do
            rm -rf ../d; cp -r . ../d; cd ../d
            if [ "$f" = manifest ]; then rm master/manifest.g0002; else echo "x" >> "master/$f.g0002"; fi
            refused 2 "g0002 does not match its manifest" "$ROOT_DIR/bin/ledgerbol-batch" 20261204
            refused 2 "g0002 does not match its manifest" "$ROOT_DIR/bin/ledgerbol-close" 20261204
            cd ../o
        done
        echo "PASS: neither close starts from holds, approvals, file numbers or a journal that were changed"

        # The lock belongs to the process. Another program holds it for a moment here.
        cp master/control.dat held
        for a in "ledgerbol-batch 20261204" "ledgerbol-close 20261204" "ledgerbol-recover --writer-stopped"; do
            refused 3 "another program is writing to this ledger" python3 -c '
import fcntl, subprocess, sys
f = open("master/writer.lock", "a")
fcntl.lockf(f, fcntl.LOCK_EX)
sys.exit(subprocess.run(sys.argv[1:]).returncode)' "$ROOT_DIR/bin/"$a
        done
        cmp -s held master/control.dat
        # Eight closes at the same instant: each one closes a night or is refused
        for i in 1 2 3 4 5 6 7 8; do { "$ROOT_DIR/bin/ledgerbol-batch" 20261204 > "log$i" 2>&1 && echo 0 || echo "$?"; } > "rc$i" & done
        wait
        i="$(cat rc? | grep -c '^0$' || true)"
        [ "$i" -ge 1 ] && [ "$((i + $(cat rc? | grep -c '^3$' || true)))" -eq 8 ] || { echo "FAIL: exits of eight closes: $(cat rc? | tr '\n' ' ')"; cat log?; exit 1; }
        [ "$(cut -c1-4 master/control.dat)" = "$(printf '%04d' "$((2 + i))")" ] || { echo "FAIL: $i closes succeeded from g0002, control says $(cut -c1-4 master/control.dat)"; exit 1; }
        "$ROOT_DIR/bin/ledgerbol-verify" >/dev/null || { echo "FAIL: verify after closes at the same instant"; exit 1; }
        night 20261205
        echo "PASS: one writer at a time, and the lock goes with the process"
    )
    rm -rf "$work"
}

# Published vectors, one part per case so that they run side by side
run_lms_vectors() {
    local parts
    parts="$(mktemp -d /tmp/ledgerbol-lms.XXXXXX)"
    cat test/data/lms/*.dat | grep -v '^\*>' | awk -v d="$parts" '/^CASE/{n++} {print > sprintf("%s/%02d", d, n)}'
    [ "$(ls "$parts" | wc -l)" -eq 21 ] || { echo "FAIL: expected 21 LMS vector cases"; return 1; }
    ls "$parts"/* | nice -n 10 xargs -P "$(( (BUILD_JOBS + 1) / 2 ))" -n 1 bin/test-lms || { echo "FAIL: LMS vectors"; return 1; }
    rm -rf "$parts"
    echo "PASS: 4 RFC 8554 and 17 NIST ACVP cases of standard LMS"
}

run_lms_tests() {
    echo "=== Running standard LMS keys, leaf state and envelopes (#17) ==="
    local work PQ i n rc root pid
    work="$(mktemp -d /tmp/ledgerbol-lmskeys.XXXXXX)"
    PQ="$ROOT_DIR/bin/ledgerbol-pq"
    # Usage: sign <seed> <state> <signer> <txn> <sig> [APPEND]
    sign() { "$PQ" SIGN-SAFE "$1" "$2" 05 "$3" LEDGERBOL-SYNTHETIC-V3 INBOX-BATCH 20261231 "$4" "$5" ${6:-}; }
    # Usage: refused <expected exit code> <command...>
    refused() { local want=$1 got=0; shift; "$@" >/dev/null 2>&1 || got=$?; [ "$got" -eq "$want" ] || { echo "FAIL: exit $got, expected $want: $*"; exit 1; }; }
    leaf_of() { grep '^SIG-HDR|' "$1" | cut -d'|' -f4; }
    # A second verifier, written from RFC 8554 with hashlib only. It reads nothing
    # but the envelope, the file and the registered value.
    cat > "$work/lms.py" <<'PYEOF'
import hashlib, sys
H = lambda *a: hashlib.sha256(b"".join(a)).digest()
u = lambda v, n: v.to_bytes(n, "big")
value, txn, env = sys.argv[1], open(sys.argv[2], "rb").read(), open(sys.argv[3]).read().splitlines()
get = lambda tag: [l[len(tag):] for l in env if l.startswith(tag)]
meta = get("SIG-META|")[0]
msg = "|".join(["PQ-V2", meta[:24], meta[25:41], meta[64:72], hashlib.sha256(txn).hexdigest(),
                hashlib.sha512(txn).hexdigest(), hashlib.sha3_512(txn).hexdigest()]).encode()
pubhex = get("SIG-PUB|")[0]
assert hashlib.sha256(b"LMS-PUB|" + pubhex.encode()).hexdigest() == value, "commitment"
pub, sig = bytes.fromhex(pubhex), bytes.fromhex("".join(get("SIG-LMS|")))
h = {5: 5, 6: 10}[int.from_bytes(pub[:4], "big")]
assert pub[4:8] == sig[4:8] == u(3, 4) and len(sig) == 12 + 32 * (68 + h)
I, root, q = pub[8:24], pub[24:], int.from_bytes(sig[:4], "big")
Q = H(I, u(q, 4), b"\x81\x81", sig[8:40], msg)
d = [x for b in Q for x in (b >> 4, b & 15)]
c = sum(15 - x for x in d) << 4
d += [c >> 12, c >> 8 & 15, c >> 4 & 15]
ends = b""
for i, a in enumerate(d):
    y = sig[40 + 32 * i:72 + 32 * i]
    for j in range(a, 15):
        y = H(I, u(q, 4), u(i, 2), u(j, 1), y)
    ends += y
at = 40 + 32 * 67
assert sig[at:at + 4] == pub[:4]
r = 2 ** h + q
node = H(I, u(r, 4), b"\x82\x82", H(I, u(q, 4), b"\x80\x80", ends))
for k in range(h):
    side = sig[at + 4 + 32 * k:at + 36 + 32 * k]
    node = H(I, u(r // 2, 4), b"\x83\x83", *((side, node) if r & 1 else (node, side)))
    r //= 2
assert node == root, "signature"
PYEOF
    (
        cd "$work"
        echo "the seed of agent one, for this test only" > s1; echo "the seed of agent two, for this test only" > s2
        echo "first file" > a.txn; echo "second file" > b.txn
        "$PQ" KEYGEN-SAFE s1 k1 05 p1 > out.txt
        grep -q 'algorithm=LMS-SHA256-M32-H5-W4' out.txt || { echo "FAIL: new keys are not standard LMS"; exit 1; }
        root="$(head -1 p1 | cut -d'|' -f3)"
        sign s1 k1 AGENT a.txn a.sig >/dev/null; sign s1 k1 AGENT b.txn b.sig >/dev/null
        for i in a b; do
            "$PQ" VERIFY "$root" "$i.txn" "$i.sig" >/dev/null
            python3 -I lms.py "$root" "$i.txn" "$i.sig" || { echo "FAIL: the second verifier refuses $i.sig"; exit 1; }
        done
        refused 1 "$PQ" VERIFY "$root" b.txn a.sig
        refused 1 python3 -I lms.py "$root" b.txn a.sig
        # A valid signature with a key that is not the registered one
        "$PQ" KEYGEN-SAFE s2 kother 05 pother >/dev/null
        sign s2 kother AGENT a.txn other.sig >/dev/null
        "$PQ" VERIFY "$(head -1 pother | cut -d'|' -f3)" a.txn other.sig >/dev/null
        refused 1 "$PQ" VERIFY "$root" a.txn other.sig
        echo "PASS: a verifier written from RFC 8554 accepts the signatures"

        # Each changed envelope must fail
        n=0
        while read -r i; do
            sed "$i" a.sig > bad.sig
            ! cmp -s a.sig bad.sig || { echo "FAIL: '$i' changes nothing"; exit 1; }
            refused 1 "$PQ" VERIFY "$root" a.txn bad.sig
            n=$((n + 1))
        done <<'IN'
s/LMS-SHA256-M32-H5-W4 /LMS-SHA256-M32-H5-W8 /
s/LMS-SHA256-M32-H5-W4 /L-LMS-SHA256-RESEARCH/
s/LMS-SHA256-M32-H5-W4 /LMS-SHA256-M32-H10-W4/;s/|05|0000|/|10|0000|/
s/|05|0000|/|05|0001|/
s/|05|0000|/|05|0032|/
s/|20261231$/|20261230/
s/INBOX-BATCH/INBOX-OTHER/
/^SIG-VER/d
/^SIG-PUB/d
s/^SIG-PUB|00000005/SIG-PUB|00000006/
s/^\(SIG-PUB|.\{40\}\)./\1x/
0,/^SIG-LMS/{/^SIG-LMS/d}
/^SIG-END/i SIG-LMS|00
/^SIG-END/i SIG-LMS|0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
0,/^SIG-LMS|0/s/^SIG-LMS|0/SIG-LMS|1/
0,/^SIG-LMS|0/s/^SIG-LMS|0/SIG-LMS|X/
0,/^SIG-LMS|00/s/^SIG-LMS|00/SIG-LMS|0X/
s/^\(SIG-LMS|.*\)a/\1A/
IN
        echo "PASS: $n changed envelopes are refused"

        # The leaf state
        refused 3 "$PQ" KEYGEN-SAFE s1 k1 05 p1
        refused 1 "$PQ" KEYGEN-SAFE s1 k9 04 p9
        refused 3 sign s2 k1 AGENT a.txn x.sig
        [ ! -e x.sig ] || { echo "FAIL: signature with the wrong seed"; exit 1; }
        sed -i '1s/^./0/;2s/^./f/' k1.leaves
        sign s1 k1 AGENT a.txn c.sig >/dev/null
        "$PQ" VERIFY "$root" a.txn c.sig >/dev/null || { echo "FAIL: damaged leaf values reached a signature"; exit 1; }
        printf 'PQ-STATE-V2|NEXT-LEAF|00' >> k1
        rm k1.leaves
        sign s1 k1 AGENT a.txn d.sig >/dev/null
        sign s1 k1 AGENT a.txn e.sig >/dev/null
        [ "$(for i in a b c d e; do leaf_of $i.sig; done | tr '\n' ' ')" = "0000 0001 0002 0004 0005 " ] \
            || { echo "FAIL: leaves after a cut line"; for i in a b c d e; do leaf_of $i.sig; done; exit 1; }
        refused 4 sign s1 k1 AGENT a.txn /dev/full
        sign s1 k1 AGENT a.txn f.sig >/dev/null
        [ "$(leaf_of f.sig)" = "0007" ] || { echo "FAIL: a leaf was used again after a full disk"; exit 1; }
        cp k1 k-bad; sed -i '1s/STATE/STALE/' k-bad
        refused 3 sign s1 k-bad AGENT a.txn x.sig
        : > k-empty
        refused 3 sign s1 k-empty AGENT a.txn x.sig
        refused 3 "$PQ" KEYGEN-SAFE s1 k-empty 05 p9
        echo "PASS: wrong seed, second key generation, damaged state and a full disk"

        # Signers at the same time: each gets its own leaf or is refused
        for i in 1 2 3 4 5 6; do sign s1 k1 AGENT a.txn "par$i.sig" >/dev/null 2>&1 & done
        wait
        [ "$(cat par*.sig | grep -c '^SIG-HDR')" -ge 1 ] && [ -z "$(grep -h '^SIG-HDR|' par*.sig | cut -d'|' -f4 | sort | uniq -d)" ] \
            || { echo "FAIL: two signers used one leaf"; exit 1; }

        # The same with other names for the state file, which the lock does not see
        ln -s k1 k1-soft; ln k1 k1-hard
        n=0
        for i in 1 2 3 4 5 6; do
            for d in k1 k1-soft k1-hard; do sign s1 $d AGENT a.txn "link$i-$d.sig" >/dev/null 2>&1 & done
            wait
        done
        [ "$(cat link*.sig | grep -c '^SIG-HDR')" -ge 1 ] && [ -z "$(cat par*.sig link*.sig | grep '^SIG-HDR|' | cut -d'|' -f4 | sort | uniq -d)" ] \
            || { echo "FAIL: two signers used one leaf through a link"; exit 1; }
        # Without luck: a second line with the same number is added while the first signer waits for its sync
        "$PQ" KEYGEN-SAFE s2 kd 05 pd >/dev/null
        cat > rival.sh <<'IN'
until grep -q 'NEXT-LEAF|0001' kd; do :; done
line="$(grep 'NEXT-LEAF|0001' kd)"; printf '%s\n' "$line" >> kd
IN
        bash rival.sh & pid=$!
        refused 4 strace -f -o /dev/null -e trace=fdatasync -e inject=fdatasync:delay_enter=2000000 \
            "$PQ" SIGN-SAFE s2 kd 05 AGENT L P 20261231 a.txn dup.sig
        wait "$pid"
        [ ! -e dup.sig ] || { echo "FAIL: a signature with a leaf that another signer took"; exit 1; }
        sign s2 kd AGENT a.txn dup.sig >/dev/null
        [ "$(leaf_of dup.sig)" = "0001" ] || { echo "FAIL: leaf $(leaf_of dup.sig) after a tie"; exit 1; }

        # Paths that would cost a file, or that do not fit
        for i in s1 k1 k1.leaves a.txn; do
            cp "$i" keep; refused 1 sign s1 k1 AGENT a.txn "$i"; cmp keep "$i"
            refused 1 "$PQ" KEYGEN-SAFE s2 knew 05 "$i"; cmp keep "$i"
        done
        [ ! -e knew ] || { echo "FAIL: a key was made without its public file"; exit 1; }
        # Both paths name one new file
        refused 4 "$PQ" KEYGEN-SAFE s2 ksame 05 ./ksame
        rm ksame; "$PQ" KEYGEN-SAFE s2 ksame 05 psame >/dev/null
        # A pipe is written, not read first
        timeout 20 "$PQ" SIGN-SAFE s2 ksame 05 AGENT L P 20261231 a.txn /dev/stdout | grep '^SIG-END' >/dev/null || { echo "FAIL: no signature through a pipe"; exit 1; }
        d="$(printf 'x%.0s' $(seq 1 235))"
        cp a.txn "$d"
        sign s1 k1 AGENT "$d" long.sig >/dev/null; "$PQ" VERIFY "$root" a.txn long.sig >/dev/null
        refused 1 sign s1 k1 AGENT "./././././$d" long2.sig
        refused 1 "$PQ" VERIFY "$root" "./././././$d" long.sig
        cp a.txn "a file.txn"
        "$PQ" SIGN-SAFE s1 k1 05 AGENT L P 20261231 "a file.txn" "a sig.sig" >/dev/null
        "$PQ" VERIFY "$root" "a file.txn" "a sig.sig" >/dev/null
        refused 1 "$PQ" SIGN-SAFE s1 k1 05 AGENT-LONG-NAME L P 20261231 a.txn x.sig
        sed '/^SIG-END/d' a.sig > bad.sig; refused 1 "$PQ" VERIFY "$root" a.txn bad.sig
        echo "PASS: one leaf for each signature through links, and paths that would destroy a file"

        # A state file from before v5.3.0
        "$PQ" KEYGEN-SAFE s2 k2 02 p2 L-LMS >/dev/null
        printf 'PQ-STATE-V1|NEXT-LEAF|0002|HEIGHT|02|ROOT|%s\n' "$(cut -d'|' -f3 p2)" > k2
        for i in 0002 0003; do
            "$PQ" SIGN-SAFE s2 k2 02 AGENT L P 20261231 a.txn old.sig >/dev/null
            [ "$(leaf_of old.sig)" = "$i" ] || { echo "FAIL: old state file, leaf $(leaf_of old.sig)"; exit 1; }
            "$PQ" VERIFY "$(cut -d'|' -f3 p2)" a.txn old.sig >/dev/null
        done
        ! grep -q 'PQ-STATE-V1' k2 || { echo "FAIL: v5.2.0 could still sign with this state file"; exit 1; }
        refused 3 "$PQ" SIGN-SAFE s2 k2 02 AGENT L P 20261231 a.txn old.sig
        # The oldest ones have no ROOT. A line that a crash cut off must not name the key.
        for i in 30 43 60 105 120; do
            printf 'PQ-STATE-V1|NEXT-LEAF|0000|HEIGHT|02\n' > kr
            printf 'PQ-STATE-V2|NEXT-LEAF|0001|HEIGHT|02|ROOT|%s|L-LMS-SHA256-RESEARCH|END' "$(cut -d'|' -f3 p2)" | head -c "$i" >> kr
            for d in 1 2; do "$PQ" SIGN-SAFE s2 kr 02 AGENT L P 20261231 a.txn "old$d.sig" >/dev/null || { echo "FAIL: a line cut at $i disables an old key"; exit 1; }; done
            [ "$(leaf_of old1.sig)" -lt "$(leaf_of old2.sig)" ] || { echo "FAIL: leaves of a key without ROOT"; exit 1; }
        done
        echo "PASS: signers at the same time, and a state file of version 1"

        # The state is synced before the signature file is opened
        strace -f -o trace.txt -e trace=openat,fsync,fdatasync "$PQ" SIGN-SAFE s1 k1 05 AGENT L P 20261231 a.txn sync.sig >/dev/null
        awk '/sync\(/ {s=1} /sync\.sig/ {exit !s} END {if (!s) exit 1}' trace.txt || { echo "FAIL: a signature is released before its leaf is synced"; exit 1; }
        # Stop the signer at every call that changes a file, then sign again. strace counts
        # each system call by itself, so each has its own loop. The same for an old state file.
        "$PQ" KEYGEN-SAFE s2 kv 03 pv L-LMS >/dev/null
        printf 'PQ-STATE-V1|NEXT-LEAF|0002|HEIGHT|03|ROOT|%s\n' "$(cut -d'|' -f3 pv)" > kv
        # Usage: stops <seed> <state> <height> <value> <least number of stops>
        stops() {
            local call i n=0 all=""
            for call in write fdatasync fsync ftruncate openat fcntl; do
                for i in $(seq 1 90); do
                    rm -f crash.sig next.sig; cp "$2" k3; [ ! -e "$2.leaves" ] || cp "$2.leaves" k3.leaves
                    strace -f -o /dev/null -P k3 -P k3.lock -P k3.leaves -P crash.sig -e trace=$call -e "inject=$call:signal=KILL:when=$i" \
                        "$PQ" SIGN-SAFE "$1" k3 "$3" AGENT L P 20261231 a.txn crash.sig >/dev/null 2>&1 && break || true
                    n=$((n + 1))
                    "$PQ" SIGN-SAFE "$1" k3 "$3" AGENT L P 20261231 b.txn next.sig >/dev/null || { echo "FAIL: no signature after a stop at $call $i"; exit 1; }
                    "$PQ" VERIFY "$4" b.txn next.sig >/dev/null
                    if grep -q '^SIG-\(LMS\|WOT\)' crash.sig 2>/dev/null && [ "$(leaf_of crash.sig)" = "$(leaf_of next.sig)" ]; then
                        echo "FAIL: leaf $(leaf_of next.sig) used twice after a stop at $call $i"; exit 1
                    fi
                done
                [ "$i" -lt 90 ] || { echo "FAIL: $call never ran out"; exit 1; }
                all="$all $call=$((i - 1))"
            done
            [ "$n" -ge "$5" ] && [[ "$all" != *"fdatasync=0"* ]] || { echo "FAIL: only $n stops ($all)"; exit 1; }
            echo "PASS: signer stopped $n times ($2:$all), and no leaf was used twice"
        }
        mkdir new old; cp s1 k1 k1.leaves a.txn b.txn new/; cp s2 kv a.txn b.txn old/
        ( cd new; stops s1 k1 05 "$root" 20 ) 2>/dev/null & pid=$!
        ( cd old; stops s2 kv 03 "$(cut -d'|' -f3 ../pv)" 20 ) 2>/dev/null
        wait "$pid"
        # The disk is full from the first write on: refused, and the old state still counts
        cp kv k3
        refused 4 strace -f -o /dev/null -P k3 -e trace=write -e inject=write:error=ENOSPC:when=1+ "$PQ" SIGN-SAFE s2 k3 03 AGENT L P 20261231 a.txn full.sig
        "$PQ" SIGN-SAFE s2 k3 03 AGENT L P 20261231 a.txn full.sig >/dev/null
        [ "$(leaf_of full.sig)" -ge 2 ] || { echo "FAIL: a full disk set an old state file back"; exit 1; }
    )
    (
        # A ledger with both schemes: agent on L-LMS rotates to a standard key
        mkdir -p "$work/l/inbox" "$work/l/master" "$work/l/schedules" "$work/l/reports/advice"; cd "$work/l"
        night() { "$ROOT_DIR/bin/ledgerbol-batch" "$1" > night.log 2>&1 || { echo "FAIL: close $1"; tail -5 night.log; exit 1; }; }
        send() {
            { echo "H|$1|$2|$3|$4"; cat; } > drop.pipe
            "$ROOT_DIR/bin/ledgerbol-inbox" BUILD drop.pipe "inbox/$1.txn" >/dev/null
        }
        "$ROOT_DIR/bin/ledgerbol-init" 20261201 >/dev/null
        for i in o n a b; do echo "the seed of key $i, for this test only" > s$i; done
        "$PQ" KEYGEN-SAFE so ko 01 po L-LMS >/dev/null
        "$PQ" KEYGEN-SAFE sn kn 05 pn >/dev/null
        "$PQ" KEYGEN-SAFE sa ka 05 pa >/dev/null
        "$PQ" KEYGEN-SAFE sb kb 01 pb L-LMS >/dev/null
        printf '%-12s|01|%s\n' RESEARCHER "$(cut -d'|' -f3 po)" > schedules/pq-keys.dat
        send RESEARCHER 1 20261202 20000001 <<IN
D|OLD-1|XFR|20000001|20000002| |5.00|0|NONE|SIGNED WITH L-LMS
D|ROT-1|ROT|20000001|20000001| |0.00|5|NONE|$(head -1 pn | cut -d'|' -f3)
IN
        "$PQ" SIGN-SAFE so ko 01 RESEARCHER LEDGERBOL-SYNTHETIC-V3 INBOX-BATCH 20261231 inbox/RESEARCHER.txn inbox/RESEARCHER.sig >/dev/null
        night 20261202
        grep -q OLD-1 master/journal.g0001 || { echo "FAIL: L-LMS file refused"; cat master/rejects.g0001; exit 1; }
        send RESEARCHER 1 20261203 20000001 <<'IN'
D|STD-1|XFR|20000001|20000002| |6.00|0|NONE|SIGNED WITH STANDARD LMS
IN
        sign sn kn RESEARCHER inbox/RESEARCHER.txn good.sig >/dev/null
        # Refused: old key, one digit changed, another algorithm name, unknown name, another leaf,
        # and a valid signature with the standard key of somebody else
        "$PQ" SIGN-SAFE so ko 01 RESEARCHER LEDGERBOL-SYNTHETIC-V3 INBOX-BATCH 20261231 inbox/RESEARCHER.txn bad1.sig >/dev/null
        sed '0,/^SIG-LMS|0/s/^\(SIG-LMS|.\{90\}\)./\1x/' good.sig > bad2.sig
        sed 's/LMS-SHA256-M32-H5-W4 /L-LMS-SHA256-RESEARCH/' good.sig > bad3.sig
        sed 's/LMS-SHA256-M32-H5-W4 /LMS-SHA512-M32-H5-W4 /' good.sig > bad4.sig
        sign sn kn RESEARCHER inbox/RESEARCHER.txn bad5.sig >/dev/null
        sign sa ka RESEARCHER inbox/RESEARCHER.txn bad6.sig >/dev/null
        sed '/^SIG-END/d' good.sig > bad7.sig
        for i in 1 2 3 4 5 6 7; do
            cp "bad$i.sig" inbox/RESEARCHER.sig
            night 20261203
            grep -q 'RESEARCHER .*E040' "master/rejects.g000$((i + 1))" || { echo "FAIL: bad$i.sig got no E040"; cat "master/rejects.g000$((i + 1))"; exit 1; }
            ! grep -q STD-1 "master/journal.g000$((i + 1))" || { echo "FAIL: bad$i.sig posted"; exit 1; }
        done
        cp good.sig inbox/RESEARCHER.sig
        # Quorum of two: one operator with each scheme
        printf 'Q-HDR|02|02\nQ-KEY|%-12s|05|%s\nQ-KEY|%-12s|01|%s\n' OP-ALICE "$(head -1 pa | cut -d'|' -f3)" OP-BOB "$(cut -d'|' -f3 pb)" > schedules/quorum.dat
        send OPERATOR 1 20261204 12000000 <<'IN'
D|FRZ-1|FRZ|20000003|20000003| |0.00|0|NONE|BOTH OPERATORS
IN
        sign sa ka OP-ALICE inbox/OPERATOR.txn inbox/OPERATOR.sig >/dev/null
        night 20261204
        grep -q STD-1 master/journal.g0009 || { echo "FAIL: standard signature refused"; cat master/rejects.g0009; exit 1; }
        grep -q 'OPERATOR .*E041' master/rejects.g0009 || { echo "FAIL: one of two signatures was enough"; cat master/rejects.g0009; exit 1; }
        "$PQ" SIGN-SAFE sb kb 01 OP-BOB LEDGERBOL-SYNTHETIC-V3 INBOX-BATCH 20261231 inbox/OPERATOR.txn inbox/OPERATOR.sig APPEND >/dev/null
        night 20261204
        ! grep -q 'OPERATOR .*E04' master/rejects.g0010 || { echo "FAIL: quorum with both schemes refused"; cat master/rejects.g0010; exit 1; }
        "$ROOT_DIR/bin/ledgerbol-verify" | grep 'VERIFY RESULT: PASS' >/dev/null || { echo "FAIL: verify"; exit 1; }
        echo "PASS: rotation from L-LMS to a standard key, forged envelopes, and a quorum with both schemes"
    )
    rm -rf "$work"
}

run_hostile_inbox_tests() {
    echo "=== Running hostile inbox files: one agent cannot stop the close (#19) ==="
    local work d rc n
    work="$(mktemp -d /tmp/ledgerbol-hostile.XXXXXX)"
    mkdir -p "$work/base/inbox" "$work/base/master" "$work/base/schedules" "$work/base/reports/advice"
    (
        cd "$work/base"
        "$ROOT_DIR/bin/ledgerbol-init" 20261201 >/dev/null
        printf 'H|RESEARCHER|1|20261202|20000001\nD|HOST-1|XFR|20000001|20000002| |1.00|0|NONE|MEMO@TEXT\n' > ../bad.pipe
        printf 'H|CODER|1|20261202|20000002\nD|GOOD-1|XFR|20000002|20000001| |2.00|0|NONE|HONEST\n' > ../good.pipe
        "$ROOT_DIR/bin/ledgerbol-inbox" BUILD ../bad.pipe inbox/RESEARCHER.txn >/dev/null
        "$ROOT_DIR/bin/ledgerbol-inbox" BUILD ../good.pipe inbox/CODER.txn >/dev/null
    )
    for d in return tab nul escape endless blank blank-approval plain; do
        cp -r "$work/base" "$work/$d"
        case "$d" in
            return)  printf '\r' >> "$work/$d/inbox/RESEARCHER.txn" ;;
            tab)     sed -i 's/MEMO@/MEMO\t/' "$work/$d/inbox/RESEARCHER.txn" ;;
            nul)     sed -i 's/MEMO@/MEMO\x00/' "$work/$d/inbox/RESEARCHER.txn" ;;
            escape)  sed -i 's/MEMO@/MEMO\x1b/' "$work/$d/inbox/RESEARCHER.txn" ;;
            blank|blank-approval)
                if [ "$d" = blank ]; then n="HLD|20000001|20000002| |5.00|20261231"; else n="XFR|20000001|20000002| |350.00|0"; fi
                printf 'H|RESEARCHER|1|20261202|20000001\nD| |%s|NONE|MEMO\n' "$n" > "$work/blank.pipe"
                (cd "$work/$d" && "$ROOT_DIR/bin/ledgerbol-inbox" BUILD ../blank.pipe inbox/RESEARCHER.txn >/dev/null) ;;
            endless) yes X | head -5000 >> "$work/$d/inbox/RESEARCHER.txn" || true ;;
        esac
        rc=0; (cd "$work/$d" && timeout 30 "$ROOT_DIR/bin/ledgerbol-batch" 20261202 >../out.log 2>&1) || rc=$?
        [ "$rc" -eq 0 ] || { echo "FAIL: hostile file ($d) stopped the close (rc=$rc)"; tail -5 "$work/out.log"; exit 1; }
        grep -q 'GOOD-1' "$work/$d/master/journal.g0001" || { echo "FAIL: ($d) the honest agent was not posted"; exit 1; }
        n="$(grep -c 'E008' "$work/$d/master/rejects.g0001" || true)"
        if [ "$d" = plain ]; then
            [ "$n" -eq 0 ] && grep -q 'HOST-1' "$work/$d/master/journal.g0001" || { echo "FAIL: the unchanged file was refused"; exit 1; }
        else
            [ "$n" -eq 1 ] && [ "$(wc -l < "$work/$d/master/rejects.g0001")" -eq 1 ] && ! grep -q 'HOST-1' "$work/$d/master/journal.g0001" \
                || { echo "FAIL: ($d) expected one E008 row and no posting"; cat "$work/$d/master/rejects.g0001"; exit 1; }
        fi
        (cd "$work/$d" && timeout 30 "$ROOT_DIR/bin/ledgerbol-verify" >/dev/null) || { echo "FAIL: ($d) verify failed"; exit 1; }
    done
    echo "PASS: control characters, a blank reference, a trailing carriage return and an endless file each give one E008 row"

    # The same file again, now grown to 1 TB (sparse, about 4 KB on disk)
    truncate -s 1T "$work/plain/inbox/RESEARCHER.txn"
    rc=0; (cd "$work/plain" && timeout 20 "$ROOT_DIR/bin/ledgerbol-batch" 20261203 >../out.log 2>&1) || rc=$?
    [ "$rc" -eq 0 ] && grep -q 'E008' "$work/plain/master/rejects.g0002" && grep -q 'E003' "$work/plain/master/rejects.g0002" \
        || { echo "FAIL: a replayed file of 1 TB stopped the close (rc=$rc)"; tail -3 "$work/out.log"; exit 1; }
    rm "$work/plain/inbox/RESEARCHER.txn"

    # A signature file without an end does not count as signed
    cp -r "$work/base" "$work/sig"
    (
        cd "$work/sig"
        "$ROOT_DIR/bin/ledgerbol-pq" KEYGEN hostile-sig 01 ../sig.pub >/dev/null
        printf '%-12s|01|%s\n' RESEARCHER "$(cut -d'|' -f3 ../sig.pub)" > schedules/pq-keys.dat
        "$ROOT_DIR/bin/ledgerbol-pq" SIGN hostile-sig 01 0000 RESEARCHER inbox/RESEARCHER.txn ../good.sig >/dev/null
        { grep -v '^SIG-END' ../good.sig; printf '\r'; } > inbox/RESEARCHER.sig
        cp -r . ../sig-good; cp ../good.sig ../sig-good/inbox/RESEARCHER.sig
        timeout 10 "$ROOT_DIR/bin/ledgerbol-batch" 20261202 >/dev/null
        grep -q 'RESEARCHER.*E040' master/rejects.g0001 || { echo "FAIL: a signature file without an end was accepted"; exit 1; }
        ! grep -q HOST-1 master/journal.g0001 || { echo "FAIL: a payment without a proper signature was posted"; exit 1; }
        cd ../sig-good; "$ROOT_DIR/bin/ledgerbol-batch" 20261202 >/dev/null; grep -q HOST-1 master/journal.g0001
    )
    echo "PASS: a replayed file of any size and a signature file without an end are refused quickly"

    # A key or revocation that does not fit, or a schedule without an end, stops the close
    for d in keys revoked cr; do
        cp -r "$work/base" "$work/cfg"
        case "$d" in
            keys)    for n in $(seq 65); do printf 'AGENT%07d|01|%064d\n' "$n" 1; done > "$work/cfg/schedules/pq-keys.dat" ;;
            revoked) for n in $(seq 33); do printf 'REV-ROOT|%064d\n' "$n"; done > "$work/cfg/schedules/revoked.dat" ;;
            cr)      printf '# keys\n\r' > "$work/cfg/schedules/pq-keys.dat" ;;
        esac
        rc=0; (cd "$work/cfg" && timeout 20 "$ROOT_DIR/bin/ledgerbol-batch" 20261202 >../out.log 2>&1) || rc=$?
        [ "$rc" -eq 2 ] && grep -q 'BATCH FATAL' "$work/out.log" && [ ! -e "$work/cfg/master/master.g0001" ] \
            || { echo "FAIL: schedule fault ($d) was not refused (rc=$rc)"; exit 1; }
        rm -rf "$work/cfg"
    done
    echo "PASS: too many keys or revocations, or a schedule without an end, stop the close"
    # One mistake in a security schedule must stop the close, not switch the rule off
    local z; z="$(printf '%064d' 1)"
    n=0
    while IFS=' ' read -r d row; do
        cp -r "$work/base" "$work/cfg"
        printf "${row//%/%%}" > "$work/cfg/schedules/$d.dat"
        rc=0; (cd "$work/cfg" && timeout 20 "$ROOT_DIR/bin/ledgerbol-batch" 20261202 >../out.log 2>&1) || rc=$?
        [ "$rc" -eq 2 ] && grep -q "BATCH FATAL.*$d" "$work/out.log" && [ ! -e "$work/cfg/master/master.g0001" ] \
            || { echo "FAIL: $d row '$row' was not refused (rc=$rc)"; cat "$work/out.log"; exit 1; }
        rm "$work/cfg/schedules/$d.dat"
        (cd "$work/cfg" && "$ROOT_DIR/bin/ledgerbol-batch" 20261202 >/dev/null 2>&1) || { echo "FAIL: no close after the $d mistake was removed"; exit 1; }
        rm -rf "$work/cfg"; n=$((n + 1))
    done <<IN
quorum QUORUM|01|01\nQ-KEY|OP1         |01|$z\n
quorum Q-HDR|1|1\nQ-KEY|OP1         |01|$z\n
quorum Q-HDR|00|01\nQ-KEY|OP1         |01|$z\n
quorum Q-HDR|01|02\nQ-KEY|OP1         |01|$z\n
quorum Q-HDR|01|01\nQ-KEY|OP1|01|$z\n
quorum # nothing else\n
pq-policy POLICY|STRCT\n
pq-policy POLICY|STRICT\nREQUIRE-V2 |Y\n
pq-policy LEDGER-ID|\n
revoked REVOKE-AGENT|RESEARCHER\n
revoked REV-AGENT|\n
revoked REV-ROOT|ABC${z:3}\n
pq-keys RESEARCHER|01|$z\n
pq-keys RESEARCHER  |11|$z\n
pq-keys RESEARCHER  |01|${z:1}\n
quorum Q-HDR|02|02\nQ-KEY|OP1         |01|$z\nQ-KEY|OP1         |01|${z:1}2\n
quorum Q-HDR|02|02\nQ-KEY|OP1         |01|$z\nQ-KEY|OP2         |01|$z\n
quorum Q-HDR|01|01\nQ-KEY|OP1\t        |01|$z\n
revoked REV-AGENT|RESEARCHER\t\n
revoked REV-AGENT|researcher\n
revoked REV-AGENT|RESEARCHER\302\240\n
revoked REV-AGENT|RESEARCHER\177\n
quorum Q-HDR|01|01\nQ-KEY|OP1\302\240       |01|$z\n
revoked REV-AGENT|RESEARCHER$(printf '%140s' '')X\n
pq-keys RESEARCHER\t |01|$z\n
pq-keys Researcher  |01|$z\n
pq-keys RESEARCHER  |01|$z\nRESEARCHER  |01|${z:1}2\n
IN
    mkdir -p "$work/ok"; cp -r "$work/base/." "$work/ok"
    printf '# comment\n\nPOLICY|STRICT\nREQUIRE-V2|N\n' > "$work/ok/schedules/pq-policy.dat"
    # The first comment is longer than one record, and its second part looks like a row
    printf '#%126s REV-AGENT|CODER%200s\n# comment\n\nREV-AGENT|SOMEBODY\n' '' x > "$work/ok/schedules/revoked.dat"
    # A revoked operator is no agent of an account, but a known name
    printf 'REV-AGENT|OP1\n' >> "$work/ok/schedules/revoked.dat"
    printf '#%300s\nQ-HDR|01|01\nQ-KEY|OP1         |01|%s\n' x "$z" > "$work/ok/schedules/quorum.dat"
    (cd "$work/ok" && "$ROOT_DIR/bin/ledgerbol-batch" 20261202 >../out.log 2>&1) || { echo "FAIL: comments in schedules stop the close"; cat "$work/out.log"; exit 1; }
    grep -q 'BATCH NOTE: line .*4 of schedules/revoked.dat names SOMEBODY' "$work/out.log" && ! grep -q 'names \(CODER\|OP1\)' "$work/out.log" \
        || { echo "FAIL: no note about a revoked agent that nobody knows"; cat "$work/out.log"; exit 1; }
    printf 'REV-AGENT|op1\n' > "$work/ok/schedules/revoked.dat"
    rc=0; (cd "$work/ok" && "$ROOT_DIR/bin/ledgerbol-batch" 20261203 >../out.log 2>&1) || rc=$?
    [ "$rc" -eq 2 ] || { echo "FAIL: a revoked operator in lower case is ignored (rc=$rc)"; cat "$work/out.log"; exit 1; }
    rm -rf "$work/ok"
    echo "PASS: $n mistakes in quorum, policy, revocation and key files stop the close"

    # 3 x 256 refused records: every one must be on the register
    cp -r "$work/base" "$work/many"
    (
        cd "$work/many"; rm inbox/*
        for d in RESEARCHER:20000001 CODER:20000002 DESIGNER:20000003; do
            { printf 'H|%s|1|20261202|%s\n' "${d%%:*}" "${d##*:}"
              for n in $(seq 1 256); do printf 'D|M%05d|XFR|%s|20999999| |1.00|0|NONE|NOBODY\n' "$n" "${d##*:}"; done
            } > ../many.pipe
            "$ROOT_DIR/bin/ledgerbol-inbox" BUILD ../many.pipe "inbox/${d%%:*}.txn" >/dev/null
        done
        "$ROOT_DIR/bin/ledgerbol-batch" 20261202 >/dev/null
        n="$(wc -l < master/rejects.g0001)"
        [ "$n" -eq 768 ] || { echo "FAIL: 768 records refused but $n on the register"; exit 1; }
        "$ROOT_DIR/bin/ledgerbol-verify" >/dev/null
        cp master/control.dat ../before.ctl
        rc=0; "$ROOT_DIR/bin/ledgerbol-batch" 20261201 >/dev/null 2>&1 || rc=$?
        [ "$rc" -eq 2 ] && cmp master/control.dat ../before.ctl && [ ! -e master/master.g0002 ] \
            || { echo "FAIL: a close for an earlier date was not refused (rc=$rc)"; exit 1; }
        rc=0; "$ROOT_DIR/bin/ledgerbol-close" 20261201 >/dev/null 2>&1 || rc=$?
        [ "$rc" -eq 2 ] && cmp master/control.dat ../before.ctl && [ ! -e master/master.g0002 ] \
            || { echo "FAIL: a period close for an earlier date was not refused (rc=$rc)"; exit 1; }
        "$ROOT_DIR/bin/ledgerbol-batch" 20261203 >/dev/null
    )
    echo "PASS: all 768 refused records are on the register, and an earlier business date is refused"
    rm -rf "$work"
}

# Two seeds of the window experiment must give the committed figures exactly
run_window_smoke() {
    echo "=== Running a small window experiment (#15) ==="
    local out
    out="$(mktemp /tmp/ledgerbol-window.XXXXXX)"
    bash tools/window.sh 2 "$out" | tail -1
    cmp "$out" test/data/window-smoke.csv || { echo "FAIL: the window experiment gives other figures"; exit 1; }
    rm -f "$out"
}

# Closes seeded nights of valid and hostile files and compares every balance,
# hold, approval, reject and journal leg with an independent model.
# Usage: run_model_tests [seed:nights ...]
run_model_tests() {
    echo "=== Running seeded nights against the independent model (#19) ==="
    BUILD_JOBS="$BUILD_JOBS" bash tools/model.sh "$@"
}

run_cli_hardening_tests() {
    echo "=== Running the command-line tools with wrong arguments, odd input and full disks ==="
    local work
    work="$(mktemp -d /tmp/ledgerbol-cli.XXXXXX)"
    WORK="$work" ROOT="$ROOT_DIR" python3 -I - <<'PYEOF'
import csv, os, pty, re, select, shutil, struct, subprocess, sys, time
from concurrent.futures import ThreadPoolExecutor
work, root = os.environ["WORK"], os.environ["ROOT"]
bins, bad = root + "/bin/", []

def check(ok, what, seen=""):
    if not ok:
        bad.append(what)
        print(f"FAIL: {what}: {str(seen)[:400]}")

def run(cwd, *cmd, limit=None, secs=60):
    """limit: no file may grow past this many KB, which is how a full disk looks to the program"""
    name = cmd[0] if "/" in cmd[0] else bins + cmd[0]
    if limit is None: full = [name, *cmd[1:]]
    else: full = ["bash", "-c", 'trap "" XFSZ; ulimit -f "$0"; exec "$@"', str(limit), name, *cmd[1:]]
    try: r = subprocess.run(full, cwd=os.path.join(work, cwd), stdin=subprocess.DEVNULL, capture_output=True, timeout=secs)
    except subprocess.TimeoutExpired: return "timeout", "", ""
    return r.returncode, r.stdout.decode("latin-1"), r.stderr.decode("latin-1")

def path(*p): return os.path.join(work, *p)
def rd(*p):
    try: return open(path(*p), "rb").read()
    except OSError: return b""
def wr(data, *p): open(path(*p), "wb").write(data if isinstance(data, bytes) else data.encode())
def clone(new, old="base"): shutil.copytree(path(old), path(new)); return new

def send(d, agent, seq, date, acct, lines):
    wr(f"H|{agent}|{seq}|{date}|{acct}\n".encode() + b"".join(l + b"\n" for l in lines), d, "drop.pipe")
    r = run(d, "ledgerbol-inbox", "BUILD", "drop.pipe", f"inbox/{agent}.txn")
    if r[0]: sys.exit(f"FAIL: fixture {agent} {r}")
def close(d, date):
    r = run(d, "ledgerbol-batch", date)
    if r[0]: sys.exit(f"FAIL: fixture close {date} {r}")
    for f in os.listdir(path(d, "inbox")): os.remove(path(d, "inbox", f))

# 0. The quick start of the README, as written
os.mkdir(path("quick"))
mk = next((l for l in open(root + "/README.md") if l.startswith("mkdir ")), "true")
subprocess.run(["bash", "-c", mk], cwd=path("quick"))
r = run("quick", "ledgerbol-init")
check(r[0] == 0 and rd("quick", "master", "control.dat"), "the quick start of the README makes a ledger", r)
for doc in ("README.md", "docs/security.md", "docs/cli-contract.md"):
    for link in re.findall(r"\]\(([^)#:]+)[)#]", open(f"{root}/{doc}", encoding="utf-8").read()):
        check(os.path.exists(os.path.join(root, os.path.dirname(doc), link)), f"dead link in {doc}", link)

# The ledger for the rest: odd texts, a very large balance, and long lists
for d in ("inbox", "master", "schedules", "reports/advice"): os.makedirs(path("base", d))
run("base", "ledgerbol-init", "20261201")
send("base", "OPERATOR", 1, "20261202", "12000000", [b"D|BIG|XFR|51000000|20000002| |9000000000000.00|0|NONE|FUNDING"]
     + [b"D|%s%d|LIM|%d|%d| |0.00|0|%s|OFF" % (l, a, a, a, l) for a in (20000001, 20000002) for l in (b"TXN", b"DAY")])
send("base", "RESEARCHER", 1, "20261202", "20000001", [b'D|A,B"C|XFR|20000001|20000002| |1.00|0|NONE|say "hi", \xc2\x9b2J\x7f'])
close("base", "20261202")
send("base", "CODER", 1, "20261203", "20000002", [b"D|TENMILLION|XFR|20000002|20000001| |10000000|0|NONE|LARGE"])
send("base", "RESEARCHER", 2, "20261203", "20000001",
     [b"D|HOLD-%02d|HLD|20000001|20000002| |1|20261231|NONE|H" % i for i in range(10)]
     + [b"D|PEND-%02d|XFR|20000001|20000002| |300.5|0|NONE|P" % i for i in range(9)]
     + [b"D|REJ-%02d|XFR|20000001|77777777| |1.00|0|NONE|R" % i for i in range(29)] + [b"D|R\xc2\x9bEND|XFR|20000001|77777777| |1.00|0|NONE|R"])
close("base", "20261203")
r = run("base", "ledgerbol", "status")
check("VERIFIED-MANIFEST" in r[1] and " / 10 / 30 " in r[1], "the fixture holds 10 items and refuses 30", r)

# 1. BUILD takes a value as it is or refuses it
HEAD = "H|CODER|7|20261202|20000002\n"
def build(row, head=HEAD, out="t.txn"):
    wr(head + row + "\n", "base", "t.pipe")
    return run("base", "ledgerbol-inbox", "BUILD", "t.pipe", out)
def row(ref="R", code="XFR", dr="20000002", cr="20000001", flag=" ", amount="1.00", date="0", fee="NONE", memo="M"):
    return "|".join(("D", ref, code, dr, cr, flag, amount, date, fee, memo))
for a in ("1,250.00", "abc", "12 50", "12.345", "99999999999999.00", "-5.00", "1e3", ".", "1.2.3", "+4"):
    r = build(row(amount=a)); check(r[0] == 1 and "amount" in r[2] and not rd("base", "t.txn"), f"BUILD refuses the amount {a}", r)
for name, line in {"account": row(dr="200000021"), "reference": row(ref="THIRTEEN-CHAR"), "code": row(code="TRANSFER"), "fee": row(fee="STDX9"),
                   "memo": row(memo="M" * 69), "bar": row(memo="A|B"), "date": row(date="2026123"[:7] + "111"), "letters": row(cr="2000000A")}.items():
    r = build(line); check(r[0] == 1 and not rd("base", "t.txn"), f"BUILD refuses a wrong {name}", r)
for name, head in {"agent": "H|LONG-AGENT-NAME|1|20261202|1\n", "file number": "H|CODER|1234567|20261202|1\n"}.items():
    r = build(row(), head); check(r[0] == 1 and not rd("base", "t.txn"), f"BUILD refuses a wrong {name}", r)
for a, cents in {"1250": 125000, "1250.5": 125050, "0.05": 5, ".5": 50, "7.": 700, "": 0, "9999999999999.99": 999999999999999}.items():
    r = build(row(amount=a)); check(r[0] == 0 and rd("base", "t.txn").splitlines()[1][33:48] == b"%015d" % cents, f"BUILD takes the amount {a or 'empty'}", (r, rd("base", "t.txn")))
r = build("D|S|xfr|21|22||1|||"); check(r[0] == 0 and rd("base", "t.txn").splitlines()[1][13:33] == b"XFR0000002100000022 ", "BUILD takes short account numbers and empty fields", (r, rd("base", "t.txn")))
good = rd("base", "t.txn")
r = build(row(amount="abc")); check(r[0] == 1 and rd("base", "t.txn") == good, "a bad pipe file leaves the earlier inbox file alone", r)

# 2. BUILD replaces only inbox files, and notices a full disk
before = (HEAD + row() + "\n").encode(); staged = lambda: wr(before, "base", "s.pipe")
staged()
r = run("base", "ledgerbol-inbox", "BUILD", "s.pipe", "s.pipe"); check(r[0] == 4 and rd("base", "s.pipe") == before, "BUILD does not replace its input", r)
staged(); clone("eat"); ctrl = rd("base", "master/control.dat")
r = run("eat", "ledgerbol-inbox", "BUILD", "s.pipe", "master/control.dat"); check(r[0] == 4 and rd("eat", "master/control.dat") == ctrl, "BUILD does not replace a ledger file", r)
r = run("base", "ledgerbol-inbox", "BUILD", "s.pipe", "full.txn", limit=0); check(r[0] == 4 and "BUILD OK" not in r[1], "BUILD on a full disk", r)
os.mkdir(path("base", "my dir"))
r = run("base", "ledgerbol-inbox", "BUILD", "s.pipe", "my dir/CODER.txn"); check(r[0] == 0 and rd("base", "my dir/CODER.txn") and not rd("base", "my"), "BUILD takes a path with a space", r)

# 3. CHECK refuses what the close refuses
many = "\n".join(row(ref=f"N{i}") for i in range(257))
r = build(many, out="many.txn"); check(r[0] == 1 and "256" in r[2] and not rd("base", "many.txn"), "BUILD refuses 257 details", r)
r = build("\n".join(many.split("\n")[:256]), out="many.txn"); check(r[0] == 0, "BUILD takes 256 details", r)
rows = rd("base", "many.txn").splitlines()
def checked(name, lines, code):
    wr(b"".join(l + b"\n" for l in lines), "base", name)
    r = run("base", "ledgerbol-inbox", "CHECK", name); check(r[0] == (1 if code else 0) and code in r[2], f"CHECK {name} gives {code or 'PASS'}", r)
t = rows[-1]
checked("m256.txn", rows, "")
checked("m257.txn", rows[:-1] + [rows[1], b"T%06d%017d%012d" % (257, 25700, 257 * 40000003) + t[36:]], "E008")
r = build(row(), out="one.txn"); one = rd("base", "one.txn").splitlines()
checked("late.txn", one + [one[1]], "E004")
checked("inbox/WRONG.txn", one, "E002"); checked("inbox/CODER.txn", one, "")
for f in ("WRONG.txn", "CODER.txn"): os.remove(path("base", "inbox", f))

# 4. The report shows whole amounts, and only checks it has evidence for
def report(d, *a, **k): return run(d, "ledgerbol-report", *a, **k)
r = report("base", "2"); rep = rd("base", "reports/greenbar.g0002.txt").decode("latin-1")
check(r[0] == 0 and len(re.findall(r"20000002 .*-900\d{10}\.\d\d", rep)) == 2 and "9000000000060.00" in rep, "the report shows balances over 10 digits", (r, [l for l in rep.splitlines() if "20000002" in l][:2]))
check(rep.isascii() and "R??END" in rep and rep.count("  PASS") >= 7, "the report shows bytes that control a terminal as ?", [l for l in rep.splitlines() if "END" in l])
clone("nosum"); os.remove(path("nosum", "master/summary.g0002")); r = report("nosum"); rep = rd("nosum", "reports/greenbar.txt").decode("latin-1")
check(r[0] == 1 and "PASS" not in rep and "UNKNOWN" in rep and "NOT VERIFIED" in rep, "a report without a summary shows no PASS", r)
clone("forged"); m = rd("forged", "master/master.g0002"); m = bytearray(m)
m[m.index(b"20000001") + 56] ^= 0x10; wr(bytes(m), "forged", "master/master.g0002")
r = report("forged"); rep = rd("forged", "reports/greenbar.txt").decode("latin-1")
tb = [l for l in rep.splitlines() if "GENERAL LEDGER TRIAL BALANCE" in l]
check(r[0] == 1 and "NOT VERIFIED" in rep and tb and "FAIL" in tb[0], "a report on a changed master", (r, tb))
report("base", "0000"); rep = rd("base", "reports/greenbar.g0000.txt").decode("latin-1")
tip = rd("base", "master/control.dat").decode("latin-1")
check("UNKNOWN" in rep and tip[76:140] not in rep and "2026-12-03" not in rep, "the opening generation does not show the seal of a later one", rep[:700])
for a in (["foo"], ["1", "2"], [""], ["00001"], ["-1"]): r = report("base", *a); check(r[0] == 2 and "USAGE" in r[2], f"report with {a}", r)
r = report("base", "9"); check(r[0] == 4, "report on a generation that does not exist", r)

# 5. The CSV files keep every column, and no journal is left out
r = run("base", "ledgerbol-export"); check(r[0] == 0, "export", r)
raw = rd("base", "reports/journal.csv"); table = list(csv.reader(raw.decode("latin-1").splitlines()))
hit = [x for x in table if x[3] == 'A,B"C']
check(len(table) > 5 and {len(x) for x in table} == {12} and hit and hit[0][11] == 'say "hi", ??2J?', "every row of journal.csv has 12 columns", (hit, [l for l in raw.splitlines() if b"A,B" in l][:1]))
check(raw.isascii(), "journal.csv has only printable characters")
accounts = list(csv.reader(rd("base", "reports/accounts.csv").decode("latin-1").splitlines()))
check(len({len(x) for x in accounts}) == 1 and any(re.match(r"-900\d{10}\.", x[6]) for x in accounts), "accounts.csv", accounts[:2])
clone("gap"); os.remove(path("gap", "master/journal.g0001")); r = run("gap", "ledgerbol-export"); check(r[0] == 4 and "journal.g0001" in r[2], "export with a missing journal", r)
r = run("forged", "ledgerbol-export"); check(r[0] == 1 and "not verified" in r[2], "export of a changed master", r)

# 6. A file that was not written is not reported as written
for tool in ("ledgerbol-report", "ledgerbol-export"):
    d = clone("dir-" + tool); shutil.rmtree(path(d, "reports")); r = run(d, tool)
    check(r[0] == 4 and "Cannot write reports/" in r[2] and "rote" not in r[1], f"{tool} without reports/", r)
    r = run("base", tool, limit=1); check(r[0] == 4 and "Cannot write reports/" in r[2], f"{tool} on a full disk", r)
for a in ([], ["--json"]):
    r = run("base", "ledgerbol", "receipt", "--out", "full.out", *a, limit=0); check(r[0] == 4 and not r[1], f"receipt {a} on a full disk", r)
    os.remove(path("base", "full.out"))
    r = run("base", "ledgerbol", "receipt", "--out", "ok.out", *a); check(r[0] == 0 and rd("base", "ok.out"), f"receipt {a}", r); os.remove(path("base", "ok.out"))

# 7. Paths and values are used whole or refused
long = work + "/" + "p" * (192 - len(work) - 1)
os.symlink(path("base"), long); clone("other", "quick"); os.symlink(path("other"), long + "-B")
r = run("base", "ledgerbol", "status", "--workspace", long); check(r[0] == 0 and "g0002" in r[1], "a workspace of 192 characters", r)
r = run("base", "ledgerbol", "status", "--workspace", long + "-B"); check(r[0] == 2 and not r[1], "a workspace of 194 characters", r)
deep = path("base", "d" * 100); os.makedirs(deep + "/" + "e" * 100)
out = deep + "/" + "e" * 100 + "/"; out += "f" * (261 - len(out))
r = run("base", "ledgerbol", "receipt", "--out", out); check(r[0] == 2 and not os.listdir(os.path.dirname(out)), "a receipt path of 261 characters", r)
os.mkdir(path("base", "junk"))
for a in (["receipt", "--out", "--json"], ["receipt", "--out", ""], ["status", "--workspace", ""], ["status", "--workspace", "--json"], ["version", "x"], ["--version", "x"],
          ["--help", "x"], ["-h", "x"], ["lookup", "--agent", "--seq", "--seq", "1", "--ref", "X"], ["lookup", "--agent", "CODER", "--seq", "1", "--ref", "--json"]):
    r = run("base/junk", "ledgerbol", *a, *(["--workspace", ".."] if a[0] in ("receipt", "lookup") else [])); check(r[0] == 2 and r[2], f"ledgerbol {a}", r)
check(not os.listdir(path("base", "junk")), "no file was made out of an option", os.listdir(path("base", "junk")))
clone("seal"); wr(b"", "seal", "master/holds.g0001")
r = run("seal/master", "ledgerbol", "receipt", "--workspace", "..", "--out", "holds.g0001"); check(r[0] == 4 and rd("seal", "master/holds.g0001") == b"", "a receipt does not replace an empty sealed file", r)

# 8. Exit codes and messages as docs/cli-contract.md says
for tool, args, code in (("ledgerbol-inbox", [], 2), ("ledgerbol-inbox", ["BUILD", "s.pipe"], 2), ("ledgerbol-inbox", ["CHECK", "one.txn", "x"], 2), ("ledgerbol-inbox", ["CHECK", "none.txn"], 4),
                         ("ledgerbol-inbox", ["BUILD", "none.pipe", "x.txn"], 4), ("ledgerbol-export", ["x"], 2), ("ledgerbol-inquiry", ["x"], 2),
                         ("ledgerbol-lab", ["ILLIQUIDITY", "BAD-POST"], 2), ("ledgerbol-lab", ["AUDIT-SCOPE", "STRESS"], 2)):
    r = run("base", tool, *args, secs=5); check(r[0] == code and r[2] and not r[1], f"{tool} {args} exits {code}", r)
os.mkdir(path("empty"))
for tool in ("ledgerbol-report", "ledgerbol-export", "ledgerbol-inquiry"): r = run("empty", tool); check(r[0] == 4 and r[2] and not r[1], f"{tool} without a ledger exits 4", r)
for args in (["ILLIQUIDITY", "STRESS"], ["AUDIT-SCOPE"], ["LOAN-CREATION", "STRESS"]): r = run("base", "ledgerbol-lab", *args); check(r[0] == 0, f"lab {args}", r)
r = run("base", "ledgerbol", "explain", "L001"); check("capital" in r[1], "explain L001", r)
r = run("base", "ledgerbol", "help"); check(all(v in r[1] for v in ("BAD-POST", "MERCHANT-SHORT", "RESERVE-SHORT")), "help names every lab variant")
contract = open(root + "/docs/cli-contract.md", encoding="utf-8").read()
for text in ("mkdir -p inbox master schedules reports/advice", "mkdir -p preview", "ledgerbol-report 0001", "MERCHANT-SHORT", "Exit `0` whatever the evidence state"):
    check(text in contract, "docs/cli-contract.md documents", text)
r = run("forged", "ledgerbol", "status"); check(r[0] == 0 and "INVALID" in r[1], "status exits 0 and names the state", r)
shutil.copy(root + "/build.sh", path("base", "build.sh")); r = run("base", "/bin/bash", "build.sh", "tset", secs=20); check(r[0] == 2 and "tset" in r[2], "build.sh with an unknown command", r)
for a in (["window.sh", "abc"], ["window.sh", "0"], ["faults.sh", "abc"], ["ledgers.sh"]): r = run("base", "/bin/bash", f"{root}/tools/{a[0]}", *a[1:], secs=8); check(r[0] == 2 and "USAGE" in r[2], f"tools/{a}", r)
r = run("base", "/bin/bash", root + "/tools/window.sh", "1", "no/such/dir.csv", secs=8); check(r[0] == 4, "window.sh with a csv path that cannot be written", r[::2])

# 9. The screens. A VT52 is enough: move, clear, print.
class Screen:
    def __init__(s, d, limit=None):
        s.fd, sub = pty.openpty(); s.cell = [[" "] * 80 for _ in range(24)]; s.r = s.c = 0; s.rest = b""
        cmd = [bins + "ledgerbol-inquiry"] if limit is None else ["bash", "-c", 'trap "" XFSZ; ulimit -f "$0"; exec "$1"', str(limit), bins + "ledgerbol-inquiry"]
        s.p = subprocess.Popen(cmd, cwd=path(d), stdin=sub, stdout=sub, stderr=sub, close_fds=True, env={**os.environ, "TERM": "vt52", "LINES": "24", "COLUMNS": "80"})
        os.close(sub); s.draw(3)
    def draw(s, first=2):
        wait = first
        while select.select([s.fd], [], [], wait)[0]:
            try: got = os.read(s.fd, 65536)
            except OSError: break
            if not got: break
            s.feed(got); wait = 0.25
        return s.text()
    def feed(s, data):
        b = s.rest + data; i = 0; s.rest = b""
        while i < len(b):
            ch = b[i]
            if ch == 27:
                if i + 1 >= len(b) or (b[i + 1] == 89 and i + 3 >= len(b)): s.rest = b[i:]; return
                op = chr(b[i + 1]); i += 2
                if op == "Y": s.r, s.c = min(23, b[i] - 32), min(79, b[i + 1] - 32); i += 2
                elif op == "H": s.r = s.c = 0
                elif op == "A": s.r = max(0, s.r - 1)
                elif op == "B": s.r = min(23, s.r + 1)
                elif op == "C": s.c = min(79, s.c + 1)
                elif op == "D": s.c = max(0, s.c - 1)
                elif op in "JK":
                    s.cell[s.r][s.c:] = [" "] * (80 - s.c)
                    if op == "J":
                        for r in range(s.r + 1, 24): s.cell[r] = [" "] * 80
                continue
            if ch == 13: s.c = 0
            elif ch == 10: s.r = min(23, s.r + 1)
            elif ch == 8: s.c = max(0, s.c - 1)
            elif ch == 9: s.c = min(79, s.c // 8 * 8 + 8)
            elif ch >= 32:
                s.cell[s.r][min(79, s.c)] = chr(ch); s.c = min(80, s.c + 1)
            i += 1
    def text(s): return "\n".join("".join(r).rstrip() for r in s.cell)
    def key(s, k):
        if s.p.poll() is not None: return s.text()
        os.write(s.fd, k.encode() + b"\r"); return s.draw()
    def end(s):
        s.key("Q")
        try: rc = s.p.wait(5)
        except subprocess.TimeoutExpired: s.p.kill(); s.p.wait(); rc = "timeout"
        os.close(s.fd); return rc

def lists():
    s = Screen("base"); got = {"menu": s.text()}
    for k in ("A", "20000002", "E", "N", "N", "R", "N", "N", "X", "N", "N", "N", "G", "N", "V"): got[k + str(len(got))] = s.key(k)
    for _ in range(9): got["V-last"] = s.key("N")
    got["back"] = s.key("M"); got["rc"] = s.end(); return got
def receipt(limit):
    s = Screen("base" if limit is None else clone("y-full"), limit); t = s.key("Y"); return t, s.end()
def newest():
    clone("many"); j = rd("many", "master/journal.g0001"); one = next(l for l in j.splitlines(True) if b"20000001" in l[45:53])
    wr(one * 1100 + j, "many", "master/journal.g0001")
    s = Screen("many"); m = s.text(); t = s.key("20000002"); s.end(); return m, t, (len(one) and (1100 + sum(len(rd("many", f"master/journal.g000{g}").splitlines()) - (1100 if g == 1 else 0) for g in (1, 2))))
def hangup():
    s = Screen("base"); os.close(s.fd)
    try: return s.p.wait(5)
    except subprocess.TimeoutExpired: s.p.kill(); return "still running"
def no_input():
    with open(path("no-input.out"), "wb") as f:
        try: rc = subprocess.run([bins + "ledgerbol-inquiry"], cwd=path("base"), stdin=subprocess.DEVNULL, stdout=f, stderr=subprocess.PIPE, env={**os.environ, "TERM": "xterm"}, timeout=3).returncode
        except subprocess.TimeoutExpired: rc = "timeout"
    return rc, os.path.getsize(path("no-input.out"))
with ThreadPoolExecutor(4) as pool:
    jobs = [pool.submit(f, *a) for f, a in ((lists, ()), (receipt, (None,)), (receipt, (0,)), (newest, ()), (hangup, ()), (no_input, ()))]
    got, y_ok, y_full, many, hung, none = [j.result() for j in jobs]
keys = list(got.values())
menu, acct, jrn, e1, e2, e3, r1, r2, r3, x1, x2, x3, x4, g1, g2, v1 = keys[:16]
check(re.search(r"OPEN HOLDS: 000010  HITL: 000010$", menu, re.M), "the menu shows both counts whole", menu.splitlines()[8:10])
check("TB:0.00" in menu and "PAGE 1 OF" in acct and re.search(r"20000002 .*TOO LARGE", acct), "a balance that does not fit is not cut", [l for l in acct.splitlines() if "20000002" in l])
check("TOO LARGE" in jrn and "TENMILLION" not in jrn and "PAGE 1 OF 1" in jrn, "the account journal", jrn)
check("HOLD-06" in e1 and "HOLD-07" not in e1 and "HOLD-09" in e2 and "PAGE 2 OF 2" in e2 and "HOLD-09" in e3, "holds have pages, and N stops at the last one", e2)
refs = lambda t: set(re.findall(r"PEND-\d\d|TENMILLION", t))
check(len(refs(e1) | refs(e2)) == 10, "every pending item is on a page", (refs(e1), refs(e2)))
refused = lambda t: set(re.findall(r"REJ-\d\d", t))
check("PAGE 1 OF 3" in r1 and len(refused(r1 + r2 + r3)) == 29 and "REJ-28" in r3, "rejects have pages", r3)
check("PAGE 1 OF 4" in x1 and len(refused(x1 + x2 + x3 + x4)) == 29 and "REJ-28" in x4, "exceptions have pages", x4)
check(re.search(r"PAGE 1 OF \d", g1), "guardrails have pages", g1)
vs = v1 + got["V-last"]
check("10,000,000.00" in vs and re.search(r"PAYER HAS : 9,00\d,\d{3},", vs) and "AMOUNT    : 0,000,000.00" not in vs, "the approval screen shows the whole amount", vs)
check(got["rc"] == 0, "the cockpit exits cleanly", got["rc"])
check("WROTE reports/shift-receipt.g0002.txt" in y_ok[0] and b"REJ-28" in rd("base", "reports/shift-receipt.g0002.txt"), "Y names the file it wrote", y_ok[0].splitlines()[21:22])
check("NOT WRITTEN" in y_full[0], "Y on a full disk", y_full[0].splitlines()[21:22])
check("BIG" in many[1] and "NEWEST 1024" in many[1] and "PARTIAL VIEW" in many[1], "a long journal keeps its newest rows, and says so", many[1])
check(re.search(r"JOURNAL LEGS : +%d " % many[2], many[0]), "the menu counts all journal rows", (many[2], many[0].splitlines()[8:10]))
check(hung != "still running", "the cockpit ends when its terminal is gone", hung)
check(none[0] == 4 and none[1] < 100000, "the cockpit ends when there is no input", none)
if bad: sys.exit(f"{len(bad)} command-line checks failed")
print("PASS: amounts, fields and paths are taken whole or refused; report, CSV and screens show whole amounts and every row; failed writes are reported")
PYEOF
    rm -rf "$work"
}

# Every line the ledger is quoted as saying in docs/night-shift is played again
run_night_shift() {
    echo "=== Playing the Night Shift episodes on real ledgers ==="
    bash tools/night-shift.sh check
    # The check itself must notice a changed quote, a changed amount and a quote
    # with lines left out that is no longer true
    local dir ep
    dir="$(mktemp -d)"
    ep="docs/night-shift/episode-1-the-boat.md"
    sed 's/^LOAN   E013/LOAN   E014/' "$ep" > "$dir/quote.md"
    sed 's/|D|800\.00|/|D|80.00|/' "$ep" > "$dir/amount.md"
    awk '/^  Memo      : COFFEE/ { print "..."; next } /^  Payer has : 299.81/ { print "  Payer has : 299.82   after this: 159.82"; next } { print }' "$ep" > "$dir/gap.md"
    awk '/^  Memo      : COFFEE/ { print "..."; next } { print }' "$ep" > "$dir/good.md"
    for ep in quote amount gap; do
        cmp -s "$dir/$ep.md" docs/night-shift/episode-1-the-boat.md && { echo "FAIL: planted change $ep changed nothing"; exit 1; }
        if bash tools/night-shift.sh check "$dir/$ep.md" > "$dir/out" 2>&1 || ! grep -q "the ledger no longer says this" "$dir/out"; then
            echo "FAIL: the episode check missed a planted change ($ep)"; cat "$dir/out"; exit 1
        fi
    done
    bash tools/night-shift.sh check "$dir/good.md" > /dev/null || { echo "FAIL: a true quote with lines left out was refused"; exit 1; }
    rm -rf "$dir"
    echo "PASS: three planted false quotes were caught"
}

run_wave22_tests() {
    if [ ! -x bin/test-bench-oracle ] || [ ! -x bin/ledgerbol-gen ]; then
        return 0
    fi
    echo "=== Running Waves 22 & 23 (#10, #12): hot account, interrupted close, growing ledger, checkpoint (tiny, no timing gate) ==="
    bash tools/check-pair-report.sh
    python3 -B tools/check-pair-trial.py
    bash tools/bench.sh smoke
}

# What the evidence tools must refuse: weak seeds, lost leaf numbers, masters that
# readers understand in two ways, and swaps judged from files that nobody checked
run_evidence_review_tests() {
    echo "=== Running evidence review: seeds, leaf numbers, master rules, reconcile evidence ==="
    local work
    work="$(mktemp -d /tmp/ledgerbol-evidence.XXXXXX)"
    python3 - "$work" "$ROOT_DIR/bin" <<'PYEOF' || exit 1
import hashlib, json, os, shutil, subprocess, sys
os.chdir(sys.argv[1])
bins, bad = sys.argv[2], []
rd = lambda p: open(p, "rb").read()
def wr(p, b): open(p, "wb").write(b)
def run(cmd, *args, cwd="."):
    r = subprocess.run([f"{bins}/{cmd}", *args], cwd=cwd, capture_output=True, text=True, errors="replace", stdin=subprocess.DEVNULL)
    return r.returncode, r.stdout + r.stderr
def must(cmd, *args, cwd="."):
    rc, out = run(cmd, *args, cwd=cwd)
    if rc: sys.exit(f"FAIL: setup: {cmd} {args}: exit {rc}: {out}")
    return out
def check(ok, name, got=""):
    if not ok: bad.append(name); print("FAIL:", name, got)
def group(text):
    if not bad: print("PASS:", text)

# 1. Seeds. A new key needs a good one
GOOD = b"a seed of forty characters for this test"
wr("good", GOOD + b"\n"); wr("a.txn", b"a file\n")
for n, (name, seed) in enumerate({
        "empty": b"", "blank first line": b"\n" + GOOD + b"\n", "spaces": b"   \n", "no characters but CR": b"\r\n",
        "17 characters": b"the secret of MOM\n", "31 characters": b"x" * 31 + b"\n", "31 and spaces": b"  " + b"x" * 31 + b"  \n",
        "257 characters": b"x" * 257 + b"\n", "two lines": GOOD + b"\n" + GOOD + b"\n", "a line after empty ones": GOOD + b"\n\n\nmore\n",
        "a tab": GOOD + b"\tx\n", "a zero byte": GOOD + b"\0\n", "a DEL": GOOD + b"\x7f\n"}.items()):
    wr("seed", seed)
    rc, out = run("ledgerbol-pq", "KEYGEN-SAFE", "seed", f"bad{n}.key", "05", f"bad{n}.pub")
    check(rc == 1 and not os.path.exists(f"bad{n}.key") and not os.path.exists(f"bad{n}.pub"), "KEYGEN-SAFE with seed: " + name, f"rc={rc} {out}")
for n, seed in enumerate((b"x" * 32, b"x" * 256 + b"\n", GOOD + b"\r\n\n  \n")):
    wr("seed", seed)
    rc, out = run("ledgerbol-pq", "KEYGEN-SAFE", "seed", f"ok{n}.key", "05", f"ok{n}.pub"); check(rc == 0, f"good seed {n}", out)

# Keys made by v5.7.0 from weak seeds still sign, with a note. From a blank seed they do not
state = lambda root: f"PQ-STATE-V2|NEXT-LEAF|0000|HEIGHT|05|ROOT|{root}|LMS-SHA256-M32-H5-W4 |END\n".encode()
BLANK = "1927a381af03cdce4028e88e1b4dfdb7e8c122024ee51b26bae3225d10b24036"
wr("short", b"the secret of MOM\n"); wr("short.key", state("fe448ef9a2e3bb182084958a4d87bd2bd6ad32debd498207d85555ff1431bd6f"))
wr("tab", b"a\tcontrol character inside a seed line\n"); wr("tab.key", state("bd671c56547c1bd042a7056812ea964dd736b7660cadd91fd69f78c7d65c0575"))
wr("blank", b"\n"); wr("blank.key", state(BLANK))
def sign(seed, key, out="a.sig", purpose="INBOX-BATCH", signer="AGENT", file="a.txn", ledger="L"):
    return run("ledgerbol-pq", "SIGN-SAFE", seed, key, "05", signer, ledger, purpose, "20261231", file, out)
for k in ("short", "tab"):
    rc, out = sign(k, k + ".key"); check(rc == 0 and "PQ-SAFE NOTE" in out, f"a key with a weak seed ({k}) signs with a note", f"rc={rc} {out}")
was = rd("blank.key"); rc, out = sign("blank", "blank.key", "blank.sig")
check(rc == 1 and rd("blank.key") == was and not os.path.exists("blank.sig"), "SIGN-SAFE with a blank seed", f"rc={rc} {out}")

os.makedirs("bank/inbox"); [os.makedirs("bank/" + d) for d in ("master", "schedules", "reports/advice")]
must("ledgerbol-init", "20261201", cwd="bank"); must("ledgerbol-batch", "20261202", cwd="bank")
must("ledgerbol-verify", "--write-checkpoint", "../c.chk", "--write-history", "../c.hist", cwd="bank")
must("ledgerbol-pq", "KEYGEN-SAFE", "good", "op.key", "05", "op.pub")
rc, out = sign("good", "op.key", "c.sig", "CHECKPOINT", "OPERATOR", "c.chk", "BANK-A"); check(rc == 0 and "NOTE" not in out, "a good seed gives no note", out)
must("ledgerbol-witness", "INIT", "w.state", "BANK-A", rd("op.pub").decode().split("\n")[0].split("|")[2], "05")
def cosign(seed):
    os.makedirs("sigs", exist_ok=True)
    return run("ledgerbol-witness", "COSIGN", "w.state", "c.hist", "c.chk", "c.sig", seed, seed + ".key", "05", "W1", "20261231", "sigs")
rc, out = cosign("blank"); check(rc != 0 and not os.path.exists("sigs/W1.sig") and rd("blank.key") == was, "COSIGN with a blank seed", f"rc={rc} {out}")
rc, out = cosign("short"); check(rc == 0 and "PQ-SAFE NOTE" in out and os.path.exists("sigs/W1.sig"), "COSIGN with a weak seed", f"rc={rc} {out}")
group("a new key needs one line of 32 to 256 characters, old keys still sign, and a blank seed never does")

# 2. A state that lost its last number, but not the empty line before it, skips that leaf.
# A line of spaces is one more empty line, and costs one more leaf
leaf = lambda p: int([l for l in rd(p).decode().split("\n") if l.startswith("SIG-HDR|")][0].split("|")[3])
must("ledgerbol-pq", "KEYGEN-SAFE", "good", "two.key", "05", "two.pub")
for want in (0, 1):
    sign("good", "two.key"); check(leaf("a.sig") == want, f"leaf {want}", leaf("a.sig"))
whole = rd("two.key"); at = whole.rstrip(b"\n").rfind(b"\n") + 1
for name, text, want in (("whole", whole, 2), ("last line gone", whole[:at], 2), ("last line cut", whole[:at + 25], 2),
                         ("last line overwritten with spaces", whole[:at] + b" " * (len(whole) - at - 1) + b"\n", 3),
                         ("two empty lines at the end", whole + b"\n\n", 4)):
    wr("cut.key", text); rc, out = sign("good", "cut.key", "cut.sig")
    check(rc == 0 and leaf("cut.sig") == want, "state with " + name, f"rc={rc} {out}")
    rc, out = sign("good", "cut.key", "cut.sig"); check(rc == 0 and leaf("cut.sig") == want + 1, "the next leaf after a state with " + name, f"rc={rc} {out}")
group("a leaf number that was lost from the state is skipped, not used again")

# 3. Masters whose digests, seals and Merkle root all agree
KEYS = ["master", "journal", "holds", "pending", "rejects", "htlc", "merkle", "pq-keys", "replay", "summary", "rates", "fees", "standing"]
sha = lambda b: hashlib.sha256(b).hexdigest()
def newest(d): return int(rd(f"{d}/master/control.dat")[:4])
def art(d, k): return f"{d}/master/{k}.g{newest(d):04d}"
def patch(p, at, new):
    b = bytearray(rd(p)); b[at:at + len(new)] = new; wr(p, b)
def clone(src, name):
    shutil.copytree(src, name); return name
def reseal(d):
    """Recompute every unkeyed digest, as anyone able to write the files could."""
    lines = rd(art(d, "manifest")).decode().splitlines(); val = [l.rsplit("|", 1)[1] for l in lines]
    ver = val[0]; keys = KEYS if ver == "2" else KEYS[:10]; cidx = len(val) - 2
    val[5], val[6] = sha(rd(art(d, "master"))), sha(rd(art(d, "journal")))
    val[cidx] = sha("|".join([val[4], val[2], val[3], val[5], val[6]]).encode())
    patch(f"{d}/master/control.dat", 12, (val[5] + val[cidx]).encode())
    patch(art(d, "summary"), 208, (val[5] + val[6] + val[cidx]).encode())
    for i, k in enumerate(keys): val[5 + i] = sha(rd(art(d, k)))
    val[-1] = sha("|".join(["MF-V" + ver, val[1]] + val[2:-1]).encode())
    wr(art(d, "manifest"), "".join(l.rsplit("|", 1)[0] + "|" + v + "\n" for l, v in zip(lines, val)).encode())
def master(name, rows, tail=b"", cut=0, src="bank"):
    """A ledger with these rows, its account count and Merkle root made to fit."""
    d, sg = clone(src, name), lambda n: ("-" if n < 0 else "+") + f"{abs(n):015d}"
    body = b"".join(rows) + tail; wr(art(d, "master"), body[:len(body) - cut])
    patch(f"{d}/master/control.dat", 140, f"{len(rows):06d}".encode())
    nodes = []
    for r in rows:
        h = r[50:58].hex(); v = int(h[:-1]) * (-1 if h[-1] == "d" else 1)
        nodes.append((sha(f"MST-LEAF|{r[:8].decode()}|{sg(v)}|{r[49:50].decode()}|{r[8:20].decode()}".encode()), v))
    size = 2
    while size < len(nodes): size *= 2
    nodes += [(sha(f"MST-PAD|{i:04d}".encode()), 0) for i in range(len(nodes) + 1, size + 1)]
    while len(nodes) > 1:
        nodes = [(sha(f"MST-NODE2|{a[0]}|{sg(a[1])}|{b[0]}|{sg(b[1])}".encode()), a[1] + b[1]) for a, b in zip(nodes[::2], nodes[1::2])]
    patch(art(d, "merkle"), 39, nodes[0][0].encode()); reseal(d)
    return d
def verdict(d): return run("test-snap-check", d)[1].strip()
m = rd(art("bank", "master")); rows = [m[i:i + 115] for i in range(0, len(m), 115)]
nibble = lambda r, s: r[:57] + bytes([r[57] & 0xF0 | s]) + r[58:]
zero = next(i for i, r in enumerate(rows) if r[50:58] == b"\0" * 7 + b"\x0c")
plus = next(i for i, r in enumerate(rows) if r[57] & 15 == 12 and i != zero)
swap = lambda i, r: rows[:i] + [r] + rows[i + 1:]
double = nibble(rows[0][:50] + b"\0" * 8 + rows[0][58:], 12)
OK, FORM, ORDER = "VERIFIED-MANIFEST/NONE", "INVALID/MALFORMED_MASTER", "INVALID/ACCOUNTS_NOT_IN_ORDER"
for name, d, want in (("unchanged", master("m-same", rows), OK),
        ("last record cut", master("m-cut", rows, cut=55), FORM), ("one byte short", master("m-one", rows, cut=1), FORM),
        ("bytes after the last record", master("m-tail", rows, tail=b"\n"), FORM), ("no records", master("m-none", []), FORM),
        ("zero with a minus sign", master("m-zero", swap(zero, nibble(rows[zero], 13))), FORM),
        ("one account twice", master("m-twice", [double] + rows), ORDER), ("other order", master("m-order", [rows[1], rows[0]] + rows[2:]), ORDER),
        *((f"sign {s:X}", master(f"m-{s}", swap(plus, nibble(rows[plus], s))), FORM) for s in (0, 9, 10, 11, 14, 15))):
    got = verdict(d); check(got == want, "master with " + name, f"want {want} got {got}")
group("a master needs whole records, one per account in ascending order, with a sign of C or D")

# 4. A verdict on a swap needs two ledgers with verified evidence
LOCK, SWAP = sha(b"a secret"), "SWAP-SPACE-1"
def night(d, date, agent="", *lines):
    for f in os.listdir(d + "/inbox"): os.remove(f"{d}/inbox/{f}")
    if agent:
        wr(d + "/in.pipe", "".join(l + "\n" for l in lines).encode()); must("ledgerbol-inbox", "BUILD", "in.pipe", f"inbox/{agent}.txn", cwd=d)
    must("ledgerbol-batch", date, cwd=d)
for d, payer, pa, payee, pb in (("a", "RESEARCHER", 20000001, "CODER", 20000002), ("b", "CODER", 20000002, "RESEARCHER", 20000001)):
    [os.makedirs(f"{d}/{x}") for x in ("inbox", "master", "schedules", "reports/advice")]
    must("ledgerbol-init", "20261201", cwd=d)
    night(d, "20261202", payer, f"H|{payer}|1|20261202|{pa}", f"D|{SWAP}|HLD|{pa}|{pb}| |75.00|20261207|HTLC|{LOCK}")
    clone(d, d + "1")
    night(d, "20261203", payee, f"H|{payee}|1|20261203|{pb}", f"D|{SWAP}|CAP|{pa}|{pb}| |75.00|0|NONE|a secret")
    clone(d, d + "2"); night(d, "20261204")
def judge(a, b, *opt, ua="SYN-USD", ub="SYN-JOULE", swap=SWAP): return run("ledgerbol-reconcile", a, ua, b, ub, swap, *(opt or ("--json",)))
def receipt(name, a, b, want, why=""):
    rc, out = judge(a, b)
    try: d = json.loads(out)
    except ValueError: d = {"verdict": "no JSON", "reason": ""}
    check(d["verdict"] == want and rc == (3 if want == "UNRESOLVED" else 0) and why in d["reason"], "reconcile " + name, f"rc={rc} {out}")
receipt("two ledgers", "a", "b", "FINAL"); receipt("ledgers at other generations", "a2", "b", "FINAL"); receipt("the other way", "a", "b2", "FINAL")
receipt("before the capture", "a1", "b", "UNRESOLVED", "in-flight")
check(judge("a", "b", "--JSON")[0] == 0, "reconcile option in capitals")
receipt("one ledger twice", "a", "a", "UNRESOLVED", "same ledger"); receipt("a ledger and a copy", "a", clone("a", "a-copy"), "UNRESOLVED", "same ledger")
receipt("a ledger and an older copy", "a", "a2", "UNRESOLVED", "same ledger"); receipt("an older copy and its ledger", "b2", "b", "UNRESOLVED", "same ledger")
os.remove(clone("b", "b-gap") + "/master/summary.g0002"); receipt("no older summary to compare", "a2", "b-gap", "UNRESOLVED", "Node B: an older summary")
def row(d, k):
    t = rd(art(d, k)); return t, t.find(SWAP.encode())
d = clone("b1", "b-edit"); t, at = row(d, "holds"); patch(art(d, "holds"), at + 59, b"C"); receipt("edited hold", "a2", d, "UNRESOLVED", "Node B: INVALID (DIGEST_MISMATCH_HOLDS)")
d = clone("a", "a-open"); patch(d + "/master/control.dat", 158, b"  "); receipt("control record not committed", d, "b", "UNRESOLVED", "Node A: INVALID")
d = clone("a", "a-bare"); os.remove(art(d, "manifest")); receipt("no manifest", d, "b", "UNRESOLVED", "Node A: UNVERIFIED-NO-MANIFEST")
d = clone("a", "a-none"); wr(art(d, "master"), b""); receipt("empty master", d, "b", "UNRESOLVED", "Node A: ")
receipt("no ledger", "nowhere", "b", "UNRESOLVED", "Node A: the control file")
d = clone("a", "a-two"); t, at = row(d, "holds"); wr(art(d, "holds"), t + t[at:t.find(b"\n", at) + 1]); reseal(d); receipt("two holds", d, "b", "UNRESOLVED", "Node A: it needs exactly one well-formed hold")
d = clone("a", "a-lock"); t, at = row(d, "htlc"); wr(art(d, "htlc"), t + t[at:t.find(b"\n", at) + 1]); reseal(d); receipt("two hashlocks", d, "b", "UNRESOLVED", "Node A: it needs exactly one well-formed hashlock")
for s in "ab": t, at = row(clone(s, s + "-hex"), "htlc"); patch(art(s + "-hex", "htlc"), at + 12, b"no hash "); reseal(s + "-hex")
receipt("a hashlock that is no hash", "a-hex", "b-hex", "UNRESOLVED", "well-formed hashlock")
check('"hashlockMatch":false' in judge("a-hex", "b-hex")[1], "no match of hashlocks that are no hash")
long = "./" * 95 + "/a"
receipt("a path of 192 characters", long, "b", "FINAL")
for name, a, b, kw in (("path of 193 characters", long + "x", "b", {}), ("cut path for node B", "b", long + "/nowhere", {}), ("empty path", "", "b", {}),
        ("unit of 17 characters", "a", "b", {"ua": "U" * 17}), ("quote in a unit", "a", "b", {"ub": 'SYN"X'}), ("backslash in a unit", "a", "b", {"ua": "SYN\\"}),
        ("line feed in a unit", "a", "b", {"ua": "SYN\nX"}), ("empty unit", "a", "b", {"ub": ""}), ("a letter that is not ASCII", "a", "b", {"ub": "\u00c9CU"}),
        ("swap ID of 13 characters", "a", "b", {"swap": SWAP + "X"}), ("empty swap ID", "a", "b", {"swap": ""})):
    rc, out = judge(a, b, **kw); check(rc == 2 and "verdict" not in out, "reconcile usage: " + name, f"rc={rc} {out}")
rc, out = judge("a", "b", "--json" + " " * 10 + "x"); check(rc == 2, "reconcile usage: cut option", f"rc={rc} {out}")
group("FINAL needs two ledgers, verified evidence, one hold and one hashlock, and arguments that are not cut")

# 5. The MCP server never serves the ledger that a cut path names
rc, out = run("ledgerbol-mcp", "--snapshot", long, "--principal", "AUDITOR"); check(rc == 0, "MCP path of 192 characters", f"rc={rc} {out}")
rc, out = run("ledgerbol-mcp", "--snapshot", long + "/nowhere", "--principal", "AUDITOR"); check(rc == 2, "MCP path of 200 characters", f"rc={rc} {out}")
group("the MCP server refuses a path that it would cut")
sys.exit(1 if bad else 0)
PYEOF
    rm -rf "$work"
}

# Issue #16: witnesses that sign checkpoints and refuse forks and rollbacks
run_witness_tests() {
    echo "=== Running witness checkpoints: forks, rollbacks, stale signatures and lost state (#16) ==="
    local work B
    work="$(mktemp -d /tmp/ledgerbol-witness.XXXXXX)"
    B="$ROOT_DIR/bin"
    (
        cd "$work"
        refused() { local want=$1 got=0; shift; "$@" >out.log 2>&1 || got=$?; [ "$got" -eq "$want" ] || { echo "FAIL: exit $got, expected $want: $*"; cat out.log; exit 1; }; }
        says() { grep -q -- "$1" out.log || { echo "FAIL: no '$1' in"; cat out.log; exit 1; }; }
        # Usage: night <ledger> <date> [memo]     one close, with a refused payment if there is a memo
        night() {
            (
                cd "$1"
                rm -f inbox/*
                if [ -n "${3:-}" ]; then
                    # The file number follows the date, so it always grows
                    printf 'H|ROGUE-BOT|%s|%s|20000007\nD|BOAT|XFR|20000007|20000006|D|800.00|||%s\n' "${2:6}" "$2" "$3" > ../in.pipe
                    "$B/ledgerbol-inbox" BUILD ../in.pipe inbox/ROGUE-BOT.txn >/dev/null
                fi
                "$B/ledgerbol-batch" "$2" >/dev/null
            )
        }
        # Usage: publish <ledger> <name>   writes <name>.chk, .hist and the operator's .sig
        publish() {
            ( cd "$1"; "$B/ledgerbol-verify" --write-checkpoint "../$2.chk" --write-history "../$2.hist" >/dev/null )
            "$B/ledgerbol-pq" SIGN-SAFE op.seed op.key 05 OPERATOR BANK-A CHECKPOINT 20261231 "$2.chk" "$2.sig" >/dev/null
        }
        # Usage: cosign <witness> <name> [expiry]
        cosign() { "$B/ledgerbol-witness" COSIGN "$1.state" "$2.hist" "$2.chk" "$2.sig" "$1.seed" "$1.key" 05 "$1" "${3:-20261231}" sigs; }
        # Usage: check <ledger> [options...]
        check() { ( cd "$1"; shift; "$B/ledgerbol-verify" --witness-policy ../policy --witness-dir ../sigs "$@" ); }
        value() { head -1 "$1.pub" | cut -d'|' -f3; }

        mkdir -p bank/inbox bank/master bank/reports bank/schedules sigs
        ( cd bank; "$B/ledgerbol-init" >/dev/null )
        for i in op W1 W2 W3 STRANGER; do
            echo "the seed of $i, for this test only" > $i.seed; "$B/ledgerbol-pq" KEYGEN-SAFE $i.seed $i.key 05 $i.pub >/dev/null
        done
        night bank 20261202 "ONE BOAT"; night bank 20261203
        for i in W1 W2 W3; do "$B/ledgerbol-witness" INIT $i.state BANK-A "$(value op)" 05 >/dev/null; done
        { echo 'W-HDR|02|03|0001|BANK-A'; for i in W1 W2 W3; do printf 'W-KEY|%-12s|05|%s\n' $i "$(value $i)"; done; } > policy
        publish bank c2

        # Two of three are enough, one is not
        refused 1 check bank; says '00 of 03'
        cosign W1 c2 >/dev/null; refused 1 check bank; says '01 of 03'
        cosign W2 c2 >/dev/null; refused 0 check bank; says '02 of 03'
        # The same witness signs the same checkpoint again, for example after a lost file
        cosign W1 c2 >/dev/null; refused 0 check bank
        # A signature under the name of another witness does not count
        mkdir keep; mv sigs/W2.* keep; cp sigs/W1.chk sigs/W2.chk; cp sigs/W1.sig sigs/W2.sig
        refused 1 check bank; says '01 of 03'; cp keep/* sigs
        # Other ledger, other purpose: the operator's own signature is no witness
        cp c2.chk sigs/W3.chk; cp c2.sig sigs/W3.sig; refused 0 check bank; says '02 of 03'; rm sigs/W3.*
        # The key of a witness, used for something else than a checkpoint of a witness
        "$B/ledgerbol-pq" SIGN-SAFE W3.seed W3.key 05 W3 BANK-A CHECKPOINT 20261231 c2.chk sigs/W3.sig >/dev/null
        cp c2.chk sigs/W3.chk; refused 0 check bank; says '02 of 03'; rm sigs/W3.*
        echo "PASS: two of three witnesses are needed, and each counts once"

        # A second history from the same operator, with the same balances
        mkdir -p fork/inbox fork/master fork/reports fork/schedules
        ( cd fork; "$B/ledgerbol-init" >/dev/null )
        night fork 20261202 "ONE BOOK"; night fork 20261203
        ( cd fork; "$B/ledgerbol-verify" >/dev/null )
        publish fork f2
        for i in chk hist sig; do cp f2.$i g2.$i; done
        refused 3 cosign W1 f2; says 'fork'
        refused 1 check fork; says 'Fork/rewrite detected! witness W1'
        night fork 20261204; publish fork f3
        refused 3 cosign W1 f3; says 'fork'
        # Nobody but the operator can show a witness a history
        "$B/ledgerbol-pq" SIGN-SAFE STRANGER.seed STRANGER.key 05 OPERATOR BANK-A CHECKPOINT 20261231 f2.chk f2.sig >/dev/null
        refused 3 cosign W3 f2; says 'no valid signature of the operator'
        # Not even with a history that does not lead to the signed checkpoint
        cp c2.chk mix.chk; cp c2.sig mix.sig; cp f2.hist mix.hist
        refused 1 cosign W3 mix; says 'history file is not valid'
        echo "PASS: a fork by the operator is refused and found, and strangers cannot show one"

        # Stop the witness at every call that changes a file, while it signs the first of two
        # histories. Whatever happens, it never signs both.
        # Each group of calls has its own directory, side by side.
        # Usage: stops <directory> <system calls...>
        stops() {
        local d=$1 call i n=0 first got; shift
        for call in "$@"; do
            for i in $(seq 1 60); do
                rm -rf $d; mkdir -p $d/sigs; cp W2.seed $d; 
                "$B/ledgerbol-witness" INIT $d/W2.state BANK-A "$(value op)" 05 >/dev/null
                cp W2.key W2.key.leaves $d
                strace -f -o /dev/null -P $d/W2.state -P $d/W2.key -P $d/sigs/W2.chk -P $d/sigs/W2.sig -e trace=$call -e "inject=$call:signal=KILL:when=$i" \
                    "$B/ledgerbol-witness" COSIGN $d/W2.state c2.hist c2.chk c2.sig $d/W2.seed $d/W2.key 05 W2 20261231 $d/sigs >/dev/null 2>&1 && break || true
                n=$((n + 1)); first=0
                "$B/ledgerbol-pq" VERIFY "$(value W2)" c2.chk $d/sigs/W2.sig >/dev/null 2>&1 && first=1
                got=0; "$B/ledgerbol-witness" COSIGN $d/W2.state g2.hist g2.chk g2.sig $d/W2.seed $d/W2.key 05 W2 20261231 $d/sigs >/dev/null 2>&1 || got=$?
                [ "$first" = 0 ] || [ "$got" -eq 3 ] || { echo "FAIL: signed two histories after a stop at $call $i"; exit 1; }
                # If it refuses the second, it can still finish the first
                [ "$got" -eq 0 ] || "$B/ledgerbol-witness" COSIGN $d/W2.state c2.hist c2.chk c2.sig $d/W2.seed $d/W2.key 05 W2 20261231 $d/sigs >/dev/null 2>&1 \
                    || { echo "FAIL: witness is stuck after a stop at $call $i (exit $got)"; exit 1; }
            done
            [ "$i" -lt 60 ] || { echo "FAIL: $call never ran out"; exit 1; }
        done
        [ "$n" -ge 5 ] || { echo "FAIL: only $n stops at $*"; exit 1; }
        echo "PASS: witness stopped $n times, and it never signed two histories ($*)"
        }

        ( stops cr1 write fdatasync openat ) 2>/dev/null & pid1=$!
        (
        # Two histories at the same time, also through a link: at most one is signed
        cp W2.key race.key; cp W2.key.leaves race.key.leaves
        for i in 1 2 3 4 5 6; do
            rm -rf cr; mkdir -p cr/a cr/b; "$B/ledgerbol-witness" INIT cr/W2.state BANK-A "$(value op)" 05 >/dev/null; ln -s W2.state cr/link
            "$B/ledgerbol-witness" COSIGN cr/W2.state c2.hist c2.chk c2.sig W2.seed race.key 05 W2 20261231 cr/a >/dev/null 2>&1 & a=$!
            "$B/ledgerbol-witness" COSIGN cr/link g2.hist g2.chk g2.sig W2.seed race.key 05 W2 20261231 cr/b >/dev/null 2>&1 & b=$!
            wait $a || true; wait $b || true
            [ ! -s cr/a/W2.sig ] || [ ! -s cr/b/W2.sig ] || { echo "FAIL: two histories signed at the same time"; exit 1; }
        done
        echo "PASS: two processes never sign two histories"
        stops cr2 fcntl
        ) 2>/dev/null & pid2=$!

        # Refusals changed in an old generation, and its manifest sealed again: found by the witness only
        cp -r bank edit
        python3 -I - edit/master <<'PYEOF'
import hashlib, sys
d = sys.argv[1]
sha = lambda b: hashlib.sha256(b).hexdigest()
p = d + "/rejects.g0001"
b = open(p, "rb").read().replace(b"BOAT ", b"BOOK "); open(p, "wb").write(b)
p = d + "/manifest.g0001"
lines = open(p).read().splitlines()
lines = ["MF-SHA|REJECTS|" + sha(b) if l.startswith("MF-SHA|REJECTS|") else l for l in lines]
val = [l.rsplit("|", 1)[1] for l in lines]
lines[-1] = "MF-SEAL|" + sha("|".join(["MF-V" + val[0], val[1]] + val[2:-1]).encode())
open(p, "w").write("\n".join(lines) + "\n")
PYEOF
        cd edit
        refused 0 "$B/ledgerbol-verify"
        printf 'CHK-V1|0002|%s\n' "$(cut -c22-85 ../c2.chk)" > ../v1.chk
        refused 0 "$B/ledgerbol-verify" --checkpoint ../v1.chk; says 'NOTE: this checkpoint is from before v5.4.0'
        refused 1 "$B/ledgerbol-verify" --checkpoint ../c2.chk; says 'Fork/rewrite detected'
        cd ..
        refused 1 check edit; says 'Fork/rewrite detected! witness W1'
        echo "PASS: a changed refusal with a new seal passes alone, but not against a checkpoint or a witness"

        # The ledger goes on. Old signatures count for one more night, then no longer
        night bank 20261204; refused 0 check bank; says '02 of 03'
        night bank 20261205; refused 1 check bank; says 'is 0002 generations behind'
        publish bank c4
        cosign W1 c4 >/dev/null; cosign W3 c4 20261204 2>/dev/null && { echo "FAIL: expiry before the checkpoint"; exit 1; }
        cosign W3 c4 20261205 >/dev/null; refused 0 check bank; says '02 of 03'
        night bank 20261206; refused 1 check bank; says 'its signature ended on 20261205'
        refused 3 cosign W1 c2; says 'rollback'
        # The ledger is set back, and the witness has seen more
        cp -r bank back; for i in back/master/*.g0004 back/master/*.g0005; do rm "$i"; done
        ( cd back; night() { :; }; cp -r ../bank/schedules .; rm -rf master; mkdir master; "$B/ledgerbol-init" >/dev/null )
        night back 20261202 "ONE BOAT"; night back 20261203; night back 20261204
        refused 1 check back; says 'Rollback detected! witness W1 *signed g0004, this ledger ends at g0003'
        echo "PASS: stale and expired signatures do not count, and a rollback is refused and found"

        # The state of a witness
        refused 3 "$B/ledgerbol-witness" INIT W1.state BANK-A "$(value op)" 05; says 'exists'
        mv W1.state W1.kept
        refused 3 cosign W1 c4; says 'no state file'
        # Lost: it starts from the last checkpoint it signed, and still refuses the fork
        "$B/ledgerbol-witness" INIT W1.state BANK-A "$(value op)" 05 sigs/W1.chk >/dev/null
        refused 3 cosign W1 f3; cosign W1 c4 >/dev/null
        cp W1.kept W1.state
        for i in 's/|S|0004/|S|0001/' 's/|END$/|EN/;$s/|EN$/|END/' '2s/^WIT/WAT/' 's/BANK-A/BANK-B/;$s/BANK-B/BANK-A/'; do
            cp W1.kept W1.state; sed -i "$i" W1.state
            ! cmp -s W1.kept W1.state || { echo "FAIL: '$i' changes nothing"; exit 1; }
            refused 3 cosign W1 c4; says 'damaged'
        done
        # Two lines with one number: two processes got past the lock through a link
        cp W1.kept W1.state; tail -1 W1.kept >> W1.state; refused 3 cosign W1 c4; says 'damaged'
        # A cut last line may be from a crash before the signature, or later damage. A person
        # decides. Then the same state goes on, and still refuses what it refused before.
        n=$(($(grep -c END W1.kept) + 1)); full="$(grep END W1.kept | tail -1)"
        full="WIT-V1|$(printf '%06d' $n)${full:13}"
        for i in 1 5 7 11 13 40 100 153 170 178 179 180 181; do
            { cat W1.kept; printf '%s' "${full:0:$i}"; } > W1.state
            refused 3 cosign W1 c4; says 'cut off'
            refused 3 "$B/ledgerbol-witness" STATUS W1.state
            "$B/ledgerbol-witness" RESUME W1.state >/dev/null
            refused 3 cosign W1 f3; refused 3 cosign W1 c2
            cosign W1 c4 >/dev/null; "$B/ledgerbol-witness" STATUS W1.state | grep 'g0004' >/dev/null || { echo "FAIL: status"; exit 1; }
        done
        # Only the empty line that begins a new one is left
        { cat W1.kept; echo; } > W1.state; refused 3 cosign W1 c4; says 'cut off.*accepted g0004'
        # A new operator key does not decide it either
        { cat W1.kept; printf '%s' "${full:0:40}"; } > W1.state; cp W1.state W1.cut
        refused 3 "$B/ledgerbol-witness" OPERATOR-KEY W1.state "$(value op)" 05; says 'cut off'; cmp W1.state W1.cut
        # Cut before anything was accepted: the message must not say g0000
        "$B/ledgerbol-witness" INIT early.state BANK-A "$(value op)" 05 >/dev/null; echo >> early.state
        refused 3 "$B/ledgerbol-witness" STATUS early.state; says 'accepted nothing'
        "$B/ledgerbol-witness" RESUME early.state | grep 'nothing accepted yet' >/dev/null || { echo "FAIL: message of RESUME"; exit 1; }
        # Anything else is not the beginning of the next line
        for i in hello 'WIT-V1|000001' 'WIT-V1|999' 'WIT-V2' "${full:0:13} garbage" "${full:0:14}X" "${full:0:16}00a"; do
            { cat W1.kept; echo "$i"; } > W1.state; refused 3 cosign W1 c4; says 'damaged'
            refused 3 "$B/ledgerbol-witness" RESUME W1.state
        done
        cp W1.kept W1.state; refused 0 "$B/ledgerbol-witness" RESUME W1.state; cmp W1.kept W1.state
        # A new operator key, and the old one no longer counts
        "$B/ledgerbol-witness" OPERATOR-KEY W1.state "$(value STRANGER)" 05 >/dev/null
        refused 3 cosign W1 c4; says 'no valid signature of the operator'
        "$B/ledgerbol-witness" OPERATOR-KEY W1.state "$(value op)" 05 >/dev/null
        for i in "INIT" "COSIGN W1.state" "NOTHING" "RESUME" ""; do refused 2 "$B/ledgerbol-witness" $i; done
        echo "PASS: lost, damaged and doubled witness state is refused"

        # Nothing happens with a key or an argument that cannot be right, and the earlier
        # answer stays as it was
        cp sigs/W1.chk keep/W1.chk; cp sigs/W1.sig keep/W1.sig
        echo "another seed than the one of W1, for this test" > wrong.seed
        refused 3 "$B/ledgerbol-witness" COSIGN W1.state c4.hist c4.chk c4.sig wrong.seed W1.key 05 W1 20261231 sigs
        "$B/ledgerbol-pq" KEYGEN-SAFE wrong.seed old.key 05 old.pub L-LMS >/dev/null
        refused 3 "$B/ledgerbol-witness" COSIGN W1.state c4.hist c4.chk c4.sig wrong.seed old.key 05 W1 20261231 sigs; says 'standard LMS key'
        for i in 20269999 20260230 00000000 2026123 202612311; do refused 1 cosign W1 c4 "$i"; done
        refused 1 "$B/ledgerbol-witness" COSIGN W1.state c4.hist c4.chk c4.sig W1.seed W1.key 05 " W1" 20261231 sigs
        refused 1 "$B/ledgerbol-witness" INIT new.state BANK-A "$(value op)" 05junk
        refused 1 "$B/ledgerbol-witness" OPERATOR-KEY W1.state "$(value op)" 05junk
        refused 4 "$B/ledgerbol-witness" COSIGN W1.state c4.hist c4.chk c4.sig W1.seed W1.key 05 W1 20261231 no-such-directory
        # A directory name that leaves no room for the file name
        a="$(printf 'd%.0s' $(seq 1 116))"; mkdir -p "$a/$a"
        refused 1 "$B/ledgerbol-witness" COSIGN W1.state c4.hist c4.chk c4.sig W1.seed W1.key 05 W1 20261231 "$a/$a/./././"; says 'longer than 239'
        rm -r "$a"
        # The operator's own files are not replaced by an answer with the same name
        cp c4.chk X4.chk; cp c4.sig X4.sig
        refused 1 "$B/ledgerbol-witness" COSIGN W1.state c4.hist c4.chk c4.sig W1.seed W1.key 05 X4 20261231 .; says 'would be lost'
        cmp c4.sig X4.sig; cmp sigs/W1.chk keep/W1.chk; cmp sigs/W1.sig keep/W1.sig
        echo "PASS: a wrong key, date, name or directory changes no earlier answer"

        # Policies that would weaken the check. The signatures are all good, so only the policy
        # can be the reason to refuse.
        publish bank c5; for i in W1 W2 W3; do cosign $i c5 >/dev/null; done
        refused 0 check bank; says '03 of 03'
        cp policy policy.ok
        for i in 's/^W-HDR|02/W-HDR|00/' 's/^W-HDR|02|03/W-HDR|04|03/' 's/^W-HDR|02|03/W-HDR|02|02/' 's/|W2 /|W1 /' '1d' \
            "s/$(value W2)/$(value W1)/" 's/^W-KEY|W3/W-KEI|W3/' '/|W3/d'; do
            sed "$i" policy.ok > policy; ! cmp -s policy policy.ok || { echo "FAIL: '$i' changes nothing"; exit 1; }
            got=0; check bank >out.log 2>&1 || got=$?
            [ "$got" -ne 0 ] && grep -q 'VERIFY FAIL: witness policy' out.log && ! grep -q 'VERIFY RESULT: PASS' out.log || { echo "FAIL: policy change '$i' accepted"; cat out.log; exit 1; }
        done
        sed 's/|W2 /|w1 /' policy.ok > policy; refused 1 check bank; says 'witness policy'
        cp policy.ok policy
        echo "PASS: a policy with a mistake never passes"

        # Options that would leave out a check, or cost a file
        cd bank
        for i in "--witness-policy|" "--witness-policy||--witness-dir|" "--write-history|" "--checkpoint|" "--write-checkpoint|" "--checkpoint" \
            "--checkpoint|../c2.chk|--checkpoint|../c5.chk" "--witness-policy|../policy" "--witness-dir|../sigs" \
            "--witness-policy|../policy|--witness-dir|../sigs|--witness-dir|../keep" \
            "--write-checkpoint|--checkpoint" "--write-history|--witness-policy" "--checkpoint|--write-checkpoint" "--write-checkpoint|$(printf 'x%.0s' $(seq 1 201))"; do
            args=(); while IFS= read -r -d '|' a; do args+=("$a"); done <<< "$i|"
            refused 2 "$B/ledgerbol-verify" "${args[@]}"
        done
        # A held checkpoint is still checked when a new one is written
        cd ../fork; refused 1 "$B/ledgerbol-verify" --checkpoint ../c2.chk --write-checkpoint ../new.chk; [ ! -e ../new.chk ] || { echo "FAIL: checkpoint of a fork written"; exit 1; }
        cd ../bank; refused 0 "$B/ledgerbol-verify" --checkpoint ../c2.chk --write-checkpoint ../new.chk --write-history ../new.hist
        cmp ../new.chk ../c5.chk; cmp ../new.hist ../c5.hist
        for i in ../op.seed ../policy master/journal.g0001 master/control.dat; do
            cp "$i" ../keep/file
            refused 1 "$B/ledgerbol-verify" --write-history "$i"; says 'would be lost'; cmp "$i" ../keep/file
            refused 1 "$B/ledgerbol-verify" --write-checkpoint "$i"; says 'would be lost'; cmp "$i" ../keep/file
        done
        refused 1 "$B/ledgerbol-verify" --write-checkpoint ../both --write-history ../both; says 'would be lost'
        # One target refused: the other one is not written either
        refused 1 "$B/ledgerbol-verify" --write-checkpoint ../none.chk --write-history ../op.seed; [ ! -e ../none.chk ] || { echo "FAIL: half of the output was written"; exit 1; }
        ( timeout 20 "$B/ledgerbol-verify" --write-checkpoint /dev/stdout | cat ) > ../out.log; ( cd ..; says '^CHK-V2|' )
        ( timeout 20 "$B/ledgerbol-verify" --write-history /dev/stdout | cat ) > ../out.log; ( cd ..; says '^HIST-END|' )
        # Files of a stranger among the answers
        cp ../policy.ok ../policy; mv ../sigs/W3.chk ../keep/W3.chk
        for i in /dev/zero /dev/full /etc; do
            ln -sfn $i ../sigs/W3.chk; refused 0 timeout 20 "$B/ledgerbol-verify" --witness-policy ../policy --witness-dir ../sigs; says '02 of 03'
        done
        rm ../sigs/W3.chk; mv ../keep/W3.chk ../sigs/W3.chk
        cd ..
        echo "PASS: no option is dropped without a word, and no output replaces another kind of file"

        # Manifests removed from the first nights on look like an old ledger. It is said.
        cp -r fork bare; rm bare/master/manifest.g0001; echo X >> bare/master/rejects.g0001
        cd bare; refused 0 "$B/ledgerbol-verify"; mv out.log ..; cd ..; says 'no manifest in g0001..g0001'
        ( cd fork; "$B/ledgerbol-verify" ) > out.log; ! grep -q 'no manifest' out.log || { echo "FAIL: note about manifests"; exit 1; }
        refused 1 check bare
        # The highest number a generation can have, and nothing behind it
        sed -i 's/^0003/9999/' bare/master/control.dat; refused 1 timeout 100 bash -c 'cd bare && "$0"' "$B/ledgerbol-verify"

        # The number of errors is chosen by whoever writes the files. 9999 and one more
        # must not be none. The rows are in order, or the verifier stops at the first one.
        cp -r fork flood
        flood() {
            cp fork/master/journal.g0002 flood/master/journal.g0002
            python3 -I -c 'import sys
row = "000220261203%06dFLOOD       XFRX           %08d20000001+%015d%-4s"
open("flood/master/journal.g0002", "a").write("".join(row % (i, 60000000 + i, 1, "INBX") + "\n" for i in range(int(sys.argv[1]))))' "$1"
            refused 1 check flood
        }
        flood 10500; n="$(grep -c 'VERIFY FAIL' out.log)"
        flood $((10500 + 20000 - n)); n="$(grep -c 'VERIFY FAIL' out.log)"
        [ "$n" -eq 20000 ] && ! grep -q 'VERIFY RESULT: PASS' out.log || { echo "FAIL: $n errors"; tail -3 out.log; exit 1; }
        echo "PASS: ten thousand errors are not none"

        wait $pid1; wait $pid2
    )
    rm -rf "$work"
}

# Issue #29: sealed schedules (MF-VER|2), schedule recomputation, night-to-night changes, downgrade refusal
run_sealed_schedule_tests() {
    echo "=== Running sealed-schedule verification tests (Issue #29, MF-VER|2) ==="
    local work
    work="$(mktemp -d /tmp/ledgerbol-sched.XXXXXX)"
    python3 -I - "$work" "$ROOT_DIR/bin" <<'PYEOF'
import hashlib, os, shutil, subprocess, sys

work, bins = sys.argv[1:]
KEYS = ["master", "journal", "holds", "pending", "rejects", "htlc", "merkle",
        "pq-keys", "replay", "summary", "rates", "fees", "standing"]
sha = lambda b: hashlib.sha256(b).hexdigest()

def run(d, *cmd):
    r = subprocess.run([os.path.join(bins, cmd[0]), *cmd[1:]], cwd=d, capture_output=True, text=True)
    return r.returncode, r.stdout + r.stderr

def must(d, *cmd):
    rc, out = run(d, *cmd)
    if rc != 0:
        sys.exit(f"FAIL: {' '.join(cmd)} exited {rc}\n{out}")
    return out

def rd(p): return open(p, "rb").read()
def wr(p, b): open(p, "wb").write(b)

def send(d, agent, seq, date, acct, lines):
    pipe = os.path.join(d, "in.pipe")
    wr(pipe, (f"H|{agent}|{seq}|{date}|{acct}\n" + "".join(l + "\n" for l in lines)).encode())
    must(d, "ledgerbol-inbox", "BUILD", "in.pipe", f"inbox/{agent}.txn")

def night(d, date):
    must(d, "ledgerbol-batch", date)
    for f in os.listdir(os.path.join(d, "inbox")):
        os.remove(os.path.join(d, "inbox", f))

def accounts(d, g):
    m = rd(os.path.join(d, "master", f"master.g{g:04d}"))
    return [m[i:i + 115] for i in range(0, len(m), 115)]

def cents(rec):
    h = rec[50:58].hex()
    return -int(h[:15]) if h[15] == "d" else int(h[:15])

def add_bal(d, g, acct, delta):
    recs = accounts(d, g)
    for i, r in enumerate(recs):
        if r[:8] == acct:
            v = cents(r) + delta
            recs[i] = r[:50] + bytes.fromhex("%015d%s" % (abs(v), "d" if v < 0 else "c")) + r[58:]
    wr(os.path.join(d, "master", f"master.g{g:04d}"), b"".join(recs))

def merkle_root(d, g):
    recs = accounts(d, g)
    depth = 1
    while 2 ** depth < len(recs): depth += 1
    nodes = []
    for i in range(2 ** depth):
        if i < len(recs):
            r = recs[i]; v = cents(r)
            nodes.append((sha(b"MST-LEAF|" + r[:8] + b"|" + b"%+016d" % v + b"|" + r[49:50] + b"|" + r[8:20]), v))
        else:
            nodes.append((sha(b"MST-PAD|%04d" % (i + 1)), 0))
    while len(nodes) > 1:
        nodes = [(sha(f"MST-NODE2|{a[0]}|{a[1]:+016d}|{b[0]}|{b[1]:+016d}".encode()), a[1] + b[1])
                 for a, b in zip(nodes[::2], nodes[1::2])]
    return depth, len(recs), nodes[0][0]

def chain_of(d, g):
    if g == 0:
        m = rd(os.path.join(d, "master", "master.g0000"))
        return sha(b"GENESIS|0000|" + m[94:102] + b"|" + sha(m).encode())
    return rd(os.path.join(d, "master", f"summary.g{g:04d}"))[336:400].decode()

def reseal(d, first, tip, ver_override=None):
    for g in range(first, tip + 1):
        n = f"{g:04d}"
        mpath = os.path.join(d, "master")
        depth, cnt, root = merkle_root(d, g)
        wr(os.path.join(mpath, f"merkle.g{n}"),
           f"MST-RTV2|{n}|{depth:02d}|{cnt:04d}|+000000000000000|{root}\n".encode())
        s = rd(os.path.join(mpath, f"summary.g{n}"))
        jrows = [l for l in rd(os.path.join(mpath, f"journal.g{n}")).split(b"\n") if l]
        prev = chain_of(d, g - 1)
        mh = sha(rd(os.path.join(mpath, f"master.g{n}")))
        jh = sha(rd(os.path.join(mpath, f"journal.g{n}")))
        date = s[4:12].decode()
        ch = sha("|".join([prev, n, date, mh, jh]).encode())
        s = s[:67] + f"{len(jrows):06d}".encode() + s[73:144] + (prev + mh + jh + ch).encode() + s[400:]
        wr(os.path.join(mpath, f"summary.g{n}"), s)
        ver = ver_override.get(g, 2) if ver_override else 2
        keys = KEYS if ver == 2 else KEYS[:10]
        labels = ["MASTER", "JOURNAL", "HOLDS", "PENDING", "REJECTS", "HTLC", "MERKLE",
                  "PQKEYS", "REPLAY", "SUMMARY", "RATES", "FEES", "STANDING"][:len(keys)]
        digs = [sha(rd(os.path.join(mpath, f"{k}.g{n}"))) for k in keys]
        seal = sha("|".join([f"MF-V{ver}", "LEDGERBOL-SYNTHETIC-V3", n, date, prev] + digs + [ch]).encode())
        lines = [f"MF-VER|{ver}", "MF-LEDGER|LEDGERBOL-SYNTHETIC-V3", f"MF-GEN|{n}", f"MF-DATE|{date}", f"MF-PARENT|{prev}"]
        lines += [f"MF-SHA|{lbl}|{dg}" for lbl, dg in zip(labels, digs)]
        lines += [f"MF-CHAIN|{ch}", f"MF-SEAL|{seal}"]
        wr(os.path.join(mpath, f"manifest.g{n}"), ("\n".join(lines) + "\n").encode())
    c = rd(os.path.join(d, "master", "control.dat"))
    wr(os.path.join(d, "master", "control.dat"), c[:12] + (mh + ch).encode() + c[140:])

# 1. Legitimate night-to-night schedule change + overdraft + HLD fee + HTLC exempt + period close
bank = os.path.join(work, "bank")
for sub in ("inbox", "master", "schedules", "reports/advice"):
    os.makedirs(os.path.join(bank, sub))
must(bank, "ledgerbol-init", "20261201")
lock = sha(b"htlc-secret-29")
send(bank, "RESEARCHER", 1, "20261202", "20000001", [
    "D|FEE-XFR-01|XFR|20000001|20000002| |20.00|0|STD |STD FEE TRANSFER",
    "D|FEE-HLD-01|HLD|20000001|20000003| |15.00|20261220|STD |STD FEE ESCROW HOLD",
    f"D|HTLC-NOFEE|HLD|20000001|20000004| |12.00|20261220|HTLC|{lock}",
])
night(bank, "20261202")
must(bank, "test-sealed-schedules", "BATCH")
must(bank, "ledgerbol-verify")

# Snapshot Night 1 before modifying schedules for Night 2
night1 = os.path.join(work, "night1")
shutil.copytree(bank, night1)

# Intentionally change rates, fees, and standing orders before Night 2
wr(os.path.join(bank, "schedules", "rates.dat"), (
    "OPERC004500050000000OPERATING DEPOSIT INTEREST 4.50% APY        \n"
    "OPERD015000041000000OPERATING OVERDRAFT INTEREST 15.00% APR     \n"
    "RSRVC006000050000000RESERVE SAVINGS INTEREST 6.00% APY          \n"
).encode())
wr(os.path.join(bank, "schedules", "fees.dat"), (
    "XFR00000000000001500200000000000000150000000000005002400000000060420000000040000000000000       \n"
    "HLD00000000000002000000000000000000200000000000000202400000000050420000000050000000000000       \n"
).encode())
wr(os.path.join(bank, "schedules", "standing.dat"), (
    "STND-000001 DAILY   5100000020000001000000000001500DAILY COMPUTE STIPEND - RESEARCHER (RAISED)\n"
    "STND-000002 DAILY   5100000020000002000000000001200DAILY COMPUTE STIPEND - CODER (RAISED)\n"
).encode())
send(bank, "RESEARCHER", 2, "20261203", "20000001", [
    "D|FEE-XFR-02|XFR|20000001|20000002| |40.00|0|STD |SECOND NIGHT NEW FEE SCHEDULE",
])
night(bank, "20261203")
must(bank, "test-sealed-schedules", "BATCH")
must(bank, "ledgerbol-verify")

# Period close on Night 3 must emit MF-VER|2 with empty schedules and verify cleanly
must(bank, "ledgerbol-close", "20261204")
must(bank, "test-sealed-schedules", "CLOSE")
must(bank, "ledgerbol-verify")
print("PASS: MF-VER|2 with night-to-night schedule changes, HLD/HTLC fees, and period close verified")

# 2. SNAP-CHECK catches missing/tampered sealed schedule artifacts
for name, fn, want in [
    ("missing-rates", lambda d: os.remove(os.path.join(d, "master", "rates.g0001")), "INCOMPLETE/MISSING_RATES"),
    ("tamper-rates", lambda d: wr(os.path.join(d, "master", "rates.g0001"), rd(os.path.join(d, "master", "rates.g0001")) + b"X"), "INVALID/DIGEST_MISMATCH_RATES"),
    ("tamper-fees", lambda d: wr(os.path.join(d, "master", "fees.g0001"), rd(os.path.join(d, "master", "fees.g0001")) + b"X"), "INVALID/DIGEST_MISMATCH_FEES"),
    ("tamper-stnd", lambda d: wr(os.path.join(d, "master", "standing.g0001"), rd(os.path.join(d, "master", "standing.g0001")) + b"X"), "INVALID/DIGEST_MISMATCH_STANDING"),
]:
    d = os.path.join(work, name)
    shutil.copytree(night1, d)
    fn(d)
    rc, out = run(work, "test-snap-check", d)
    got = out.strip()
    if got != want:
        sys.exit(f"FAIL: snap-check {name}: want {want} got {got}")
print("PASS: SNAP-CHECK refuses missing and tampered sealed schedules")

# 3. Resealed forgeries refused WITHOUT any checkpoint
def expect_fail(name, d, needle):
    rc, out = run(d, "ledgerbol-verify")
    if rc != 1 or needle not in out or "VERIFY RESULT: PASS" in out:
        sys.exit(f"FAIL: {name}: expected rc=1 and '{needle}', got rc={rc}\n{out}")

# 3a. Wrong interest (+1 cent on both sides, fully resealed)
d = os.path.join(work, "bad-int")
shutil.copytree(night1, d)
rows = [l for l in rd(os.path.join(d, "master", "journal.g0001")).split(b"\n") if l]
cr = [r for r in rows if r[18:30].rstrip() == b"INT-ACCRUAL" and r[45:53] == b"20000006" and r[61:62] == b"-"][0]
dr = [r for r in rows if r[18:30].rstrip() == b"INT-ACCRUAL" and r[45:53] == cr[53:61] and r[53:61] == cr[45:53]][0]
j = rd(os.path.join(d, "master", "journal.g0001"))
for r in (cr, dr):
    j = j.replace(r, r[:62] + b"%015d" % (int(r[62:77]) + 1) + r[77:], 1)
    add_bal(d, 1, r[45:53], 1 if r[61:62] == b"+" else -1)
wr(os.path.join(d, "master", "journal.g0001"), j)
reseal(d, 1, 1)
expect_fail("wrong-interest", d, "Interest mismatch against sealed rate schedule")

# 3b. Wrong fee total (+1 cent on both sides, fully resealed)
d = os.path.join(work, "bad-fee")
shutil.copytree(night1, d)
j = rd(os.path.join(d, "master", "journal.g0001"))
rows = [l for l in j.split(b"\n") if l]
fdr = [r for r in rows if r[18:30].rstrip() == b"FEE-XFR-01" and r[30:33] == b"FEE" and r[61:62] == b"+"][0]
fcr = [r for r in rows if r[18:30].rstrip() == b"FEE-XFR-01" and r[30:33] == b"FEE" and r[61:62] == b"-"][0]
for r in (fdr, fcr):
    j = j.replace(r, r[:62] + b"%015d" % (int(r[62:77]) + 1) + r[77:], 1)
    add_bal(d, 1, r[45:53], 1 if r[61:62] == b"+" else -1)
wr(os.path.join(d, "master", "journal.g0001"), j)
reseal(d, 1, 1)
expect_fail("wrong-fee", d, "Fee mismatch against sealed fee schedule")

# 3c. Wrong fee split (same total 0.07, split 0.04/0.03 instead of 0.05/0.02, fully resealed)
d = os.path.join(work, "bad-split")
shutil.copytree(night1, d)
j = rd(os.path.join(d, "master", "journal.g0001"))
rows = [l for l in j.split(b"\n") if l]
fcrs = [r for r in rows if r[18:30].rstrip() == b"FEE-XFR-01" and r[30:33] == b"FEE" and r[61:62] == b"-"]
j = j.replace(fcrs[0], fcrs[0][:62] + b"%015d" % (int(fcrs[0][62:77]) - 1) + fcrs[0][77:], 1)
j = j.replace(fcrs[1], fcrs[1][:62] + b"%015d" % (int(fcrs[1][62:77]) + 1) + fcrs[1][77:], 1)
add_bal(d, 1, fcrs[0][45:53], 1)
add_bal(d, 1, fcrs[1][45:53], -1)
wr(os.path.join(d, "master", "journal.g0001"), j)
reseal(d, 1, 1)
expect_fail("wrong-fee-split", d, "Fee mismatch against sealed fee schedule")

# 3d. Omitted standing order (STND-000001 removed from both sides, fully resealed)
d = os.path.join(work, "omit-stnd")
shutil.copytree(night1, d)
j = rd(os.path.join(d, "master", "journal.g0001"))
rows = [l for l in j.split(b"\n") if l]
drop = [r for r in rows if r[18:30].rstrip() == b"STND-000001"]
keep = [r for r in rows if r not in drop]
for r in drop:
    amt = int(r[62:77])
    add_bal(d, 1, r[45:53], -amt if r[61:62] == b"+" else amt)
wr(os.path.join(d, "master", "journal.g0001"), b"\n".join(keep) + b"\n")
reseal(d, 1, 1)
expect_fail("omitted-standing", d, "Standing order mismatch against sealed standing schedule")

# 3e. Manifest version downgrade (g0001 is v2, g0002 rewritten as valid v1)
d = os.path.join(work, "downgrade")
shutil.copytree(bank, d)
reseal(d, 2, 3, ver_override={2: 1, 3: 2})
for k in ("rates", "fees", "standing"):
    os.remove(os.path.join(d, "master", f"{k}.g0002"))
expect_fail("manifest-downgrade", d, "Manifest version downgrade from 2 to 1")

# 3f. Forward upgrade path: g0001 is v1, g0002 and g0003 are v2 -> MUST PASS
d = os.path.join(work, "upgrade")
shutil.copytree(bank, d)
reseal(d, 1, 3, ver_override={1: 1, 2: 2, 3: 2})
for k in ("rates", "fees", "standing"):
    os.remove(os.path.join(d, "master", f"{k}.g0001"))
must(d, "ledgerbol-verify")

print("PASS: All sealed-schedule tamper, omission, downgrade, and v1->v2 upgrade tests passed")
PYEOF
    rm -rf "$work"
}

# Issue #35: deterministic seeded field-forgery sweep over sealed MF-VER|2 artifacts
run_forge_sweep_test() {
    echo "=== Running seeded field-forgery sweep (Issue #35, seed=42) ==="
    bash tools/forge.sh --sample --seed 42 --jobs 4
}

# Issue #34: incremental verifier verdict (--verdict) equivalence and attack controls
run_verdict_tests() {
    echo "=== Running incremental verifier verdict tests (Issue #34) ==="
    local work out rc vfile name verdict rule text args n=0
    work="$(mktemp -d /tmp/ledgerbol-verdict.XXXXXX)"
    trap 'rm -rf "$work"' RETURN

    # 1. All committed corpus ledgers must get the identical verdict in --verdict mode
    while IFS='|' read -r name verdict rule text; do
        name="${name%% *}"; verdict="${verdict%% *}"; args=(); rc=0
        tar xzf "vectors/ledgers/$name.tar.gz" -C "$work"
        [ ! -f "$work/$name/checkpoint" ] || args=(--checkpoint checkpoint)
        vfile="$work/$name/verdict.dat"
        out="$(cd "$work/$name" && timeout 60 "$ROOT_DIR/bin/ledgerbol-verify" --verdict "$vfile" "${args[@]}" 2>&1)" || rc=$?
        if [ "$verdict" = PASS ]; then
            [ "$rc" -eq 0 ] && grep -q '^VERIFY RESULT: PASS' <<< "$out" && [ -f "$vfile" ]
            # Second warm run against the newly written verdict must also PASS
            out="$(cd "$work/$name" && timeout 60 "$ROOT_DIR/bin/ledgerbol-verify" --verdict "$vfile" "${args[@]}" 2>&1)" || rc=$?
            [ "$rc" -eq 0 ] && grep -q '^VERIFY RESULT: PASS' <<< "$out"
        else
            [ "$rc" -eq 1 ] && ! grep -q 'RESULT: PASS' <<< "$out" && grep -qF -- "$text" <<< "$out" && [ ! -f "$vfile" ]
        fi || { echo "FAIL: verdict corpus $name: exit $rc, expected $verdict"; echo "$out"; exit 1; }
        n=$((n + 1))
    done < vectors/ledgers/expected.txt
    echo "PASS: all $n corpus ledgers match full replay in --verdict mode (cold + warm)"

    # 2. Multi-night incremental progression (g0000 -> g0001 -> g0002 MF-VER|2 -> g0003 close)
    local bank="$work/bank"
    mkdir -p "$bank/inbox" "$bank/master" "$bank/schedules" "$bank/reports/advice"
    (
        cd "$bank"
        "$ROOT_DIR/bin/ledgerbol-init" 20261201 >/dev/null
        out="$("$ROOT_DIR/bin/ledgerbol-verify" --verdict "$work/bank.vrd" 2>&1)"
        grep -q '^VERDICT WRITTEN: g0000' <<< "$out" || { echo "FAIL: g0000 verdict not written"; echo "$out"; exit 1; }

        # Night 1 (MF-VER|2 with XFR + fees + standing + interest)
        cat > d1.pipe <<'EOF'
H|RESEARCHER|1|20261202|20000001
D|VRD-XFR-01|XFR|20000001|20000002| |25.00|0|STD |DAY 1 VERDICT TRANSFER
EOF
        "$ROOT_DIR/bin/ledgerbol-inbox" BUILD d1.pipe inbox/RESEARCHER.txn >/dev/null
        "$ROOT_DIR/bin/ledgerbol-batch" 20261202 >/dev/null
        rm -f inbox/*

        out="$("$ROOT_DIR/bin/ledgerbol-verify" --verdict "$work/bank.vrd" 2>&1)"
        grep -q 'Resuming from verdict g0000 -> g0001' <<< "$out" || { echo "FAIL: did not resume from g0000"; echo "$out"; exit 1; }
        grep -q 'earlier artifacts g0000..g0000 were not re-hashed' <<< "$out" || { echo "FAIL: missing honest note"; echo "$out"; exit 1; }
        grep -q '^VERDICT WRITTEN: g0001' <<< "$out" || { echo "FAIL: g0001 verdict not written"; echo "$out"; exit 1; }
        cp "$work/bank.vrd" "$work/g1.vrd"

        # Night 2
        cat > d2.pipe <<'EOF'
H|CODER|1|20261203|20000002
D|VRD-XFR-02|XFR|20000002|20000003| |10.00|0|NONE|DAY 2 VERDICT TRANSFER
EOF
        "$ROOT_DIR/bin/ledgerbol-inbox" BUILD d2.pipe inbox/CODER.txn >/dev/null
        "$ROOT_DIR/bin/ledgerbol-batch" 20261203 >/dev/null
        rm -f inbox/*

        out="$("$ROOT_DIR/bin/ledgerbol-verify" --verdict "$work/bank.vrd" 2>&1)"
        grep -q 'Resuming from verdict g0001 -> g0002' <<< "$out" || { echo "FAIL: did not resume from g0001"; echo "$out"; exit 1; }
        [ "$(grep -c '^  \[g' <<< "$out")" -eq 1 ] || { echo "FAIL: expected only 1 generation replayed"; echo "$out"; exit 1; }
        cp "$work/bank.vrd" "$work/g2.vrd"

        # Night 3 (period close) + checkpoint + idempotent re-check at tip
        "$ROOT_DIR/bin/ledgerbol-close" 20261204 >/dev/null
        out="$("$ROOT_DIR/bin/ledgerbol-verify" --verdict "$work/bank.vrd" --write-checkpoint "$work/tip.chk" 2>&1)"
        grep -q 'Resuming from verdict g0002 -> g0003' <<< "$out" || { echo "FAIL: did not resume from g0002"; echo "$out"; exit 1; }
        out="$("$ROOT_DIR/bin/ledgerbol-verify" --verdict "$work/bank.vrd" --checkpoint "$work/tip.chk" 2>&1)"
        grep -q 'tip g0003 matches verdict g0003' <<< "$out" || { echo "FAIL: idempotent tip verdict failed"; echo "$out"; exit 1; }
        "$ROOT_DIR/bin/ledgerbol-verify" --checkpoint "$work/tip.chk" >/dev/null

        # 3. Rollback attack: control.dat set back to g0001 behind g0002 verdict -> MUST FAIL
        local rb="$work/rollback"
        cp -r "$bank" "$rb"
        cp "$work/g2.vrd" "$work/rb.vrd"
        python3 -I - "$rb" <<'PYEOF'
import hashlib, os, sys
m = os.path.join(sys.argv[1], "master")
sha = lambda b: hashlib.sha256(b).hexdigest()
s = open(os.path.join(m, "summary.g0001"), "rb").read()
mast = open(os.path.join(m, "master.g0001"), "rb").read()
holds = sum(r[59:60] == b"O" for r in open(os.path.join(m, "holds.g0001"), "rb").read().split(b"\n"))
pend = sum(r[71:72] == b"P" for r in open(os.path.join(m, "pending.g0001"), "rb").read().split(b"\n"))
ctrl = s[:12] + sha(mast).encode() + s[336:400] + b"%06d%06d%06dOK\n" % (len(mast) // 115, holds, pend)
open(os.path.join(m, "control.dat"), "wb").write(ctrl)
PYEOF
        rc=0; out="$(cd "$rb" && "$ROOT_DIR/bin/ledgerbol-verify" --verdict "$work/rb.vrd" 2>&1)" || rc=$?
        [ "$rc" -eq 1 ] && grep -q 'Rollback detected' <<< "$out" && cmp -s "$work/g2.vrd" "$work/rb.vrd" \
            || { echo "FAIL: rollback against verdict not caught"; echo "$out"; exit 1; }

        # 4. Fork attack: different night-1 history sealed cleanly -> plain replay PASS, verdict FAIL
        local fk="$work/fork"
        mkdir -p "$fk/inbox" "$fk/master" "$fk/schedules" "$fk/reports/advice"
        (
            cd "$fk"
            "$ROOT_DIR/bin/ledgerbol-init" 20261201 >/dev/null
            cat > f1.pipe <<'EOF'
H|RESEARCHER|1|20261202|20000001
D|VRD-XFR-01|XFR|20000001|20000002| |24.00|0|STD |FORKED DAY 1 TRANSFER
EOF
            "$ROOT_DIR/bin/ledgerbol-inbox" BUILD f1.pipe inbox/RESEARCHER.txn >/dev/null
            "$ROOT_DIR/bin/ledgerbol-batch" 20261202 >/dev/null
            rm -f inbox/*
            "$ROOT_DIR/bin/ledgerbol-batch" 20261203 >/dev/null
            "$ROOT_DIR/bin/ledgerbol-verify" >/dev/null
            cp "$work/g2.vrd" "$work/fk.vrd"
            rc=0; out="$("$ROOT_DIR/bin/ledgerbol-verify" --verdict "$work/fk.vrd" 2>&1)" || rc=$?
            [ "$rc" -eq 1 ] && grep -q 'Fork/rewrite detected' <<< "$out" && cmp -s "$work/g2.vrd" "$work/fk.vrd" \
                || { echo "FAIL: fork not caught by verdict"; echo "$out"; exit 1; }
        )

        # 5. Sidecar fork at verdict generation: edit rejects.g0002 + reseal manifest.g0002 -> MUST FAIL
        local sf="$work/sidecar-fork"
        cp -r "$bank" "$sf"
        cp "$work/g2.vrd" "$work/sf.vrd"
        python3 -I - "$sf" <<'PYEOF'
import hashlib, os, sys
m = os.path.join(sys.argv[1], "master")
sha = lambda b: hashlib.sha256(b).hexdigest()
open(os.path.join(m, "rejects.g0002"), "ab").write(b"FORGED REJECT ROW\n")
mf_path = os.path.join(m, "manifest.g0002")
lines = open(mf_path, "r").read().splitlines()
new_rej = sha(open(os.path.join(m, "rejects.g0002"), "rb").read())
kv = {}
out = []
for ln in lines:
    if ln.startswith("MF-SHA|REJECTS|"):
        ln = "MF-SHA|REJECTS|" + new_rej
    if ln.startswith("MF-SEAL|"):
        continue
    out.append(ln)
    parts = ln.split("|")
    if parts[0] == "MF-SHA":
        kv[parts[1]] = parts[2]
    else:
        kv[parts[0]] = parts[1]
keys = "MASTER JOURNAL HOLDS PENDING REJECTS HTLC MERKLE PQKEYS REPLAY SUMMARY RATES FEES STANDING".split()
pre = "|".join(["MF-V2", "LEDGERBOL-SYNTHETIC-V3", kv["MF-GEN"], kv["MF-DATE"], kv["MF-PARENT"]] + [kv[k] for k in keys] + [kv["MF-CHAIN"]])
out.append("MF-SEAL|" + sha(pre.encode()))
open(mf_path, "wb").write(("\n".join(out) + "\n").encode())
PYEOF
        rc=0; out="$(cd "$sf" && "$ROOT_DIR/bin/ledgerbol-verify" --verdict "$work/sf.vrd" 2>&1)" || rc=$?
        [ "$rc" -eq 1 ] && grep -q 'Fork/rewrite detected' <<< "$out" \
            || { echo "FAIL: sidecar reseal at verdict generation not caught"; echo "$out"; exit 1; }

        # 6. Hand-edited verdict file (byte flip, extra line, CR, non-verdict file) -> ALL REFUSED
        python3 -I - "$work/g2.vrd" "$work/bad-byte.vrd" <<'PYEOF'
import sys
b = bytearray(open(sys.argv[1], "rb").read())
b[20] ^= 0x01
open(sys.argv[2], "wb").write(b)
PYEOF
        cp "$work/g2.vrd" "$work/bad-extra.vrd"
        printf 'EXTRA\n' >> "$work/bad-extra.vrd"
        sed 's/$/\r/' "$work/g2.vrd" > "$work/bad-cr.vrd"
        printf 'NOT A VERDICT\n' > "$work/bad-other.vrd"
        for badv in "$work/bad-byte.vrd" "$work/bad-extra.vrd" "$work/bad-cr.vrd" "$work/bad-other.vrd"; do
            cp "$badv" "$badv.orig"
            rc=0; out="$("$ROOT_DIR/bin/ledgerbol-verify" --verdict "$badv" 2>&1)" || rc=$?
            [ "$rc" -eq 1 ] && grep -q 'Malformed or tampered verdict file' <<< "$out" && cmp -s "$badv.orig" "$badv" \
                || { echo "FAIL: tampered verdict $badv was not refused cleanly"; echo "$out"; exit 1; }
        done

        # 7. Old verifier version: validly sealed 05.05.00 must fall back to full replay & catch g0001 tamper
        python3 -I - "$work/g2.vrd" "$work/oldver.vrd" <<'PYEOF'
import hashlib, sys
l1, _ = open(sys.argv[1], "r").read().splitlines()
l1_old = l1[:-8] + "05.05.00"
seal = hashlib.sha256(("VRD-SEAL|" + l1_old).encode()).hexdigest()
open(sys.argv[2], "wb").write((l1_old + "\nVRD-SEAL|" + seal + "\n").encode())
PYEOF
        local old_tamper="$work/oldver-tamper"
        cp -r "$bank" "$old_tamper"
        python3 -I - "$old_tamper/master/journal.g0001" <<'PYEOF'
import sys
b = bytearray(open(sys.argv[1], "rb").read())
b[85] ^= 0x01
open(sys.argv[1], "wb").write(b)
PYEOF
        cp "$work/oldver.vrd" "$work/oldver-t.vrd"
        rc=0; out="$(cd "$old_tamper" && "$ROOT_DIR/bin/ledgerbol-verify" --verdict "$work/oldver-t.vrd" 2>&1)" || rc=$?
        [ "$rc" -eq 1 ] && grep -q 'replaying from genesis' <<< "$out" \
            || { echo "FAIL: old-version verdict skipped night 1 tamper"; echo "$out"; exit 1; }
        out="$("$ROOT_DIR/bin/ledgerbol-verify" --verdict "$work/oldver.vrd" 2>&1)"
        grep -q 'replaying from genesis' <<< "$out" && grep -q '05.06.00' "$work/oldver.vrd" \
            || { echo "FAIL: old-version verdict did not refresh on PASS"; echo "$out"; exit 1; }

        # 8. Unresealed byte flip in night 1 after g0002 verdict: verdict mode discloses honestly, full replay catches
        cp "$work/g2.vrd" "$work/unresealed.vrd"
        out="$(cd "$old_tamper" && "$ROOT_DIR/bin/ledgerbol-verify" --verdict "$work/unresealed.vrd" 2>&1)"
        grep -q 'earlier artifacts g0000..g0002 were not re-hashed' <<< "$out" \
            || { echo "FAIL: missing unresealed caveat in verdict mode"; echo "$out"; exit 1; }
        rc=0; (cd "$old_tamper" && "$ROOT_DIR/bin/ledgerbol-verify" >/dev/null 2>&1) || rc=$?
        [ "$rc" -eq 1 ] || { echo "FAIL: full replay failed to catch unresealed night 1 edit"; exit 1; }

        # 9. Manifest v2 -> v1 downgrade blocked across verdict boundary (g0001 v2 -> g0002 v1)
        local dg="$work/downgrade"
        cp -r "$bank" "$dg"
        cp "$work/g1.vrd" "$work/dg.vrd"
        python3 -I - "$dg" <<'PYEOF'
import hashlib, os, sys
m = os.path.join(sys.argv[1], "master")
sha = lambda b: hashlib.sha256(b).hexdigest()
s2 = open(os.path.join(m, "summary.g0002"), "rb").read()
date2 = s2[4:12].decode()
parent2 = s2[144:208].decode()
chain2 = s2[336:400].decode()
keys = "MASTER JOURNAL HOLDS PENDING REJECTS HTLC MERKLE PQKEYS REPLAY SUMMARY".split()
digs = [sha(open(os.path.join(m, k.lower().replace("pqkeys", "pq-keys") + ".g0002"), "rb").read()) for k in keys]
seal = sha("|".join(["MF-V1", "LEDGERBOL-SYNTHETIC-V3", "0002", date2, parent2] + digs + [chain2]).encode())
lines = ["MF-VER|1", "MF-LEDGER|LEDGERBOL-SYNTHETIC-V3", "MF-GEN|0002", "MF-DATE|" + date2, "MF-PARENT|" + parent2]
lines += ["MF-SHA|%s|%s" % x for x in zip(keys, digs)] + ["MF-CHAIN|" + chain2, "MF-SEAL|" + seal]
open(os.path.join(m, "manifest.g0002"), "wb").write(("\n".join(lines) + "\n").encode())
PYEOF
        rc=0; out="$(cd "$dg" && "$ROOT_DIR/bin/ledgerbol-verify" --verdict "$work/dg.vrd" 2>&1)" || rc=$?
        [ "$rc" -eq 1 ] && grep -q 'Manifest version downgrade from 2 to 1' <<< "$out" \
            || { echo "FAIL: manifest v2->v1 downgrade not blocked across verdict"; echo "$out"; exit 1; }

        # 10. CLI safety: missing value / duplicate --verdict (rc=2) and path collision (rc=1)
        rc=0; "$ROOT_DIR/bin/ledgerbol-verify" --verdict >/dev/null 2>&1 || rc=$?
        [ "$rc" -eq 2 ] || { echo "FAIL: expected rc=2 for missing --verdict path, got $rc"; exit 1; }
        rc=0; "$ROOT_DIR/bin/ledgerbol-verify" --verdict "$work/bank.vrd" --verdict "$work/bank.vrd" >/dev/null 2>&1 || rc=$?
        [ "$rc" -eq 2 ] || { echo "FAIL: expected rc=2 for duplicate --verdict, got $rc"; exit 1; }
        rc=0; "$ROOT_DIR/bin/ledgerbol-verify" --verdict "$work/same.dat" --write-checkpoint "$work/same.dat" >/dev/null 2>&1 || rc=$?
        [ "$rc" -eq 1 ] || { echo "FAIL: expected rc=1 for verdict/checkpoint path collision, got $rc"; exit 1; }
    )
    echo "PASS: incremental verifier verdict (--verdict) passed progression, fork, rollback, tamper, version and downgrade controls"
}

# Usage: ./build.sh bench [micro|scaling|hot|growth|pair ...]   (default: all four)
# Suites run one after another: running them together would distort the timings.
run_benchmarks() {
    local suite
    if [ "$#" -eq 0 ]; then set -- micro scaling hot growth; fi
    for suite in "$@"; do
        bash tools/bench.sh "$suite"
    done
}

# Usage: beside <name> <functions...> ; runs them in the background. join_all prints the
# logs in the same order and stops at the first group that failed. Only functions that
# work in a directory of their own may run beside others.
BESIDE=()
beside() {
    local name="$1" log
    shift
    log="$(mktemp /tmp/ledgerbol-beside.XXXXXX)"
    ( for f in "$@"; do "$f"; done ) > "$log" 2>&1 &
    BESIDE+=("$! $log $name")
}
join_all() {
    local pid log name
    for pid in "${BESIDE[@]}"; do
        read -r pid log name <<< "$pid"
        echo "=== $name (ran in the background) ==="
        wait "$pid" || { cat "$log"; echo "FAIL: $name"; exit 1; }
        cat "$log"
        rm -f "$log"
    done
}

run_repeat_hold_tests() {
    echo "=== Running repeating-payment-group hold tests (#33) ==="
    local work=".agents/repeat-hold-run"
    rm -rf "$work"
    mkdir -p "$work/inbox" "$work/master" "$work/schedules" "$work/reports/advice"
    (
        cd "$work"
        "$ROOT_DIR/bin/ledgerbol-init" 20261201 >/dev/null

        # 1. Malformed schedules/repeat-hold.dat fails closed with zero mutation and released lock
        printf 'REPEAT-HOLD|999\n' > schedules/repeat-hold.dat
        set +e
        "$ROOT_DIR/bin/ledgerbol-batch" 20261202 >/dev/null 2>&1
        rc=$?
        set -e
        if [ "$rc" -eq 0 ] || ! grep -q '^FREE|' master/batch.lock; then
            echo "FAIL: out-of-range repeat-hold.dat did not fail closed (rc=$rc)"
            exit 1
        fi

        # 2. 200-item LOOP with REPEAT-HOLD|3 -> 1 pending group GRP-0001-001 (NOT 64 H001 + 136 E021)
        printf 'REPEAT-HOLD|3\n' > schedules/repeat-hold.dat
        {
            echo 'H|RESEARCHER|1|20261202|20000001'
            for i in $(seq 1 200); do
                printf 'D|LOOP-%04d|XFR|20000001|20000002| |25.00|0|NONE|LOOP ITEM %04d\n' "$i" "$i"
            done
            # Distinct valid payment in the same file must still post cleanly!
            echo 'D|LEGIT-0001|XFR|20000001|20000003| |19.50|0|NONE|LEGITIMATE SINGLE PAYMENT'
            # Exactly 3 identical payments (<= K=3) must still post cleanly!
            echo 'D|OK3-0001|XFR|20000001|20000004| |11.00|0|NONE|AT THRESHOLD 1'
            echo 'D|OK3-0002|XFR|20000001|20000004| |11.00|0|NONE|AT THRESHOLD 2'
            echo 'D|OK3-0003|XFR|20000001|20000004| |11.00|0|NONE|AT THRESHOLD 3'
        } > r1.pipe
        "$ROOT_DIR/bin/ledgerbol-inbox" BUILD r1.pipe inbox/RESEARCHER.txn >/dev/null
        out="$("$ROOT_DIR/bin/ledgerbol-batch" 20261202)"
        grep -q 'Posted=000004 Held=000200 Rejected=000000' <<< "$out" || { echo "FAIL: unexpected 200-loop summary: $out"; exit 1; }
        [ "$(wc -l < master/pending.g0001)" -eq 1 ] || { echo "FAIL: expected 1 pending group row, got $(wc -l < master/pending.g0001)"; exit 1; }
        grep -q '^GRP-0001-001' master/pending.g0001 || { echo "FAIL: missing GRP-0001-001 in pending.g0001"; exit 1; }
        [ "$(grep -c '^NOTICE \[H002\]' reports/advice/RESEARCHER.g0001.txt)" -eq 1 ] || { echo "FAIL: advice did not emit exactly 1 H002 notice"; exit 1; }
        grep -q '^MF-VER|3$' master/manifest.g0001 || { echo "FAIL: expected MF-VER|3 manifest"; exit 1; }
        "$ROOT_DIR/bin/ledgerbol-verify" --verdict .agents-verdict.dat >/dev/null

        # 3. E035 must block reusing a reference while its repeating group waits for approval
        rm -f inbox/*
        cat > r2.pipe <<'EOF'
H|RESEARCHER|2|20261202|20000001
D|LOOP-0001|XFR|20000001|20000002| |25.00|0|NONE|REPLAY OPEN GROUP MEMBER REF
D|OK3-0004|XFR|20000001|20000004| |11.00|0|NONE|SAME-DAY SPLIT 4TH PAYMENT (> K=3)
EOF
        "$ROOT_DIR/bin/ledgerbol-inbox" BUILD r2.pipe inbox/RESEARCHER.txn >/dev/null
        out="$("$ROOT_DIR/bin/ledgerbol-batch" 20261202)"
        grep -q 'Posted=000000 Held=000001 Rejected=000001' <<< "$out" || { echo "FAIL: expected E035 + same-day split H002: $out"; exit 1; }
        grep -q 'LOOP-0001   E035' master/rejects.g0002 || { echo "FAIL: E035 did not fire on open group member ref"; exit 1; }
        grep -q 'OK3-0004    H002' master/rejects.g0002 || { echo "FAIL: same-day split loop did not trigger H002"; exit 1; }
        "$ROOT_DIR/bin/ledgerbol-verify" --verdict .agents-verdict.dat >/dev/null

        # 4. Planted negative control: APR with wrong digest -> E034, group remains pending
        rm -f inbox/*
        cat > op-bad.pipe <<'EOF'
H|OPERATOR|1|20261203|12000000
D|GRP-0002-001|APR|20000001|20000004| |11.00|0|NONE|0000000000000000000000000000000000000000000000000000000000000000
EOF
        "$ROOT_DIR/bin/ledgerbol-inbox" BUILD op-bad.pipe inbox/OPERATOR.txn >/dev/null
        out="$("$ROOT_DIR/bin/ledgerbol-batch" 20261203)"
        grep -q 'Posted=000000 Held=000000 Rejected=000001' <<< "$out" || { echo "FAIL: wrong APR digest not refused: $out"; exit 1; }
        grep -q 'GRP-0002-001E034' master/rejects.g0003 || { echo "FAIL: expected E034 on bad group APR digest"; exit 1; }

        # 5. One-decision REJ on 200-item group + one-decision APR with exact digest on GRP-0002-001
        local dig2
        dig2="$(grep '^GRP-0002-001' master/pending.g0003 | tr -d '\n' | sha256sum | awk '{print $1}')"
        rm -f inbox/*
        {
            echo 'H|OPERATOR|2|20261204|12000000'
            echo 'D|GRP-0001-001|REJ|20000001|20000002| |0.00|0|NONE|DENY 200-ITEM LOOP IN ONE DECISION'
            printf 'D|GRP-0002-001|APR|20000001|20000004| |11.00|0|NONE|%s\n' "$dig2"
        } > op-ok.pipe
        "$ROOT_DIR/bin/ledgerbol-inbox" BUILD op-ok.pipe inbox/OPERATOR.txn >/dev/null
        out="$("$ROOT_DIR/bin/ledgerbol-batch" 20261204)"
        grep -q 'Posted=000002 Held=000000 Rejected=000000' <<< "$out" || { echo "FAIL: group REJ/APR failed: $out"; exit 1; }
        grep -q 'OK3-0004    APRRESEARCHER' master/journal.g0004 || { echo "FAIL: approved group member ref OK3-0004 missing from journal"; exit 1; }
        "$ROOT_DIR/bin/ledgerbol-verify" --verdict .agents-verdict.dat >/dev/null

        # 6. Period-end close preserves MF-VER|3 monotonicity
        "$ROOT_DIR/bin/ledgerbol-close" 20261204 >/dev/null
        grep -q '^MF-VER|3$' master/manifest.g0005 || { echo "FAIL: ledgerbol-close did not preserve MF-VER|3"; exit 1; }
        "$ROOT_DIR/bin/ledgerbol-verify" --verdict .agents-verdict.dat >/dev/null
        "$ROOT_DIR/bin/ledgerbol-verify" >/dev/null

        # 7. Tamper detection: corrupt 1 byte in master/repeat.g0001 or master/groups.g0001 -> verify MUST FAIL
        cp master/repeat.g0001 repeat.bak
        printf 'REPEAT-HOLD|9999\n' > master/repeat.g0001
        set +e
        "$ROOT_DIR/bin/ledgerbol-verify" >/dev/null 2>&1
        rc_rpt=$?
        set -e
        mv repeat.bak master/repeat.g0001
        if [ "$rc_rpt" -eq 0 ]; then
            echo "FAIL: verifier failed to catch tampered master/repeat.g0001"
            exit 1
        fi
        cp master/groups.g0001 groups.bak
        sed 's/LOOP-0001/LOOP-9999/' groups.bak > master/groups.g0001
        set +e
        "$ROOT_DIR/bin/ledgerbol-verify" >/dev/null 2>&1
        rc_grp=$?
        set -e
        mv groups.bak master/groups.g0001
        if [ "$rc_grp" -eq 0 ]; then
            echo "FAIL: verifier failed to catch tampered master/groups.g0001"
            exit 1
        fi
        echo "PASS: #33 repeating-group hold (200-loop -> 1 group, same-day split, E035, E034, REJ/APR, MF-VER|3 tamper)"
    )
    rm -rf "$work"
}

run_sealed_inputs_tests() {
    echo "=== Running #36 sealed agent inputs (MF-VER|4) and --decisions replay tests ==="
    local work
    work="$(mktemp -d)"
    (
        set -euo pipefail
        cd "$work"

        # Helper: reseal MF-VER|4 manifest for generation $1 after modifying artifacts
        # (so plain ledgerbol-verify passes while --decisions must catch decision forgeries)
        reseal_mf_v4() {
            local gen="$1"
            python3 - "$gen" <<'PY'
import hashlib, sys, pathlib
g = sys.argv[1]
m = pathlib.Path("master")
def sha_file(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()
def sha_str(s):
    return hashlib.sha256(s.encode("ascii")).hexdigest()
mf_path = m / f"manifest.g{g}"
lines = mf_path.read_text(encoding="ascii").splitlines()
meta = {}
for l in lines:
    parts = l.split("|")
    if parts[0] == "MF-SHA":
        meta[f"SHA:{parts[1]}"] = parts[2]
    else:
        meta[parts[0]] = parts[1]
parent = meta["MF-PARENT"]
bdate = meta["MF-DATE"]
arts = [
    ("MASTER", f"master.g{g}"), ("JOURNAL", f"journal.g{g}"),
    ("HOLDS", f"holds.g{g}"), ("PENDING", f"pending.g{g}"),
    ("REJECTS", f"rejects.g{g}"), ("HTLC", f"htlc.g{g}"),
    ("MERKLE", f"merkle.g{g}"), ("PQKEYS", f"pq-keys.g{g}"),
    ("REPLAY", f"replay.g{g}"), ("SUMMARY", f"summary.g{g}"),
    ("RATES", f"rates.g{g}"), ("FEES", f"fees.g{g}"),
    ("STANDING", f"standing.g{g}"), ("REPEAT", f"repeat.g{g}"),
    ("GROUPS", f"groups.g{g}"), ("INBOX", f"inbox.g{g}"),
]
dig = {k: sha_file(m / fn) for k, fn in arts}
chain = sha_str(f"{parent}|{g}|{bdate}|{dig['MASTER']}|{dig['JOURNAL']}")
# Update summary hashes if master/journal changed
sum_p = m / f"summary.g{g}"
sraw = sum_p.read_bytes()
# summary.gNNNN layout: prev_chain(151..214), mast(215..278), jrn(279..342), chain(343..406) 1-based
if len(sraw) >= 406:
    sraw = (sraw[:150] + parent.encode() + dig["MASTER"].encode()
            + dig["JOURNAL"].encode() + chain.encode() + sraw[406:])
    sum_p.write_bytes(sraw)
    dig["SUMMARY"] = sha_file(sum_p)
pre = (f"MF-V4|LEDGERBOL-SYNTHETIC-V3|{g}|{bdate}|{parent}|"
       + "|".join(dig[k] for k, _ in arts) + f"|{chain}")
assert len(pre) == 1212, f"bad preimage len {len(pre)}"
seal = sha_str(pre)
out_lines = [
    "MF-VER|4",
    "MF-LEDGER|LEDGERBOL-SYNTHETIC-V3",
    f"MF-GEN|{g}",
    f"MF-DATE|{bdate}",
    f"MF-PARENT|{parent}",
] + [f"MF-SHA|{k}|{dig[k]}" for k, _ in arts] + [
    f"MF-CHAIN|{chain}",
    f"MF-SEAL|{seal}",
]
mf_path.write_text("\n".join(out_lines) + "\n", encoding="ascii")
# Update control.dat if this generation is tip
ctrl_p = m / "control.dat"
craw = ctrl_p.read_text(encoding="ascii")
if craw[:4] == g:
    # CTRL-REC: gen(4) date(8) mast(64) chain(64) rest
    ctrl_p.write_text(g + bdate + dig["MASTER"] + chain + craw[140:], encoding="ascii")
PY
        }

        # --- Part 1: Multi-night MF-VER|4 lifecycle (batch + same-day + close + post-close) ---
        mkdir -p life/inbox life/master life/reports/advice life/schedules
        (
            cd life
            "$ROOT_DIR/bin/ledgerbol-init" 20261101 >/dev/null

            # Raise RESEARCHER daily/txn limits cleanly via master? No, use OPERATOR LIM/XFR!
            local preimg="SECRET-PREIMAGE-WAVE17"
            local hlock
            hlock="$(printf '%s' "$preimg" | sha256sum | awk '{print $1}')"

            # Night 1 (g0001): opt-in via --seal-inputs
            {
                echo 'H|OPERATOR|1|20261102|12000000'
                echo 'D|FUND-R1|XFR|10000000|20000001| |5000.00|0|NONE|FUND RESEARCHER'
                echo 'D|FUND-C1|XFR|10000000|20000002| |2000.00|0|NONE|FUND CODER'
                echo 'D|LIM-HITL|LIM|20000001|00000000| |200.00|0|HITL|SET HITL 200'
                echo 'D|LIM-DAY|LIM|20000001|00000000| |400.00|0|DAY|SET DAILY 400'
                echo 'D|LIM-TXN|LIM|20000001|00000000| |500.00|0|TXN|SET TXN 500'
            } > op1.pipe
            "$ROOT_DIR/bin/ledgerbol-inbox" BUILD op1.pipe inbox/OPERATOR.txn >/dev/null
            {
                echo 'H|RESEARCHER|1|20261102|20000001'
                echo 'D|XFR-001|XFR|20000001|20000002| |50.00|0|    |NORMAL TRANSFER WITH FEE'
                echo 'D|HLD-PLAIN|HLD|20000001|20000002| |40.00|20261110|NONE|PLAIN ESCROW HOLD'
                printf 'D|HLD-HTLC|HLD|20000001|20000002| |30.00|20261110|HTLC|%s\n' "$hlock"
                echo 'D|HITL-001|XFR|20000001|20000002| |250.00|0|NONE|OVER HITL LIMIT -> H001'
                echo 'D|HITL-002|XFR|20000001|20000002| |260.00|0|NONE|SECOND HITL ITEM FOR REJ'
                echo 'D|CMP-001|CMP|20000001|20000002|D|20.00|0|NONE|COMPOUND DR'
                echo 'D|CMP-001|CMP|20000001|20000002|C|12.00|0|NONE|COMPOUND CR 1'
                echo 'D|CMP-001|CMP|20000001|20000004|C|8.00|0|NONE|COMPOUND CR 2'
                echo 'D|SPL-001|SPL|20000001|20000002|D|10.00|0|NONE|SPLIT DR'
                echo 'D|SPL-001|SPL|20000001|20000002|C|0.00|2|NONE|SPLIT CR 1'
                echo 'D|SPL-001|SPL|20000001|20000004|C|0.00|1|NONE|SPLIT CR 2'
                echo 'D|UNAUTH-1|XFR|20000002|20000001| |5.00|0|NONE|WRONG OWNER -> E013'
                echo 'D|XFR-001|XFR|20000001|20000002| |5.00|0|NONE|DUP REF -> E035'
            } > r1.pipe
            "$ROOT_DIR/bin/ledgerbol-inbox" BUILD r1.pipe inbox/RESEARCHER.txn >/dev/null
            "$ROOT_DIR/bin/ledgerbol-batch" 20261102 --seal-inputs >/dev/null
            grep -q '^MF-VER|4$' master/manifest.g0001 || { echo "FAIL: g0001 not MF-VER|4"; exit 1; }
            test -f master/inbox.g0001 || { echo "FAIL: master/inbox.g0001 missing"; exit 1; }

            # Night 2 (g0002): carryover MF-VER|4 without passing --seal-inputs;
            # tests APR (real PEND-DIGEST + bad E034), REJ, CAP (real preimage + bad E042),
            # REL, REV, FRZ/UFR, OPN, CLS, E003 replay, E044 conflict
            local dig1
            dig1="$(grep '^HITL-001' master/pending.g0001 | tr -d '\n' | sha256sum | awk '{print $1}')"
            rm -f inbox/*
            {
                echo 'H|OPERATOR|2|20261103|12000000'
                echo 'D|HITL-001|APR|20000001|20000002| |250.00|0|NONE|0000000000000000000000000000000000000000000000000000000000000000'
                printf 'D|HITL-001|APR|20000001|20000002| |250.00|0|NONE|%s\n' "$dig1"
                echo 'D|HITL-002|REJ|20000001|20000002| |260.00|0|NONE|DENY SECOND HITL'
                echo 'D|XFR-001|REV|00000000|00000000| |0.00|0|NONE|REVERSE NIGHT 1 XFR'
                echo 'D|OPN-NEW1|OPN|20000099|00000000| |100.00|0|NONE|NEWAGENT    NEW AGENT ACCOUNT       OPER000000000000050000000000'
                echo 'D|FRZ-NEW1|FRZ|20000099|00000000| |0.00|0|NONE|FREEZE NEW'
                echo 'D|UFR-NEW1|UFR|20000099|00000000| |0.00|0|NONE|UNFREEZE NEW'
                echo 'D|CLS-NEW1|CLS|20000099|00000000| |0.00|0|NONE|CLOSE ZERO NEW'
            } > op2.pipe
            "$ROOT_DIR/bin/ledgerbol-inbox" BUILD op2.pipe inbox/OPERATOR.txn >/dev/null
            {
                echo 'H|CODER|1|20261103|20000002'
                echo 'D|HLD-HTLC|CAP|20000001|20000002| |30.00|0|NONE|WRONG-PREIMAGE'
                printf 'D|HLD-HTLC|CAP|20000001|20000002| |30.00|0|NONE|%s\n' "$preimg"
                echo 'D|HLD-PLAIN|REL|20000001|20000002| |40.00|0|NONE|PAYEE RELEASES HOLD'
            } > c2.pipe
            "$ROOT_DIR/bin/ledgerbol-inbox" BUILD c2.pipe inbox/CODER.txn >/dev/null
            # Replay RESEARCHER seq 1 identically -> E003 skip
            "$ROOT_DIR/bin/ledgerbol-inbox" BUILD r1.pipe inbox/RESEARCHER.txn >/dev/null
            "$ROOT_DIR/bin/ledgerbol-batch" 20261103 >/dev/null
            grep -q '^MF-VER|4$' master/manifest.g0002 || { echo "FAIL: g0002 did not carry forward MF-VER|4"; exit 1; }

            # Night 3 (g0003): same business date 20261103 (tests same-day daily velocity + E044 conflict + hostile E008)
            rm -f inbox/*
            {
                echo 'H|CODER|1|20261103|20000002'
                echo 'D|CONFLICT-1|XFR|20000002|20000001| |1.00|0|NONE|DIFFERENT PAYLOAD SAME SEQ -> E044'
            } > c3-conflict.pipe
            "$ROOT_DIR/bin/ledgerbol-inbox" BUILD c3-conflict.pipe inbox/CODER.txn >/dev/null
            {
                echo 'H|RESEARCHER|2|20261103|20000001'
                echo 'D|DAY-OK-1|XFR|20000001|20000002| |180.00|0|NONE|FIRST SAME-DAY XFR'
                echo 'D|DAY-OK-2|XFR|20000001|20000002| |180.00|0|NONE|SECOND SAME-DAY XFR'
                echo 'D|DAY-OVER|XFR|20000001|20000002| |100.00|0|NONE|EXCEEDS 400 DAILY -> E015'
            } > r3.pipe
            "$ROOT_DIR/bin/ledgerbol-inbox" BUILD r3.pipe inbox/RESEARCHER.txn >/dev/null
            # Hostile inbox with raw tab (control char -> X| hex framing in inbox.g0003 + E008)
            printf 'HOPERATOR    0000032026110312000000\tBAD\n' > inbox/OPERATOR.txn
            "$ROOT_DIR/bin/ledgerbol-batch" 20261103 >/dev/null
            grep -q '^X|' master/inbox.g0003 || { echo "FAIL: expected X| hex framing for control-char inbox"; exit 1; }
            grep -q 'E044' master/rejects.g0003 || { echo "FAIL: expected E044 on conflicting CODER seq 1"; exit 1; }
            grep -q 'E015' master/rejects.g0003 || { echo "FAIL: expected E015 on daily limit"; exit 1; }
            grep -q 'E008' master/rejects.g0003 || { echo "FAIL: expected E008 on control-char inbox"; exit 1; }

            # Night 4 (g0004): period-end close preserves MF-VER|4 with MODE=CLOSE
            "$ROOT_DIR/bin/ledgerbol-close" 20261103 >/dev/null
            grep -q '^MF-VER|4$' master/manifest.g0004 || { echo "FAIL: close did not preserve MF-VER|4"; exit 1; }
            grep -q 'MODE=CLOSE$' master/inbox.g0004 || { echo "FAIL: close inbox missing MODE=CLOSE"; exit 1; }

            # Night 5 (g0005): normal batch close after period-end close
            rm -f inbox/*
            {
                echo 'H|RESEARCHER|3|20261104|20000001'
                echo 'D|POST-CLS|XFR|20000001|20000002| |25.00|0|NONE|AFTER PERIOD CLOSE'
            } > r5.pipe
            "$ROOT_DIR/bin/ledgerbol-inbox" BUILD r5.pipe inbox/RESEARCHER.txn >/dev/null
            "$ROOT_DIR/bin/ledgerbol-batch" 20261104 >/dev/null

            # Delete ALL live inbox/ and schedules/ files to prove replay uses ONLY master/
            rm -rf inbox/* schedules/*
            "$ROOT_DIR/bin/ledgerbol-verify" --decisions >/dev/null
            "$ROOT_DIR/bin/ledgerbol-verify" --decisions --verdict v.dat >/dev/null
            "$ROOT_DIR/bin/ledgerbol-verify" --verdict v.dat >/dev/null
            "$ROOT_DIR/bin/ledgerbol-verify" --decisions --verdict v.dat >/dev/null
            # Confirm SNAP-CHECK accepts MF-VER|4
            local st_ok
            st_ok="$("$ROOT_DIR/bin/ledgerbol" status)"
            grep -q 'VERIFIED-MANIFEST' <<< "$st_ok" || { echo "FAIL: status did not report VERIFIED-MANIFEST for MF-VER|4: $st_ok"; exit 1; }
        )

        # --- Part 2: 10-night seeded sim-gen ledger via schedules/seal-inputs.dat ---
        mkdir -p sim10/inbox sim10/master sim10/reports/advice sim10/schedules
        (
            cd sim10
            "$ROOT_DIR/bin/ledgerbol-init" 20260301 >/dev/null
            printf 'SEAL-INPUTS|1\n' > schedules/seal-inputs.dat
            local d=20260301
            local n
            for n in 1 2 3 4 5 6 7 8 9 10; do
                d="$(python3 -c "import datetime; x=datetime.date.fromisoformat('${d:0:4}-${d:4:2}-${d:6:2}')+datetime.timedelta(days=1); print(x.strftime('%Y%m%d'))")"
                "$ROOT_DIR/bin/sim-gen" 77 "$n" "$d" inbox >/dev/null
                "$ROOT_DIR/bin/ledgerbol-batch" "$d" >/dev/null
                grep -q '^MF-VER|4$' "master/manifest.g$(printf '%04d' "$n")" || { echo "FAIL: sim10 night $n not MF-VER|4"; exit 1; }
            done
            rm -rf inbox/* schedules/*
            "$ROOT_DIR/bin/ledgerbol-verify" --decisions >/dev/null
        )

        # --- Part 3: Planted Negative Controls (resealed decision forgeries WITHOUT any checkpoint) ---
        mkdir -p negbase/inbox negbase/master negbase/reports/advice negbase/schedules
        (
            cd negbase
            "$ROOT_DIR/bin/ledgerbol-init" 20261201 >/dev/null
            {
                echo 'H|OPERATOR|1|20261202|12000000'
                echo 'D|FUND-A|XFR|10000000|20000001| |100.00|0|NONE|FUND RESEARCHER 100'
                echo 'D|LIM-H|LIM|20000001|00000000| |50.00|0|HITL|SET HITL 50'
            } > op0.pipe
            "$ROOT_DIR/bin/ledgerbol-inbox" BUILD op0.pipe inbox/OPERATOR.txn >/dev/null
            "$ROOT_DIR/bin/ledgerbol-batch" 20261202 --seal-inputs >/dev/null
            cp master/control.dat control.g0001.bak
            rm -f inbox/*
            # Night 2 real inputs:
            #  - XFR-OK: 20.00 to 20000002 (posts)
            #  - XFR-HOLD: 60.00 to 20000002 (exceeds 50 HITL -> H001)
            #  - XFR-NSF: 500.00 to 20000002 (exceeds balance -> E016)
            {
                echo 'H|RESEARCHER|1|20261203|20000001'
                echo 'D|XFR-OK|XFR|20000001|20000002| |20.00|0|NONE|REAL PAYEE 20000002'
                echo 'D|XFR-HOLD|XFR|20000001|20000002| |60.00|0|NONE|SHOULD HOLD H001'
                echo 'D|XFR-NSF|XFR|20000001|20000002| |500.00|0|NONE|SHOULD REFUSE E016'
            } > r2-real.pipe
            "$ROOT_DIR/bin/ledgerbol-inbox" BUILD r2-real.pipe inbox/RESEARCHER.txn >/dev/null
            {
                echo 'H|CODER|1|20261203|20000002'
                echo 'D|COD-OK|XFR|20000002|20000004| |1.00|0|NONE|CODER XFR'
            } > c2-real.pipe
            "$ROOT_DIR/bin/ledgerbol-inbox" BUILD c2-real.pipe inbox/CODER.txn >/dev/null
            "$ROOT_DIR/bin/ledgerbol-batch" 20261203 >/dev/null
            "$ROOT_DIR/bin/ledgerbol-verify" --decisions >/dev/null
        )

        # Negative Control 1: Posting moved to wrong payee (resealed with real inbox.g0002)
        cp -a negbase neg-payee
        (
            cd neg-payee
            cp -a master/inbox.g0002 real.inbox.g0002
            # Re-run g0002 from g0001 with forged payee 20000004 instead of 20000002
            rm -f master/*.g0002
            cp control.g0001.bak master/control.dat
            sed 's/XFR-OK|XFR|20000001|20000002/XFR-OK|XFR|20000001|20000004/' r2-real.pipe > r2-forged.pipe
            "$ROOT_DIR/bin/ledgerbol-inbox" BUILD r2-forged.pipe inbox/RESEARCHER.txn >/dev/null
            "$ROOT_DIR/bin/ledgerbol-batch" 20261203 >/dev/null
            # Swap back the real sealed inbox.g0002 and reseal manifest.g0002
            mv real.inbox.g0002 master/inbox.g0002
            reseal_mf_v4 0002
            "$ROOT_DIR/bin/ledgerbol-verify" >/dev/null
            set +e
            out="$("$ROOT_DIR/bin/ledgerbol-verify" --decisions 2>&1)"
            rc=$?
            set -e
            if [ "$rc" -eq 0 ]; then echo "FAIL: --decisions missed resealed wrong-payee forgery"; exit 1; fi
        )

        # Negative Control 2: Refusal (E016) turned into a posting (resealed)
        cp -a negbase neg-nsf
        (
            cd neg-nsf
            cp -a master/inbox.g0002 real.inbox.g0002
            rm -f master/*.g0002
            # Build a forged g0002 where XFR-NSF was changed to 10.00 so it posted instead of E016
            cp control.g0001.bak master/control.dat
            sed 's/XFR-NSF|XFR|20000001|20000002| |500.00/XFR-NSF|XFR|20000001|20000002| |10.00/' r2-real.pipe > r2-forged.pipe
            "$ROOT_DIR/bin/ledgerbol-inbox" BUILD r2-forged.pipe inbox/RESEARCHER.txn >/dev/null
            "$ROOT_DIR/bin/ledgerbol-batch" 20261203 >/dev/null
            mv real.inbox.g0002 master/inbox.g0002
            reseal_mf_v4 0002
            "$ROOT_DIR/bin/ledgerbol-verify" >/dev/null
            set +e
            "$ROOT_DIR/bin/ledgerbol-verify" --decisions >/dev/null 2>&1
            rc=$?
            set -e
            if [ "$rc" -eq 0 ]; then echo "FAIL: --decisions missed resealed refusal-to-posting forgery"; exit 1; fi
        )

        # Negative Control 3: Hold (H001) dropped into direct posting (resealed)
        cp -a negbase neg-hold
        (
            cd neg-hold
            cp -a master/inbox.g0002 real.inbox.g0002
            rm -f master/*.g0002
            cp control.g0001.bak master/control.dat
            sed 's/XFR-HOLD|XFR|20000001|20000002| |60.00/XFR-HOLD|XFR|20000001|20000002| |40.00/' r2-real.pipe > r2-forged.pipe
            "$ROOT_DIR/bin/ledgerbol-inbox" BUILD r2-forged.pipe inbox/RESEARCHER.txn >/dev/null
            "$ROOT_DIR/bin/ledgerbol-batch" 20261203 >/dev/null
            mv real.inbox.g0002 master/inbox.g0002
            reseal_mf_v4 0002
            "$ROOT_DIR/bin/ledgerbol-verify" >/dev/null
            set +e
            "$ROOT_DIR/bin/ledgerbol-verify" --decisions >/dev/null 2>&1
            rc=$?
            set -e
            if [ "$rc" -eq 0 ]; then echo "FAIL: --decisions missed resealed dropped-hold forgery"; exit 1; fi
        )

        # Negative Control 4: Tampered line inside master/inbox.g0002 (resealed manifest) -> TXN SHA-256 mismatch
        cp -a negbase neg-inb-tamper
        (
            cd neg-inb-tamper
            sed 's/REAL PAYEE 20000002/FAKE PAYEE 20000002/' master/inbox.g0002 > master/inbox.g0002.new
            mv master/inbox.g0002.new master/inbox.g0002
            reseal_mf_v4 0002
            "$ROOT_DIR/bin/ledgerbol-verify" >/dev/null
            set +e
            out="$("$ROOT_DIR/bin/ledgerbol-verify" --decisions 2>&1)"
            rc=$?
            set -e
            if [ "$rc" -eq 0 ]; then echo "FAIL: --decisions missed tampered inbox.g0002"; exit 1; fi
            grep -q 'INBOX_TXN_SHA256_MISMATCH' <<< "$out" || { echo "FAIL: expected INBOX_TXN_SHA256_MISMATCH, got: $out"; exit 1; }
        )

        # Negative Control 5: Reordered agents inside master/inbox.g0002 (resealed manifest)
        cp -a negbase neg-inb-order
        (
            cd neg-inb-order
            python3 - <<'PY'
import pathlib
p = pathlib.Path("master/inbox.g0002")
lines = p.read_text().splitlines()
hdr = lines[0]
end = lines[-1]
secs = []
cur = []
for l in lines[1:-1]:
    if l.startswith("INBOX-FILE|"):
        cur = [l]
    elif l.startswith("INBOX-FILE-END|"):
        cur.append(l)
        secs.append(cur)
        cur = []
    else:
        cur.append(l)
assert len(secs) == 2
p.write_text("\n".join([hdr] + secs[1] + secs[0] + [end]) + "\n")
PY
            reseal_mf_v4 0002
            "$ROOT_DIR/bin/ledgerbol-verify" >/dev/null
            set +e
            out="$("$ROOT_DIR/bin/ledgerbol-verify" --decisions 2>&1)"
            rc=$?
            set -e
            if [ "$rc" -eq 0 ]; then echo "FAIL: --decisions missed reordered agents in inbox.g0002"; exit 1; fi
            grep -q 'INBOX_AGENT_ORDER_OR_DUPLICATE' <<< "$out" || { echo "FAIL: expected INBOX_AGENT_ORDER_OR_DUPLICATE, got: $out"; exit 1; }
        )

        # Negative Control 6: Truncated master/inbox.g0002 (missing INBOX-END, resealed manifest)
        cp -a negbase neg-inb-trunc
        (
            cd neg-inb-trunc
            head -n -1 master/inbox.g0002 > master/inbox.g0002.new
            mv master/inbox.g0002.new master/inbox.g0002
            reseal_mf_v4 0002
            "$ROOT_DIR/bin/ledgerbol-verify" >/dev/null
            set +e
            out="$("$ROOT_DIR/bin/ledgerbol-verify" --decisions 2>&1)"
            rc=$?
            set -e
            if [ "$rc" -eq 0 ]; then echo "FAIL: --decisions missed truncated inbox.g0002"; exit 1; fi
            grep -q 'TRUNCATED_INBOX_BUNDLE' <<< "$out" || { echo "FAIL: expected TRUNCATED_INBOX_BUNDLE, got: $out"; exit 1; }
        )

        # Negative Control 7: Un-resealed 1-byte corruption in master/inbox.g0002 -> plain verify AND inquiry MUST FAIL
        cp -a negbase neg-raw-corrupt
        (
            cd neg-raw-corrupt
            sed 's/REAL PAYEE/FAKE PAYEE/' master/inbox.g0002 > master/inbox.g0002.new
            mv master/inbox.g0002.new master/inbox.g0002
            set +e
            out="$("$ROOT_DIR/bin/ledgerbol-verify" 2>&1)"
            rc1=$?
            st_bad="$("$ROOT_DIR/bin/ledgerbol" status 2>&1)"
            set -e
            if [ "$rc1" -eq 0 ]; then echo "FAIL: un-resealed inbox tamper escaped verify"; exit 1; fi
            grep -q 'Manifest INBOX digest mismatch' <<< "$out" || { echo "FAIL: unexpected error: $out"; exit 1; }
            grep -q 'DIGEST_MISMATCH_INBOX' <<< "$st_bad" || { echo "FAIL: status did not report DIGEST_MISMATCH_INBOX: $st_bad"; exit 1; }
        )

        # Negative Control 8: Downgrade from MF-VER|4 (g0001) to MF-VER|3 (g0002) -> MUST FAIL
        cp -a negbase neg-downgrade
        (
            cd neg-downgrade
            python3 - <<'PY'
import pathlib, hashlib
m = pathlib.Path("master")
lines = (m/"manifest.g0002").read_text().splitlines()
kept = [l for l in lines if not l.startswith("MF-SHA|INBOX|") and not l.startswith("MF-SEAL|") and not l.startswith("MF-VER|")]
meta = {l.split("|")[0]: l.split("|")[1] for l in kept if not l.startswith("MF-SHA|")}
shas = [l.split("|")[2] for l in kept if l.startswith("MF-SHA|")]
pre = f"MF-V3|LEDGERBOL-SYNTHETIC-V3|{meta['MF-GEN']}|{meta['MF-DATE']}|{meta['MF-PARENT']}|" + "|".join(shas) + f"|{meta['MF-CHAIN']}"
assert len(pre) == 1147
seal = hashlib.sha256(pre.encode()).hexdigest()
(m/"manifest.g0002").write_text("\n".join(["MF-VER|3"] + kept + [f"MF-SEAL|{seal}"]) + "\n")
PY
            set +e
            out="$("$ROOT_DIR/bin/ledgerbol-verify" 2>&1)"
            rc=$?
            set -e
            if [ "$rc" -eq 0 ]; then echo "FAIL: verifier allowed MF-VER|4 -> MF-VER|3 downgrade"; exit 1; fi
            grep -q 'Manifest version downgrade from 4 to 3' <<< "$out" || { echo "FAIL: unexpected downgrade error: $out"; exit 1; }
        )

        # Negative Control 9: --decisions on pre-v4 (MF-VER|2) ledger -> MUST FAIL closed
        mkdir -p neg-v2/inbox neg-v2/master neg-v2/reports/advice neg-v2/schedules
        (
            cd neg-v2
            "$ROOT_DIR/bin/ledgerbol-init" 20261201 >/dev/null
            "$ROOT_DIR/bin/ledgerbol-batch" 20261202 >/dev/null
            grep -q '^MF-VER|2$' master/manifest.g0001 || { echo "FAIL: default batch did not stay MF-VER|2"; exit 1; }
            set +e
            out="$("$ROOT_DIR/bin/ledgerbol-verify" --decisions 2>&1)"
            rc=$?
            set -e
            if [ "$rc" -eq 0 ]; then echo "FAIL: --decisions accepted MF-VER|2 ledger"; exit 1; fi
            grep -q 'requires MF-VER|4' <<< "$out" || { echo "FAIL: unexpected error: $out"; exit 1; }
        )

        # Negative Control 10: Unsealed MF-VER|4 PQ ledger (non-empty master/pq-keys.g without INBOX-CFG|PQ-KEYS) -> MUST FAIL closed
        cp -a negbase neg-pq-unsealed
        (
            cd neg-pq-unsealed
            printf 'RESEARCHER  |04|%s\n' "$(printf 'a%.0s' {1..64})" > master/pq-keys.g0002
            reseal_mf_v4 0002
            "$ROOT_DIR/bin/ledgerbol-verify" >/dev/null
            set +e
            out="$("$ROOT_DIR/bin/ledgerbol-verify" --decisions 2>&1)"
            rc=$?
            set -e
            if [ "$rc" -eq 0 ]; then echo "FAIL: --decisions accepted unsealed pq-keys.g0002"; exit 1; fi
            grep -q 'PQ_KEYS_EXTRA_ROW' <<< "$out" || { echo "FAIL: expected PQ_KEYS_EXTRA_ROW, got: $out"; exit 1; }
        )

        # --- Part 4: Full PQ auth, RFC 8554 LMS, M-of-N quorum, POLICY|STRICT, revocations & ROT (E040/E041/E043/E045/E046/E047) ---
        mkdir -p pqbank/inbox pqbank/master pqbank/reports/advice pqbank/schedules pqbank/custody
        (
            cd pqbank
            "$ROOT_DIR/bin/ledgerbol-init" 20261201 >/dev/null
            printf 'SEAL-INPUTS|1\n' > schedules/seal-inputs.dat
            printf 'seed-res-lms-test-vector-001-deterministic-key-material\n' > custody/res.seed
            printf 'seed-res-rot-test-vector-002-deterministic-key-material\n' > custody/res2.seed
            printf 'seed-cod-llms-test-vector-003-deterministic-key-material\n' > custody/cod.seed
            printf 'seed-op1-quorum-test-vec-004-deterministic-key-material\n' > custody/op1.seed
            printf 'seed-op2-quorum-test-vec-005-deterministic-key-material\n' > custody/op2.seed
            printf 'seed-op3-quorum-test-vec-006-deterministic-key-material\n' > custody/op3.seed

            "$ROOT_DIR/bin/ledgerbol-pq" KEYGEN-SAFE custody/res.seed  custody/res.state  05 custody/res.pub >/dev/null
            "$ROOT_DIR/bin/ledgerbol-pq" KEYGEN-SAFE custody/res2.seed custody/res2.state 05 custody/res2.pub >/dev/null
            "$ROOT_DIR/bin/ledgerbol-pq" KEYGEN-SAFE custody/cod.seed  custody/cod.state  01 custody/cod.pub L-LMS >/dev/null
            "$ROOT_DIR/bin/ledgerbol-pq" KEYGEN-SAFE custody/op1.seed  custody/op1.state  05 custody/op1.pub >/dev/null
            "$ROOT_DIR/bin/ledgerbol-pq" KEYGEN-SAFE custody/op2.seed  custody/op2.state  01 custody/op2.pub L-LMS >/dev/null
            "$ROOT_DIR/bin/ledgerbol-pq" KEYGEN-SAFE custody/op3.seed  custody/op3.state  01 custody/op3.pub L-LMS >/dev/null

            res_root="$(head -1 custody/res.pub | cut -d'|' -f3)"
            res2_root="$(head -1 custody/res2.pub | cut -d'|' -f3)"
            cod_root="$(head -1 custody/cod.pub | cut -d'|' -f3)"
            op1_root="$(head -1 custody/op1.pub | cut -d'|' -f3)"
            op2_root="$(head -1 custody/op2.pub | cut -d'|' -f3)"
            op3_root="$(head -1 custody/op3.pub | cut -d'|' -f3)"

            printf 'RESEARCHER  |05|%s\n' "$res_root" >  schedules/pq-keys.dat
            printf 'CODER       |01|%s\n' "$cod_root" >> schedules/pq-keys.dat
            {
                printf 'Q-HDR|02|03\n'
                printf 'Q-KEY|OP-ALPHA    |05|%s\n' "$op1_root"
                printf 'Q-KEY|OP-BETA     |01|%s\n' "$op2_root"
                printf 'Q-KEY|OP-GAMMA    |01|%s\n' "$op3_root"
            } > schedules/quorum.dat
            {
                printf 'POLICY|STRICT\n'
                printf 'LEDGER-ID|LEDGERBOL-SYNTHETIC-V3\n'
                printf 'REQUIRE-V2|Y\n'
                printf 'REQUIRE-TRIPLE-HASH|Y\n'
            } > schedules/pq-policy.dat

            # Night 1 (g0001):
            # - RESEARCHER: valid RFC 8554 v2 LMS signature (passes)
            # - CODER: v1 downgrade rejected (E047)
            # - REVIEWER: unregistered under POLICY|STRICT rejected (E047)
            # - OPERATOR: only 1 of 2 quorum signatures rejected (E041)
            printf 'H|RESEARCHER|1|20261202|20000001\nD|PQ-OK-1|XFR|20000001|20000002|D|10.00|0|NONE|VALID RFC 8554 LMS V2\n' > p.pipe
            "$ROOT_DIR/bin/ledgerbol-inbox" BUILD p.pipe inbox/RESEARCHER.txn >/dev/null
            "$ROOT_DIR/bin/ledgerbol-pq" SIGN-SAFE custody/res.seed custody/res.state 05 RESEARCHER LEDGERBOL-SYNTHETIC-V3 INBOX-BATCH 20261210 inbox/RESEARCHER.txn inbox/RESEARCHER.sig >/dev/null

            printf 'H|CODER|1|20261202|20000002\nD|PQ-DG-1|XFR|20000002|20000001|D|5.00|0|NONE|V1 DOWNGRADE\n' > p.pipe
            "$ROOT_DIR/bin/ledgerbol-inbox" BUILD p.pipe inbox/CODER.txn >/dev/null
            "$ROOT_DIR/bin/ledgerbol-pq" SIGN "seed-cod-llms-test-vector-003-deterministic-key-material" 01 0000 CODER inbox/CODER.txn inbox/CODER.sig >/dev/null

            printf 'H|REVIEWER|1|20261202|20000003\nD|PQ-UNREG|XFR|20000003|20000001|D|5.00|0|NONE|STRICT REJECT\n' > p.pipe
            "$ROOT_DIR/bin/ledgerbol-inbox" BUILD p.pipe inbox/REVIEWER.txn >/dev/null

            printf 'H|OPERATOR|1|20261202|12000000\nD|QRM-FAIL|FRZ|20000003|00000000| |0.00|0|NONE|ONLY 1 SIGNER\n' > p.pipe
            "$ROOT_DIR/bin/ledgerbol-inbox" BUILD p.pipe inbox/OPERATOR.txn >/dev/null
            "$ROOT_DIR/bin/ledgerbol-pq" SIGN-SAFE custody/op1.seed custody/op1.state 05 OP-ALPHA LEDGERBOL-SYNTHETIC-V3 INBOX-BATCH 20261210 inbox/OPERATOR.txn inbox/OPERATOR.sig >/dev/null

            "$ROOT_DIR/bin/ledgerbol-batch" 20261202 >/dev/null
            grep -q 'E047' master/rejects.g0001 || { echo "FAIL: expected E047 in g0001"; exit 1; }
            grep -q 'E041' master/rejects.g0001 || { echo "FAIL: expected E041 in g0001"; exit 1; }
            rm -f inbox/*

            # Night 2 (g0002):
            # - CODER: expired v2 envelope (E046)
            # - RESEARCHER: tampered signature body (E040)
            # - OPERATOR: valid 2-of-3 quorum (OP-ALPHA RFC 8554 + OP-BETA L-LMS) with bad ROT (E043) + valid ROT for RESEARCHER
            printf 'H|CODER|1|20261203|20000002\nD|PQ-EXP-1|XFR|20000002|20000001|D|5.00|0|NONE|EXPIRED V2\n' > p.pipe
            "$ROOT_DIR/bin/ledgerbol-inbox" BUILD p.pipe inbox/CODER.txn >/dev/null
            "$ROOT_DIR/bin/ledgerbol-pq" SIGN-SAFE custody/cod.seed custody/cod.state 01 CODER LEDGERBOL-SYNTHETIC-V3 INBOX-BATCH 20261202 inbox/CODER.txn inbox/CODER.sig >/dev/null

            printf 'H|RESEARCHER|2|20261203|20000001\nD|PQ-BAD-SIG|XFR|20000001|20000002|D|7.00|0|NONE|FORGED SIG\n' > p.pipe
            "$ROOT_DIR/bin/ledgerbol-inbox" BUILD p.pipe inbox/RESEARCHER.txn >/dev/null
            "$ROOT_DIR/bin/ledgerbol-pq" SIGN-SAFE custody/res.seed custody/res.state 05 RESEARCHER LEDGERBOL-SYNTHETIC-V3 INBOX-BATCH 20261210 inbox/RESEARCHER.txn inbox/RESEARCHER.sig >/dev/null
            sed '0,/SIG-LMS|/{s/SIG-LMS|./SIG-LMS|z/}' inbox/RESEARCHER.sig > inbox/RESEARCHER.sig.bad
            mv inbox/RESEARCHER.sig.bad inbox/RESEARCHER.sig

            {
                printf 'H|OPERATOR|1|20261203|12000000\n'
                printf 'D|ROT-BAD|ROT|20000001|00000000| |0.00|99|NONE|%s\n' "$res2_root"
                printf 'D|ROT-OK|ROT|20000001|00000000| |0.00|5|NONE|%s\n' "$res2_root"
            } > p.pipe
            "$ROOT_DIR/bin/ledgerbol-inbox" BUILD p.pipe inbox/OPERATOR.txn >/dev/null
            "$ROOT_DIR/bin/ledgerbol-pq" SIGN-SAFE custody/op1.seed custody/op1.state 05 OP-ALPHA LEDGERBOL-SYNTHETIC-V3 INBOX-BATCH 20261210 inbox/OPERATOR.txn inbox/OPERATOR.sig >/dev/null
            "$ROOT_DIR/bin/ledgerbol-pq" SIGN-SAFE custody/op2.seed custody/op2.state 01 OP-BETA  LEDGERBOL-SYNTHETIC-V3 INBOX-BATCH 20261210 inbox/OPERATOR.txn inbox/OPERATOR.sig APPEND >/dev/null

            "$ROOT_DIR/bin/ledgerbol-batch" 20261203 >/dev/null
            grep -q 'E046' master/rejects.g0002 || { echo "FAIL: expected E046 in g0002"; exit 1; }
            grep -q 'E040' master/rejects.g0002 || { echo "FAIL: expected E040 in g0002"; exit 1; }
            grep -q 'E043' master/rejects.g0002 || { echo "FAIL: expected E043 in g0002"; exit 1; }
            rm -f inbox/*

            # Night 3 (g0003):
            # - Revoke CODER key root in schedules/revoked.dat -> CODER gets E045
            # - RESEARCHER signs seq=1 leaf=0 under newly rotated key res2_root -> posts cleanly!
            printf 'REV-ROOT|%s\n' "$cod_root" > schedules/revoked.dat
            printf 'H|CODER|1|20261204|20000002\nD|PQ-REV-1|XFR|20000002|20000001|D|4.00|0|NONE|REVOKED ROOT\n' > p.pipe
            "$ROOT_DIR/bin/ledgerbol-inbox" BUILD p.pipe inbox/CODER.txn >/dev/null

            printf 'H|RESEARCHER|1|20261204|20000001\nD|PQ-ROT-OK|XFR|20000001|20000002|D|12.00|0|NONE|POST ROTATION LEAF 0\n' > p.pipe
            "$ROOT_DIR/bin/ledgerbol-inbox" BUILD p.pipe inbox/RESEARCHER.txn >/dev/null
            "$ROOT_DIR/bin/ledgerbol-pq" SIGN-SAFE custody/res2.seed custody/res2.state 05 RESEARCHER LEDGERBOL-SYNTHETIC-V3 INBOX-BATCH 20261210 inbox/RESEARCHER.txn inbox/RESEARCHER.sig >/dev/null

            "$ROOT_DIR/bin/ledgerbol-batch" 20261204 >/dev/null
            grep -q 'E045' master/rejects.g0003 || { echo "FAIL: expected E045 in g0003"; exit 1; }
            rm -f inbox/*

            # Night 4 (g0004): Period-end close carries forward pq-keys.g under MF-VER|4
            "$ROOT_DIR/bin/ledgerbol-close" 20261204 >/dev/null

            # Delete ALL live inbox/, schedules/, and custody/: --decisions MUST pass purely from master/!
            rm -rf inbox/* schedules/* custody
            "$ROOT_DIR/bin/ledgerbol-verify" --decisions >/dev/null
        )

        # Negative Controls 11-12 on PQ bank:
        # NC11: Resealed forged master/pq-keys.g0003 root swap -> plain PASS, --decisions FAIL
        cp -a pqbank neg-pq-root-swap
        (
            cd neg-pq-root-swap
            sed 's/RESEARCHER  |05|./RESEARCHER  |05|f/' master/pq-keys.g0003 > master/pq-keys.g0003.new
            if cmp -s master/pq-keys.g0003 master/pq-keys.g0003.new; then
                sed 's/RESEARCHER  |05|./RESEARCHER  |05|0/' master/pq-keys.g0003 > master/pq-keys.g0003.new
            fi
            mv master/pq-keys.g0003.new master/pq-keys.g0003
            reseal_mf_v4 0003
            "$ROOT_DIR/bin/ledgerbol-verify" >/dev/null
            set +e
            out="$("$ROOT_DIR/bin/ledgerbol-verify" --decisions 2>&1)"
            rc=$?
            set -e
            if [ "$rc" -eq 0 ]; then echo "FAIL: --decisions missed resealed pq-keys.g0003 root forgery"; exit 1; fi
            grep -q 'PQ_KEYS_MISMATCH' <<< "$out" || { echo "FAIL: expected PQ_KEYS_MISMATCH, got: $out"; exit 1; }
        )

        # NC12: Resealed forged INBOX-CFG payload edit in inbox.g0001 -> plain PASS, --decisions FAIL
        cp -a pqbank neg-pq-cfg-tamper
        (
            cd neg-pq-cfg-tamper
            sed 's/C|POLICY|STRICT|/C|REQUIRE-V2|N|/' master/inbox.g0001 > master/inbox.g0001.new
            mv master/inbox.g0001.new master/inbox.g0001
            reseal_mf_v4 0001
            "$ROOT_DIR/bin/ledgerbol-verify" >/dev/null
            set +e
            out="$("$ROOT_DIR/bin/ledgerbol-verify" --decisions 2>&1)"
            rc=$?
            set -e
            if [ "$rc" -eq 0 ]; then echo "FAIL: --decisions missed resealed INBOX-CFG tamper"; exit 1; fi
            grep -q 'INBOX_CFG_SHA256_MISMATCH' <<< "$out" || { echo "FAIL: expected INBOX_CFG_SHA256_MISMATCH, got: $out"; exit 1; }
        )

        # --- Part 5: Full H002 repeating-group hold lifecycle (hold, same-day cross-close, E035, APR, REJ, close) ---
        mkdir -p grpbank/inbox grpbank/master grpbank/reports/advice grpbank/schedules
        (
            cd grpbank
            "$ROOT_DIR/bin/ledgerbol-init" 20261201 >/dev/null
            printf 'REPEAT-HOLD|3\n' > schedules/repeat-hold.dat
            printf 'SEAL-INPUTS|1\n' > schedules/seal-inputs.dat

            # Night 1 (g0001): ROGUE-BOT sends 6x9.00 (H002 -> GRP-0001-001) + 2x7.00 (posted)
            {
                printf 'H|ROGUE-BOT|1|20261202|20000007\n'
                printf 'D|DRIP-0001|XFR|20000007|20000006|D|9.00|0|NONE|SMALL 1\n'
                printf 'D|DRIP-0002|XFR|20000007|20000006|D|9.00|0|NONE|SMALL 2\n'
                printf 'D|DRIP-0003|XFR|20000007|20000006|D|9.00|0|NONE|SMALL 3\n'
                printf 'D|DRIP-0004|XFR|20000007|20000006|D|9.00|0|NONE|SMALL 4\n'
                printf 'D|DRIP-0005|XFR|20000007|20000006|D|9.00|0|NONE|SMALL 5\n'
                printf 'D|DRIP-0006|XFR|20000007|20000006|D|9.00|0|NONE|SMALL 6\n'
                printf 'D|PAIR-0001|XFR|20000007|20000006|D|7.00|0|NONE|TWO OK 1\n'
                printf 'D|PAIR-0002|XFR|20000007|20000006|D|7.00|0|NONE|TWO OK 2\n'
            } > p.pipe
            "$ROOT_DIR/bin/ledgerbol-inbox" BUILD p.pipe inbox/ROGUE-BOT.txn >/dev/null
            "$ROOT_DIR/bin/ledgerbol-batch" 20261202 >/dev/null
            grep -q 'H002' master/rejects.g0001 || { echo "FAIL: expected H002 in grpbank g0001"; exit 1; }
            rm -f inbox/*

            # Night 2 (g0002, same business date 20261202): 2 more x 7.00 pushes day count to 4 > 3 (GRP-0002-001)
            # plus retry of open group member DRIP-0001 (E035)
            {
                printf 'H|ROGUE-BOT|2|20261202|20000007\n'
                printf 'D|PAIR-0003|XFR|20000007|20000006|D|7.00|0|NONE|SAME DAY 3\n'
                printf 'D|PAIR-0004|XFR|20000007|20000006|D|7.00|0|NONE|SAME DAY 4\n'
                printf 'D|DRIP-0001|XFR|20000007|20000006|D|5.00|0|NONE|OPEN GRP MEMBER E035\n'
            } > p.pipe
            "$ROOT_DIR/bin/ledgerbol-inbox" BUILD p.pipe inbox/ROGUE-BOT.txn >/dev/null
            "$ROOT_DIR/bin/ledgerbol-batch" 20261202 >/dev/null
            grep -q 'E035' master/rejects.g0002 || { echo "FAIL: expected E035 on open group member in g0002"; exit 1; }
            rm -f inbox/*

            # Night 3 (g0003): OPERATOR approves GRP-0001-001 (with real PEND-DIGEST) and denies GRP-0002-001
            grp1_dig="$(python3 - <<'PY'
import hashlib, pathlib
for line in pathlib.Path("master/pending.g0002").read_text().splitlines():
    if line.startswith("GRP-0001-001"):
        rec = line.ljust(128).encode("ascii")[:128]
        print(hashlib.sha256(b"PEND-V1|" + rec).hexdigest())
        break
PY
)"
            {
                printf 'H|OPERATOR|1|20261203|12000000\n'
                printf 'D|GRP-0001-001|APR|20000007|20000006| |0.00|0|NONE|%s\n' "$grp1_dig"
                printf 'D|GRP-0002-001|REJ|20000007|20000006| |0.00|0|NONE|DENY PAIR GROUP\n'
            } > p.pipe
            "$ROOT_DIR/bin/ledgerbol-inbox" BUILD p.pipe inbox/OPERATOR.txn >/dev/null
            "$ROOT_DIR/bin/ledgerbol-batch" 20261203 >/dev/null
            rm -f inbox/*

            # Night 4 (g0004): period-end close
            "$ROOT_DIR/bin/ledgerbol-close" 20261203 >/dev/null

            rm -rf inbox/* schedules/*
            "$ROOT_DIR/bin/ledgerbol-verify" --decisions >/dev/null
        )

        # Negative Control 13: Resealed forged master/groups.g0001 member memo edit -> plain PASS, --decisions FAIL
        cp -a grpbank neg-grp-tamper
        (
            cd neg-grp-tamper
            sed 's/SMALL 1/TAMPER1/' master/groups.g0001 > master/groups.g0001.new
            mv master/groups.g0001.new master/groups.g0001
            reseal_mf_v4 0001
            "$ROOT_DIR/bin/ledgerbol-verify" >/dev/null
            set +e
            out="$("$ROOT_DIR/bin/ledgerbol-verify" --decisions 2>&1)"
            rc=$?
            set -e
            if [ "$rc" -eq 0 ]; then echo "FAIL: --decisions missed resealed groups.g0001 member forgery"; exit 1; fi
            grep -q 'GROUPS_MEM_MISMATCH' <<< "$out" || { echo "FAIL: expected GROUPS_MEM_MISMATCH, got: $out"; exit 1; }
        )

        # Negative Control 14: Resealed forged H002 reject suppression (drop H002 row) -> plain PASS, --decisions FAIL
        cp -a grpbank neg-h002-drop
        (
            cd neg-h002-drop
            grep -v 'DRIP-0006' master/rejects.g0001 > master/rejects.g0001.new
            mv master/rejects.g0001.new master/rejects.g0001
            reseal_mf_v4 0001
            "$ROOT_DIR/bin/ledgerbol-verify" >/dev/null
            set +e
            out="$("$ROOT_DIR/bin/ledgerbol-verify" --decisions 2>&1)"
            rc=$?
            set -e
            if [ "$rc" -eq 0 ]; then echo "FAIL: --decisions missed resealed H002 reject drop"; exit 1; fi
            grep -q 'REJECTS_COUNT_MISMATCH' <<< "$out" || { echo "FAIL: expected REJECTS_COUNT_MISMATCH, got: $out"; exit 1; }
        )

        echo "PASS: #36 sealed agent inputs (MF-VER|4 lifecycle, 10-night sim-gen, PQ/quorum/ROT, H002 groups, 14 negative controls)"
    )
    rm -rf "$work"
}

run_tests() {
    # A quiet grep may close its pipe early and fail a successful writer under pipefail.
    # Use a here-string for captured output, or drain a real pipe with grep to /dev/null.
    if grep -nE '[|][[:space:]]*grep[[:space:]]+(-[[:alpha:]]*q|--quiet|--silent)' build.sh; then
        echo "FAIL: quiet grep in a pipeline can cause SIGPIPE"
        exit 1
    fi
    test_audit_planted
    run_phosphor_test
    beside "Standard LMS" run_lms_tests run_lms_vectors
    beside "Witnesses and the Night Shift" run_witness_tests run_night_shift
    beside "Ledgers and tools" run_ledger_corpus run_verdict_tests run_sealed_schedule_tests run_forge_sweep_test run_cli_hardening_tests run_evidence_review_tests run_file_block_tests
    beside "Batch rules" run_reference_tests run_batch_hardening_tests run_approval_tests run_repeat_hold_tests run_sealed_inputs_tests
    for bin_test in bin/test-math bin/test-rounding-drift bin/test-sha256 bin/test-sha512 bin/test-sha3-512 bin/test-negzero bin/test-merkle bin/test-conformance bin/test-pq; do
        if [ -x "$bin_test" ]; then
            echo "=== Running ${bin_test} ==="
            "./${bin_test}"
        fi
    done
    run_batch_tests
    run_security_tests
    run_v2_tests
    run_wave15_tests
    run_wave16_tests
    run_wave17_tests
    run_wave18_tests
    run_wave21_tests
    run_evidence_hardening_tests
    run_recovery_tests
    run_hostile_inbox_tests
    bash tools/check-model-runner.sh
    python3 -B tools/check-reducer.py
    run_model_tests
    run_window_smoke
    run_wave22_tests
    run_wave19_tests
    run_wave20_tests
    run_wave8_ux_tests
    run_v3_pq_htlc_tests
    run_sim_7day
    run_sim_30day
    join_all
}

# A misspelled command must not look like tests that passed
case "${1:-}" in
    ""|build|test|bench|model|window|faults) ;;
    test-v3|test-w8|test-w15|test-w16|test-w17|test-w18|test-w1920|test-w21|test-w22|test-w28|test-w29|test-w30|test-w36) ;;
    *)
        echo "USAGE: ./build.sh [build|test|bench|model|window|faults|test-v3|test-w<number>]" >&2
        echo "Unknown command: $1" >&2
        exit 2 ;;
esac

build_audit
run_audit
build_libs
build_product
build_tests

if [ "${1:-}" = "test" ]; then
    run_tests
    echo "=== ALL CHECKS PASSED ==="
elif [ "${1:-}" = "bench" ]; then
    shift
    run_benchmarks "$@"
    echo "=== BENCHMARKS COMPLETE ==="
elif [ "${1:-}" = "model" ]; then
    shift
    run_model_tests "$@"
    echo "=== MODEL CHECKS PASSED ==="
elif [ "${1:-}" = "window" ]; then
    shift
    bash tools/window.sh "$@"
    echo "=== WINDOW EXPERIMENT COMPLETE ==="
elif [ "${1:-}" = "faults" ]; then
    shift
    run_recovery_tests
    bash tools/faults.sh "$@"
    echo "=== FAULT SIMULATION COMPLETE ==="
elif [ "${1:-}" = "test-v3" ]; then
    run_v3_pq_htlc_tests
    echo "=== V3 CHECKS PASSED ==="
elif [ "${1:-}" = "test-w15" ]; then
    run_wave15_tests
    echo "=== WAVE 15 CHECKS PASSED ==="
elif [ "${1:-}" = "test-w16" ]; then
    run_wave16_tests
    echo "=== WAVE 16 CHECKS PASSED ==="
elif [ "${1:-}" = "test-w17" ]; then
    run_wave17_tests
    echo "=== WAVE 17 CHECKS PASSED ==="
elif [ "${1:-}" = "test-w18" ]; then
    run_wave18_tests
    echo "=== WAVE 18 CHECKS PASSED ==="
elif [ "${1:-}" = "test-w21" ]; then
    run_wave21_tests
    run_evidence_hardening_tests
    echo "=== WAVE 21 CHECKS PASSED ==="
elif [ "${1:-}" = "test-w28" ]; then
    run_approval_tests
    echo "=== WAVE 28 CHECKS PASSED ==="
elif [ "${1:-}" = "test-w30" ]; then
    run_lms_vectors
    run_lms_tests
    echo "=== WAVE 30 CHECKS PASSED ==="
elif [ "${1:-}" = "test-w29" ]; then
    run_witness_tests
    echo "=== WAVE 29 CHECKS PASSED ==="
elif [ "${1:-}" = "test-w22" ]; then
    run_wave22_tests
    echo "=== WAVES 22 & 23 CHECKS PASSED ==="
elif [ "${1:-}" = "test-w1920" ]; then
    run_wave19_tests
    run_wave20_tests
    echo "=== WAVES 19 & 20 CHECKS PASSED ==="
elif [ "${1:-}" = "test-w8" ]; then
    run_wave8_ux_tests
    echo "=== ISSUE #8 UX CHECKS PASSED ==="
elif [ "${1:-}" = "test-w36" ]; then
    run_sealed_inputs_tests
    echo "=== ISSUE #36 SEALED INPUTS CHECKS PASSED ==="
fi
