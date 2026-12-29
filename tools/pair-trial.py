"""Run the frozen 20-comparison paired phase timing trial for issue #45.

All 20 comparisons run sequentially on the same machine so builds never compete
for disk writes. Zero product code is modified: test-only extra work variants
are generated in a temporary directory from src/ledgerbol-batch.cob, checked
with bin/ledgerbol-audit, and compiled with the same GnuCOBOL flags and object
files as build.sh.
"""

import argparse
import csv
import os
import random
import shutil
import subprocess
import tempfile
from dataclasses import dataclass
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BIN = ROOT / "bin"
BUILD = ROOT / "build"
BATCH_SRC = ROOT / "src" / "ledgerbol-batch.cob"
BENCH_SH = ROOT / "tools" / "bench.sh"
REPORT_AWK = ROOT / "tools" / "pair-report.awk"

PHASES = ("LOAD", "INGEST", "POST", "SORT", "INV", "COMMIT")
ORDER_SEED = 20261229

# Short = 200 posted transfers (40 per agent); long = 1,000 posted transfers (200 per agent).
SHORT_PER_AGENT = 40
LONG_PER_AGENT = 200

# Frozen 20-case inventory: 10 identical-build controls (5 short, 5 long) and
# 10 single-phase extra-work cases covering all 6 phases across short and long
# workloads, with committed pure-COBOL SHA256 iteration counts (600, 1000, 1600).
FROZEN_SPEC = (
    ("short", SHORT_PER_AGENT, "NONE", 0),
    ("short", SHORT_PER_AGENT, "NONE", 0),
    ("short", SHORT_PER_AGENT, "NONE", 0),
    ("short", SHORT_PER_AGENT, "NONE", 0),
    ("short", SHORT_PER_AGENT, "NONE", 0),
    ("long", LONG_PER_AGENT, "NONE", 0),
    ("long", LONG_PER_AGENT, "NONE", 0),
    ("long", LONG_PER_AGENT, "NONE", 0),
    ("long", LONG_PER_AGENT, "NONE", 0),
    ("long", LONG_PER_AGENT, "NONE", 0),
    ("short", SHORT_PER_AGENT, "LOAD", 600),
    ("short", SHORT_PER_AGENT, "INGEST", 1000),
    ("short", SHORT_PER_AGENT, "POST", 600),
    ("short", SHORT_PER_AGENT, "SORT", 1000),
    ("short", SHORT_PER_AGENT, "COMMIT", 1600),
    ("long", LONG_PER_AGENT, "LOAD", 1000),
    ("long", LONG_PER_AGENT, "INGEST", 1600),
    ("long", LONG_PER_AGENT, "POST", 1000),
    ("long", LONG_PER_AGENT, "INV", 600),
    ("long", LONG_PER_AGENT, "COMMIT", 1600),
)

WS_MARKER = "01  WS-T-START"
WS_WORK_DECL = """01  WS-TW-I                   USAGE BINARY-LONG UNSIGNED VALUE 0.
01  WS-TW-MODE                PIC X(1) VALUE "M".
01  WS-TW-DATA                PIC X(64) VALUE "PAIR-TRIAL-TEST-ONLY-WORK-UNIT-000000000000000000000000000000000".
01  WS-TW-LEN                 PIC 9(6) COMP-5 VALUE 64.
01  WS-TW-HEX                 PIC X(64) VALUE SPACES.
01  WS-TW-ERR                 PIC 9 VALUE 0.
"""

SUMMARY_COLUMNS = (
    "case_id",
    "workload",
    "per_agent",
    "pairs",
    "planted_phase",
    "work_units",
    "diagnosed_phase",
    "diagnosis_reason",
    "top_phase",
    "top_all_ms",
    "top_ab_ms",
    "top_ba_ms",
    "top_label",
    "correct",
    "false_alarm",
    "unaffected_flagged",
    "order_conflict",
    "wall_all_ms",
    "wall_ab_ms",
    "wall_ba_ms",
    "wall_label",
    "total_all_ms",
    "load_all_ms",
    "ingest_all_ms",
    "post_all_ms",
    "sort_all_ms",
    "inv_all_ms",
    "commit_all_ms",
)


@dataclass(frozen=True)
class Case:
    case_id: str
    workload: str
    per_agent: int
    planted_phase: str
    work_units: int


def frozen_schedule() -> list[Case]:
    """Return the deterministic shuffled 20-case blind schedule."""
    items = list(FROZEN_SPEC)
    rng = random.Random(ORDER_SEED)
    rng.shuffle(items)
    return [
        Case(
            case_id=f"CASE-{idx:02d}",
            workload=workload,
            per_agent=per_agent,
            planted_phase=phase,
            work_units=units,
        )
        for idx, (workload, per_agent, phase, units) in enumerate(items, 1)
    ]


def inject_phase_work(source_text: str, phase: str, work_units: int) -> str:
    """Insert a pure-COBOL SHA256 loop immediately before a phase timestamp."""
    if phase not in PHASES:
        raise ValueError(f"unknown phase: {phase}")
    if not isinstance(work_units, int) or work_units < 1 or work_units > 100000:
        raise ValueError(f"invalid work_units: {work_units}")
    if source_text.count(WS_MARKER) != 1:
        raise RuntimeError("expected exactly one WS-T-START declaration")
    ts_marker = f"    MOVE FUNCTION CURRENT-DATE TO WS-T-{phase}"
    if source_text.count(ts_marker) != 1:
        raise RuntimeError(f"expected exactly one timestamp marker for {phase}")
    modified = source_text.replace(WS_MARKER, WS_WORK_DECL + WS_MARKER, 1)
    modified = modified.replace(
        ts_marker,
        f"    PERFORM TEST-ONLY-PHASE-WORK\n{ts_marker}",
        1,
    )
    paragraph = (
        "\nTEST-ONLY-PHASE-WORK.\n"
        f"    PERFORM VARYING WS-TW-I FROM 1 BY 1 UNTIL WS-TW-I > {work_units}\n"
        '        CALL "SHA256" USING WS-TW-MODE WS-TW-DATA WS-TW-LEN WS-TW-HEX WS-TW-ERR\n'
        "        MOVE WS-TW-HEX TO WS-TW-DATA\n"
        "    END-PERFORM\n"
        "    .\n"
    )
    return modified + paragraph


def find_cobc() -> str:
    found = shutil.which("cobc")
    if found:
        return found
    fallback = Path.home() / ".local" / "gnucobol-3.2" / "bin" / "cobc"
    if fallback.is_file():
        return str(fallback)
    raise RuntimeError("cobc not found in PATH or ~/.local/gnucobol-3.2/bin")


def build_variant(phase: str, work_units: int, build_root: Path) -> Path:
    """Build a test-only ledgerbol-batch binary for (phase, work_units)."""
    if phase == "NONE":
        if work_units != 0:
            raise ValueError("NONE phase must have work_units=0")
        return BIN
    out_dir = build_root / f"variant-{phase}-{work_units}"
    out_dir.mkdir(parents=True, exist_ok=True)
    cob_path = out_dir / "ledgerbol-batch.cob"
    bin_path = out_dir / "ledgerbol-batch"
    if bin_path.is_file():
        return out_dir

    modified = inject_phase_work(BATCH_SRC.read_text(encoding="utf-8"), phase, work_units)
    cob_path.write_text(modified, encoding="utf-8")

    # Enforce the same 7-rule pure-COBOL static auditor on the test-only source.
    manifest = out_dir / "audit.txt"
    manifest.write_text(f"{cob_path}\n", encoding="utf-8")
    audit = subprocess.run(
        [str(BIN / "ledgerbol-audit"), str(manifest)],
        cwd=ROOT,
        capture_output=True,
        text=True,
        check=False,
    )
    if audit.returncode != 0:
        raise RuntimeError(f"auditor failed on {phase} variant:\n{audit.stdout}{audit.stderr}")

    objs = sorted(str(p) for p in BUILD.glob("*.o"))
    if not objs:
        raise RuntimeError("build/*.o missing; run ./build.sh first")
    cmd = [
        find_cobc(),
        "-x",
        "-free",
        "-Wall",
        "-I",
        str(ROOT / "src" / "copy"),
        "-o",
        str(bin_path),
        str(cob_path),
        *objs,
    ]
    res = subprocess.run(cmd, cwd=ROOT, capture_output=True, text=True, check=False)
    if res.returncode != 0:
        raise RuntimeError(f"cobc failed on {phase} variant:\n{res.stderr}")
    for line in res.stderr.splitlines():
        if ".cob:" in line and "warning:" in line.lower():
            raise RuntimeError(f"unexpected COBOL warning in {phase} variant: {line}")
    return out_dir


def parse_report(report_text: str) -> dict:
    """Parse standard tools/pair-report.awk output into structured metrics."""
    rows = {}
    phase_order = []
    diagnosed_phase = "NONE"
    diagnosis_reason = "none"
    for line in report_text.splitlines():
        if line.startswith("PAIR "):
            continue
        if line.startswith("DIAGNOSIS "):
            parts = line.split()
            if len(parts) == 2 and parts[1].startswith("phase="):
                diagnosed_phase = parts[1].split("=", 1)[1]
                diagnosis_reason = "unique-slower"
            elif len(parts) >= 3 and parts[1] == "unresolved":
                diagnosed_phase = "NONE"
                for tok in parts[2:]:
                    if tok.startswith("reason="):
                        diagnosis_reason = tok.split("=", 1)[1]
            else:
                raise RuntimeError(f"unrecognized DIAGNOSIS line: {line}")
            continue
        parts = line.split()
        if len(parts) == 5 and parts[0] in (*PHASES, "TOTAL", "WALL"):
            item = parts[0]
            if item in PHASES:
                phase_order.append(item)
            kv = {}
            for tok in parts[1:4]:
                k, v = tok.split("=", 1)
                kv[k] = float(v)
            rows[item] = {
                "all": kv["all"],
                "AB": kv["AB"],
                "BA": kv["BA"],
                "label": parts[4],
            }
    if len(rows) != 8 or len(phase_order) != 6:
        raise RuntimeError(f"expected 8 rows in pair report, got {len(rows)}")
    return {
        "rows": rows,
        "top_phase": phase_order[0],
        "diagnosed_phase": diagnosed_phase,
        "diagnosis_reason": diagnosis_reason,
    }


def score_case(case: Case, parsed: dict) -> dict:
    """Score a parsed paired phase report against the ground-truth case."""
    rows = parsed["rows"]
    diagnosed = parsed["diagnosed_phase"]
    reason = parsed["diagnosis_reason"]
    unaffected = [
        p for p in PHASES if p != case.planted_phase and rows[p]["label"] != "unresolved"
    ]
    # Order conflict: target phase shifted >= 10 ms in one order but disagreed in the other,
    # or any phase had opposite signs >= 10 ms across AB and BA.
    order_conflict = False
    for p in PHASES:
        ab, ba = rows[p]["AB"], rows[p]["BA"]
        if (ab >= 10 and ba <= -10) or (ab <= -10 and ba >= 10):
            order_conflict = True
    if case.planted_phase == "NONE":
        correct = diagnosed == "NONE" and len(unaffected) == 0
        false_alarm = diagnosed != "NONE" or len(unaffected) > 0
    else:
        correct = diagnosed == case.planted_phase and len(unaffected) == 0
        false_alarm = False

    def fmt(val: float) -> str:
        return str(int(val)) if val == int(val) else f"{val:g}"

    top = parsed["top_phase"]
    return {
        "case_id": case.case_id,
        "workload": case.workload,
        "per_agent": case.per_agent,
        "planted_phase": case.planted_phase,
        "work_units": case.work_units,
        "diagnosed_phase": diagnosed,
        "diagnosis_reason": reason,
        "top_phase": top,
        "top_all_ms": fmt(rows[top]["all"]),
        "top_ab_ms": fmt(rows[top]["AB"]),
        "top_ba_ms": fmt(rows[top]["BA"]),
        "top_label": rows[top]["label"],
        "correct": int(correct),
        "false_alarm": int(false_alarm),
        "unaffected_flagged": len(unaffected),
        "order_conflict": int(order_conflict),
        "wall_all_ms": fmt(rows["WALL"]["all"]),
        "wall_ab_ms": fmt(rows["WALL"]["AB"]),
        "wall_ba_ms": fmt(rows["WALL"]["BA"]),
        "wall_label": rows["WALL"]["label"],
        "total_all_ms": fmt(rows["TOTAL"]["all"]),
        "load_all_ms": fmt(rows["LOAD"]["all"]),
        "ingest_all_ms": fmt(rows["INGEST"]["all"]),
        "post_all_ms": fmt(rows["POST"]["all"]),
        "sort_all_ms": fmt(rows["SORT"]["all"]),
        "inv_all_ms": fmt(rows["INV"]["all"]),
        "commit_all_ms": fmt(rows["COMMIT"]["all"]),
    }


def write_blinded_packet(
    packets_dir: Path,
    case: Case,
    raw_csv_text: str,
    report_text: str,
    wall_text: str,
) -> None:
    """Write blinded reviewer packets with zero ground-truth metadata."""
    for sub in ("raw", "report", "wall"):
        (packets_dir / sub).mkdir(parents=True, exist_ok=True)
    header_comment = (
        f"# {case.case_id} workload={case.workload} per_agent={case.per_agent}\n"
    )
    (packets_dir / "raw" / f"{case.case_id}.csv").write_text(
        raw_csv_text, encoding="utf-8"
    )
    (packets_dir / "report" / f"{case.case_id}.txt").write_text(
        header_comment + report_text, encoding="utf-8"
    )
    (packets_dir / "wall" / f"{case.case_id}.txt").write_text(
        header_comment + wall_text, encoding="utf-8"
    )


def run_case(
    case: Case,
    other_bin: Path,
    pairs: int,
    work_dir: Path,
    packets_dir: Path | None,
) -> tuple[dict, list[str], str]:
    """Run one matched pair comparison via tools/bench.sh pair."""
    case_csv = work_dir / f"{case.case_id}.csv"
    env = os.environ.copy()
    env["BENCH_OTHER_BIN"] = str(other_bin)
    env["BENCH_REPS"] = str(pairs)
    env["BENCH_PAIR_PER_AGENT"] = str(case.per_agent)
    env["BENCH_CSV"] = str(case_csv)
    res = subprocess.run(
        ["bash", str(BENCH_SH), "pair"],
        cwd=ROOT,
        env=env,
        capture_output=True,
        text=True,
        check=False,
    )
    if res.returncode != 0:
        raise RuntimeError(
            f"bench.sh pair failed for {case.case_id}:\n{res.stdout}\n{res.stderr}"
        )

    rep = subprocess.run(
        ["awk", "-v", f"pairs={pairs}", "-f", str(REPORT_AWK), str(case_csv)],
        cwd=ROOT,
        capture_output=True,
        text=True,
        check=True,
    )
    wall = subprocess.run(
        [
            "awk",
            "-v",
            f"pairs={pairs}",
            "-v",
            "wall_only=1",
            "-f",
            str(REPORT_AWK),
            str(case_csv),
        ],
        cwd=ROOT,
        capture_output=True,
        text=True,
        check=True,
    )
    parsed = parse_report(rep.stdout)
    scored = score_case(case, parsed)
    scored["pairs"] = pairs

    raw_text = case_csv.read_text(encoding="utf-8")
    if packets_dir is not None:
        write_blinded_packet(packets_dir, case, raw_text, rep.stdout, wall.stdout)

    raw_rows = [
        f"{case.case_id},{line}"
        for line in raw_text.splitlines()
        if line and not line.startswith("suite,")
    ]
    env_lines = "\n".join(
        line
        for line in res.stdout.splitlines()
        if line.startswith(("HOST:", "TOOL:", "FS:", "TIME:", "LOAD:", "WARNING:", "NOTE:"))
    )
    return scored, raw_rows, env_lines


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--pairs",
        type=int,
        default=20,
        help="even number of pairs per comparison (2..100, default 20)",
    )
    parser.add_argument(
        "--cases",
        type=int,
        default=20,
        help="number of frozen cases to run from the start of the schedule (1..20)",
    )
    parser.add_argument("--summary-csv", type=Path, default=None)
    parser.add_argument("--raw-csv", type=Path, default=None)
    parser.add_argument("--packets-dir", type=Path, default=None)
    parser.add_argument(
        "--list",
        action="store_true",
        help="print the frozen 20-case schedule without running benchmarks",
    )
    args = parser.parse_args()

    if args.pairs < 2 or args.pairs > 100 or args.pairs % 2 != 0:
        raise SystemExit("--pairs must be an even integer from 2 to 100")
    if args.cases < 1 or args.cases > len(FROZEN_SPEC):
        raise SystemExit(f"--cases must be from 1 to {len(FROZEN_SPEC)}")

    schedule = frozen_schedule()[: args.cases]
    if args.list:
        print(f"ORDER_SEED={ORDER_SEED} cases={len(schedule)}")
        for c in schedule:
            print(
                f"{c.case_id} workload={c.workload} per_agent={c.per_agent} "
                f"planted_phase={c.planted_phase} work_units={c.work_units}"
            )
        return

    with tempfile.TemporaryDirectory(prefix="ledgerbol-pair-trial.") as tmp:
        tmp_path = Path(tmp)
        variants_root = tmp_path / "variants"
        variants_root.mkdir()
        variant_cache: dict[tuple[str, int], Path] = {}

        # Pre-build every distinct test-only variant once before timing starts so
        # compiler CPU load never overlaps with benchmark measurements.
        for c in schedule:
            key = (c.planted_phase, c.work_units)
            if key not in variant_cache:
                variant_cache[key] = build_variant(
                    c.planted_phase, c.work_units, variants_root
                )

        summary_rows: list[dict] = []
        all_raw_rows: list[str] = []
        printed_env = False

        for c in schedule:
            scored, raw_rows, env_lines = run_case(
                c,
                variant_cache[(c.planted_phase, c.work_units)],
                args.pairs,
                tmp_path,
                args.packets_dir,
            )
            if not printed_env and env_lines:
                print(env_lines, flush=True)
                printed_env = True
            summary_rows.append(scored)
            all_raw_rows.extend(raw_rows)
            print(
                f"{scored['case_id']} {scored['workload']:5s} planted={scored['planted_phase']:6s} "
                f"units={scored['work_units']:4d} diagnosed={scored['diagnosed_phase']:6s} "
                f"reason={scored['diagnosis_reason']:13s} wall={scored['wall_all_ms']:>4s}({scored['wall_label']}) "
                f"ok={scored['correct']} false_alarm={scored['false_alarm']} "
                f"unaffected={scored['unaffected_flagged']}",
                flush=True,
            )

    if args.summary_csv is not None:
        args.summary_csv.parent.mkdir(parents=True, exist_ok=True)
        with args.summary_csv.open("w", encoding="utf-8", newline="") as fh:
            writer = csv.DictWriter(fh, fieldnames=SUMMARY_COLUMNS)
            writer.writeheader()
            writer.writerows(summary_rows)

    if args.raw_csv is not None:
        args.raw_csv.parent.mkdir(parents=True, exist_ok=True)
        with args.raw_csv.open("w", encoding="utf-8", newline="") as fh:
            fh.write("case_id,suite,arm,rep,item,metric,value\n")
            for row in all_raw_rows:
                fh.write(row + "\n")

    if args.packets_dir is not None:
        key_path = args.packets_dir / "answer-key.csv"
        with key_path.open("w", encoding="utf-8", newline="") as fh:
            writer = csv.DictWriter(
                fh,
                fieldnames=("case_id", "workload", "per_agent", "planted_phase", "work_units"),
            )
            writer.writeheader()
            for c in schedule:
                writer.writerow(
                    {
                        "case_id": c.case_id,
                        "workload": c.workload,
                        "per_agent": c.per_agent,
                        "planted_phase": c.planted_phase,
                        "work_units": c.work_units,
                    }
                )

    identical = [r for r in summary_rows if r["planted_phase"] == "NONE"]
    planted = [r for r in summary_rows if r["planted_phase"] != "NONE"]
    false_alarms = sum(r["false_alarm"] for r in identical)
    localized = sum(r["correct"] for r in planted)
    unaffected_total = sum(r["unaffected_flagged"] for r in summary_rows)
    order_conflicts = sum(r["order_conflict"] for r in summary_rows)
    wall_detected = sum(1 for r in planted if r["wall_label"] == "slower")
    wall_false = sum(1 for r in identical if r["wall_label"] != "unresolved")
    print(
        f"TRIAL SUMMARY cases={len(summary_rows)} identical={len(identical)} "
        f"false_alarms={false_alarms}/{len(identical)} planted={len(planted)} "
        f"localized={localized}/{len(planted)} unaffected_flagged={unaffected_total} "
        f"order_conflicts={order_conflicts} wall_only_detected={wall_detected}/{len(planted)} "
        f"wall_only_false_alarms={wall_false}/{len(identical)} wall_only_localized=0/{len(planted)}"
    )


if __name__ == "__main__":
    main()
