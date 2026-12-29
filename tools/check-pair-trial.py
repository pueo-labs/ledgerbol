"""Offline controls for the frozen paired phase timing trial (#45).

Verifies schedule integrity, pure-COBOL phase work injection, static auditor
compliance, byte-identical committed seals against bin/ledgerbol-batch, report
scoring, and blinded packet non-leakage. Contains no timing pass/fail gates.
"""

import importlib.util
import os
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SPEC = importlib.util.spec_from_file_location(
    "pair_trial", ROOT / "tools" / "pair-trial.py"
)
trial = importlib.util.module_from_spec(SPEC)
assert SPEC.loader is not None
SPEC.loader.exec_module(trial)


class PairTrialControls(unittest.TestCase):
    def test_frozen_schedule_invariants(self):
        cases = trial.frozen_schedule()
        self.assertEqual(len(cases), 20)
        self.assertEqual(len({c.case_id for c in cases}), 20)
        identical = [c for c in cases if c.planted_phase == "NONE"]
        planted = [c for c in cases if c.planted_phase != "NONE"]
        self.assertEqual(len(identical), 10)
        self.assertEqual(len(planted), 10)
        self.assertEqual(sum(1 for c in identical if c.workload == "short"), 5)
        self.assertEqual(sum(1 for c in identical if c.workload == "long"), 5)
        self.assertEqual(sum(1 for c in planted if c.workload == "short"), 5)
        self.assertEqual(sum(1 for c in planted if c.workload == "long"), 5)
        self.assertTrue(all(c.work_units == 0 for c in identical))
        self.assertTrue(all(c.work_units > 0 for c in planted))
        self.assertEqual({c.planted_phase for c in planted}, set(trial.PHASES))
        # Schedule order is deterministic across repeated calls.
        self.assertEqual(cases, trial.frozen_schedule())

    def test_all_six_phase_injections_pass_auditor(self):
        src = trial.BATCH_SRC.read_text(encoding="utf-8")
        with tempfile.TemporaryDirectory(prefix="ledgerbol-pair-audit.") as tmp:
            tmp_path = Path(tmp)
            for phase in trial.PHASES:
                with self.subTest(phase=phase):
                    mod = trial.inject_phase_work(src, phase, 25)
                    cob = tmp_path / f"batch-{phase}.cob"
                    cob.write_text(mod, encoding="utf-8")
                    man = tmp_path / f"man-{phase}.txt"
                    man.write_text(f"{cob}\n", encoding="utf-8")
                    res = subprocess.run(
                        [str(trial.BIN / "ledgerbol-audit"), str(man)],
                        cwd=ROOT,
                        capture_output=True,
                        text=True,
                        check=False,
                    )
                    self.assertEqual(res.returncode, 0, res.stdout + res.stderr)
                    self.assertIn("violations=0", res.stdout)

    def test_invalid_injection_and_bench_args_fail_closed(self):
        src = trial.BATCH_SRC.read_text(encoding="utf-8")
        with self.assertRaises(ValueError):
            trial.inject_phase_work(src, "UNKNOWN", 10)
        with self.assertRaises(ValueError):
            trial.inject_phase_work(src, "POST", 0)
        with self.assertRaises(ValueError):
            trial.inject_phase_work(src, "POST", 100001)
        for bad_n in ("0", "257", "abc", "-1"):
            env = os.environ.copy()
            env["BENCH_OTHER_BIN"] = str(trial.BIN)
            env["BENCH_REPS"] = "2"
            env["BENCH_PAIR_PER_AGENT"] = bad_n
            res = subprocess.run(
                ["bash", str(trial.BENCH_SH), "pair"],
                cwd=ROOT,
                env=env,
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertEqual(res.returncode, 2, f"bad_n={bad_n}: {res.stderr}")

    def test_compiled_variant_commits_byte_identical_seals_and_blinded_packets(self):
        with tempfile.TemporaryDirectory(prefix="ledgerbol-pair-e2e.") as tmp:
            tmp_path = Path(tmp)
            vdir = trial.build_variant("POST", 10, tmp_path / "variants")
            packets = tmp_path / "packets"
            case = trial.Case(
                case_id="CASE-99",
                workload="short",
                per_agent=10,
                planted_phase="POST",
                work_units=10,
            )
            # bench.sh pair asserts ledgerbol-verify, test-bench-oracle, and exact
            # byte-for-byte equality on master, journal, manifest, control, summary.
            scored, raw_rows, _ = trial.run_case(case, vdir, 2, tmp_path, packets)
            self.assertEqual(scored["case_id"], "CASE-99")
            self.assertEqual(scored["pairs"], 2)
            self.assertEqual(len(raw_rows), 32)
            # Blinded packets must never leak planted_phase or work_units metadata.
            for sub, ext in (("raw", "csv"), ("report", "txt"), ("wall", "txt")):
                body = (packets / sub / f"CASE-99.{ext}").read_text(encoding="utf-8")
                self.assertNotIn("planted_phase", body)
                self.assertNotIn("work_units", body)
            wall_body = (packets / "wall" / "CASE-99.txt").read_text(encoding="utf-8")
            for phase in trial.PHASES:
                self.assertNotIn(f"{phase} ", wall_body)

    def test_scoring_and_order_conflict_detection(self):
        good_report = (
            "PAIR median B minus A (ms), by run order\n"
            "POST all=50 AB=50 BA=50 slower\n"
            "LOAD all=0 AB=0 BA=0 unresolved\n"
            "INGEST all=0 AB=0 BA=0 unresolved\n"
            "SORT all=0 AB=0 BA=0 unresolved\n"
            "INV all=0 AB=0 BA=0 unresolved\n"
            "COMMIT all=0 AB=0 BA=0 unresolved\n"
            "TOTAL all=50 AB=50 BA=50 slower\n"
            "WALL all=49 AB=48 BA=50 slower\n"
            "DIAGNOSIS phase=POST\n"
        )
        parsed = trial.parse_report(good_report)
        planted_case = trial.Case("CASE-01", "short", 40, "POST", 1000)
        scored = trial.score_case(planted_case, parsed)
        self.assertEqual(scored["correct"], 1)
        self.assertEqual(scored["false_alarm"], 0)
        self.assertEqual(scored["unaffected_flagged"], 0)
        self.assertEqual(scored["order_conflict"], 0)

        ident_case = trial.Case("CASE-02", "short", 40, "NONE", 0)
        false_scored = trial.score_case(ident_case, parsed)
        self.assertEqual(false_scored["correct"], 0)
        self.assertEqual(false_scored["false_alarm"], 1)

        conflict_report = good_report.replace(
            "POST all=50 AB=50 BA=50 slower", "POST all=15 AB=40 BA=-10 unresolved"
        ).replace("DIAGNOSIS phase=POST", "DIAGNOSIS unresolved reason=none")
        c_scored = trial.score_case(planted_case, trial.parse_report(conflict_report))
        self.assertEqual(c_scored["correct"], 0)
        self.assertEqual(c_scored["order_conflict"], 1)


if __name__ == "__main__":
    unittest.main()
