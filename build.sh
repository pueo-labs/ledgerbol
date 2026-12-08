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
        echo "PASS: ledgerbol-prove verified O(log N) inclusion+solvency and caught 1-cent lie (rc=$rc_mst)"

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

run_tests() {
    test_audit_planted
    run_phosphor_test
    for bin_test in bin/test-math bin/test-rounding-drift bin/test-sha256 bin/test-negzero bin/test-merkle bin/test-conformance bin/test-pq; do
        if [ -x "$bin_test" ]; then
            echo "=== Running ${bin_test} ==="
            "./${bin_test}"
        fi
    done
    run_batch_tests
    run_security_tests
    run_v2_tests
    run_v3_pq_htlc_tests
    run_sim_7day
    run_sim_30day
}

build_audit
run_audit
build_libs
build_product
build_tests

if [ "${1:-}" = "test" ]; then
    run_tests
    echo "=== ALL CHECKS PASSED ==="
elif [ "${1:-}" = "test-v3" ]; then
    run_v3_pq_htlc_tests
    echo "=== V3 CHECKS PASSED ==="
fi
