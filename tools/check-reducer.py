"""Offline controls for the bounded transfer and hold experiment."""

import contextlib
import io
import shlex
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import reduce as story


class Controls(unittest.TestCase):
    def test_calendar_and_links(self):
        graph = story.choices(40)
        keep = set(graph)
        self.assertEqual(story.decode(story.encode(keep, 40), 40, graph), keep)
        for missing in ((39, 1), (38, 2)):
            with self.assertRaises(ValueError):
                story.decode(story.encode(keep - {missing}, 40), 40, graph)
        for bad in ("g" * 200, "f" * 200, "1", "0" * 201):
            with self.assertRaises(ValueError):
                story.decode(bad, 40, graph)

    def test_incomplete_or_changed(self):
        prefix = "seed=000000037 night=0006"
        first = f"DIFF {prefix} balance 20000001 expected=[-1060.49] actual=[-1060.50]"
        row = "CHOICE XFR STORY-P E035"
        log = f"{row}\nTEST-ONLY balance probe DUP\n{first}\nSIM-MODEL FAIL {prefix} differences=000001\n"
        for status, text in (
            (124, log),
            (2, log),
            (0, log),
            (1, log.split("SIM-MODEL")[0]),
            (1, log.replace("E035", "E020")),
            (1, log.replace("night=0006", "night=0005")),
            (1, log.replace("000001", "000000")),
            (1, log.replace("probe DUP", "probe CAP")),
            (1, log.replace("20000001", "20000002")),
        ):
            with self.assertRaises(RuntimeError):
                story.parse(
                    subprocess.CompletedProcess([], status, text), prefix, "DUP", [row]
                )
        changes = [(first, 10), (first + " changed", 10)]
        fake = patch.object(story, "replay", side_effect=changes)
        with fake, self.assertRaises(RuntimeError):
            story.check(37, 6, "DUP", story.encode(set(story.choices(6)), 6), first)

    def test_budget(self):
        first = "first"

        def run(seed, nights, probe, keep):
            return (
                first if len(keep) == len(story.choices(nights)) else "changed",
                len(keep),
            )

        with patch.object(story, "replay", side_effect=run) as replay:
            with contextlib.redirect_stdout(io.StringIO()):
                story.reduce_case(37, 40, "BOTH")
            self.assertEqual(replay.call_count, 100)

    def test_invalid_options(self):
        with tempfile.TemporaryDirectory() as tmp:
            for name, option in (("sim-gen", "2" * 20), ("sim-model", "unknown")):
                result = subprocess.run(
                    [str(story.BIN / name), "1", "1", "20261202", "inbox", option],
                    cwd=tmp,
                    capture_output=True,
                    check=False,
                    timeout=5,
                )
                self.assertEqual(result.returncode, 2)
                self.assertEqual(list(Path(tmp).iterdir()), [])

    def test_real_closes_and_printed_fixture(self):
        def cli(*args):
            output = io.StringIO()
            command = patch.object(sys, "argv", ["tools/reduce.py", *args])
            with command, contextlib.redirect_stdout(output):
                story.main()
            return output.getvalue()

        self.assertIn("CLEAN", cli("linked", "37", "6", "TRACE"))
        whole = cli("whole", "37", "6", "BOTH")
        linked = cli("linked", "37", "6", "BOTH")
        self.assertIn("rows=118 kept=64 ", whole)
        self.assertIn("rows=118 kept=10 ", linked)
        self.assertIn("6.3 CHOICE CAP STORY-H requires 5.1", linked)
        self.assertIn("6.4 CHOICE XFR STORY-P E035 requires 4.2", linked)
        match = linked.splitlines()[0]
        self.assertEqual(match, whole.splitlines()[0])
        command = shlex.split(linked.splitlines()[-1])
        self.assertEqual(command[:3], ["python3", "tools/reduce.py", "check"])
        self.assertEqual(match, cli(*command[2:]).strip())


if __name__ == "__main__":
    unittest.main()
