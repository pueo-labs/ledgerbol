"""Bounded transfer and hold experiment. No input paths or ledger access."""

import argparse
import re
import shlex
import subprocess
import tempfile
import time
from datetime import date, timedelta
from pathlib import Path

BIN = Path(__file__).resolve().parents[1] / "bin"
# Ordered field names and fixed widths of the actual model projections.
LAYOUTS = {
    "H": (
        ("REF", 12),
        ("PAYER", 8),
        ("PAYEE", 8),
        ("CENTS", 15),
        ("CREATED", 8),
        ("EXPIRY", 8),
        ("STATUS", 1),
        ("OWNER", 12),
    ),
    "R": (("AGENT", 12), ("ROW", 6), ("REF", 12), ("CODE", 4)),
    "J": (
        ("ACCT", 8),
        ("REF", 12),
        ("CODE", 3),
        ("AGENT", 12),
        ("COUNTER", 8),
        ("SIGN", 1),
        ("CENTS", 15),
        ("SOURCE", 4),
    ),
}
FIELDS = tuple(f"{k}-{name}" for k, fields in LAYOUTS.items() for name, _ in fields)
PROBES = ("TRACE", "CAP", "DUP", "BOTH", *FIELDS)
LIMIT = 100


def choices(nights):
    # IDs are (calendar night, slot). Values point to the required parent.
    graph = {(n, s): None for n in range(1, nights + 1) for s in range(5, 21)}
    graph[nights - 1, 1] = None
    graph[nights - 2, 2] = None
    graph[nights, 3] = (nights - 1, 1)
    graph[nights, 4] = (nights - 2, 2)
    return graph


def encode(keep, nights):
    return "".join(
        f"{sum(1 << (20 - s) for s in range(1, 21) if (n, s) in keep):05x}"
        for n in range(1, nights + 1)
    )


def decode(text, nights, graph):
    if not re.fullmatch(f"[0-9a-f]{{{5 * nights}}}", text):
        raise ValueError("invalid fixture width or alphabet")
    keep = {
        key
        for key in graph
        if int(text, 16) & (1 << (20 * (nights - key[0] + 1) - key[1]))
    }
    if encode(keep, nights) != text or any(
        graph[k] and graph[k] not in keep for k in keep
    ):
        raise ValueError("unexpected choice or missing parent")
    return keep


def expected(n, slot):
    if slot <= 4:
        return (
            "CHOICE HLD STORY-H",
            "CHOICE XFR STORY-P",
            "CHOICE CAP STORY-H",
            "CHOICE XFR STORY-P E035",
        )[slot - 1]
    return f"CHOICE XFR X{n:02}{slot + 1:04}"


def one_field(line, prefix, probe):
    family, field = probe.split("-")
    account = "20000001"
    if family == "J":
        account = (
            "20000004"
            if field in ("AGENT", "COUNTER", "SIGN", "SOURCE")
            else "20000002"
        )
    match = re.fullmatch(
        rf"DIFF {prefix} {probe} {account} expected=\[([A-Z0-9 +\-]+)\] actual=\[([A-Z0-9 +\-]+)\]",
        line,
    )
    if not match:
        return False
    layout = LAYOUTS[family]
    length = sum(width for _, width in layout)
    a, b = match.groups()
    # Only the hold's final owner is padded in the record and trimmed for display.
    for text in (a, b):
        if not (length - (11 if family == "H" else 0) <= len(text) <= length):
            return False
    changed = []
    start = 0
    for name, width in layout:
        end = start + width
        if a[start:end] != b[start:end]:
            changed.append(name)
        start = end
    return changed == [field]


def parse(result, prefix, probe, rows):
    lines = [line.rstrip() for line in result.stdout.splitlines()]
    if [line for line in lines if line.startswith("CHOICE ")] != rows:
        raise RuntimeError("missing or changed choice outcome")
    if (
        result.returncode == 0
        and lines
        and lines[:-1] == rows
        and lines[-1].startswith(f"SIM-MODEL PASS {prefix} legs=")
    ):
        return None
    kind = "field" if probe in FIELDS else "balance"
    if (
        result.returncode == 1
        and probe != "TRACE"
        and len(lines) >= 3
        and lines[-3] == f"TEST-ONLY {kind} probe {probe}"
        and lines[-1] == f"SIM-MODEL FAIL {prefix} differences=000001"
        and (
            one_field(lines[-2], prefix, probe)
            if probe in FIELDS
            else re.fullmatch(
                rf"DIFF {prefix} balance 20000001 expected=\[-?\d+\.\d\d\] actual=\[-?\d+\.\d\d\]",
                lines[-2],
            )
        )
        and lines[:-3] == rows
    ):
        return lines[-2]
    raise RuntimeError("unexpected model result\n" + "\n".join(lines[-4:]))


def replay(seed, nights, probe, keep):
    with tempfile.TemporaryDirectory(prefix="ledgerbol-story-", dir="/tmp") as tmp:
        root = Path(tmp)
        inbox = root / "inbox"
        for path in (
            inbox,
            root / "master",
            root / "schedules",
            root / "reports/advice",
        ):
            path.mkdir(parents=True)

        def run(name, *args):
            return subprocess.run(
                [str(BIN / name), *map(str, args)],
                cwd=root,
                timeout=60,
                text=True,
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                check=name != "sim-model",
            )

        run("ledgerbol-init", "20261201")
        count = 0
        for n in range(1, nights + 1):
            for old in inbox.glob("*.txn"):
                old.unlink()
            day = (date(2026, 12, 1) + timedelta(days=n)).strftime("%Y%m%d")
            bits = "".join("1" if (n, s) in keep else "0" for s in range(1, 21))
            rows = [expected(n, s) for s, bit in enumerate(bits, 1) if bit == "1"]
            run("sim-gen", seed, n, day, "inbox", bits)
            count += sum(len(p.read_bytes().splitlines()) for p in inbox.glob("*.txn"))
            run("ledgerbol-batch", day)
            mode = probe if n == nights else "TRACE"
            result = run("sim-model", seed, n, day, "inbox", mode)
            diff = parse(result, f"seed={seed:09} night={n:04}", mode, rows)
        run("ledgerbol-verify")
        return diff, count


def groups(keep, graph, whole):
    if not whole:
        # Try all unlinked transfers first. If one matters, bisect the
        # surviving set after the coarser calendar search.
        linked = {k for k, v in graph.items() if v} | set(graph.values())
        yield keep - linked
    dates = sorted({n for n, _ in keep})
    # Exponential chunks first. Keep all calendar days even for empty inboxes.
    width = len(dates)
    while width:
        for i in range(0, len(dates), width):
            block = set(dates[i : i + width])
            yield {k for k in keep if k[0] in block}
        width //= 2
    if not whole:
        transfers = sorted(keep - linked)
        width = len(transfers) // 2
        while width > 1:
            for i in range(0, len(transfers), width):
                yield set(transfers[i : i + width])
            width //= 2
        for k in sorted(keep):
            yield {k}


def reduce_case(seed, nights, probe, whole=False, emit=print):
    graph = choices(nights)
    keep = set(graph)
    start = time.monotonic()
    target, original = replay(seed, nights, probe, keep)
    prefix_seconds = time.monotonic() - start
    if not target:
        if probe != "TRACE":
            raise RuntimeError("probe did not fire")
        emit(f"CLEAN seed={seed} nights={nights} rows={original}")
        return
    best = original
    seen = {frozenset(keep)}
    for group in groups(keep, graph, whole):
        # The grammar has one level of edges. Dropping a parent always
        # drops its children. A child may disappear without its parent.
        drop = group | {k for k, v in graph.items() if v in group}
        if whole and (drop - group) & keep:
            continue  # Never remove half of another night in the control.
        candidate = keep - drop
        if not group & keep or candidate in seen:
            continue
        if len(seen) >= LIMIT - 2:
            break
        seen.add(frozenset(candidate))
        result, count = replay(seed, nights, probe, candidate)
        if result == target and count < best:
            keep, best = candidate, count
    reduced = time.monotonic()
    fixture = encode(keep, nights)
    check(seed, nights, probe, fixture, target, emit)
    confirmation = (time.monotonic() - reduced) / 2
    emit(
        f"RESULT seed={seed} nights={nights} probe={probe} method={'whole' if whole else 'linked'} "
        f"rows={original} kept={best} replays={len(seen) + 2} prefix_s={prefix_seconds:.3f} "
        f"search_s={reduced - start - prefix_seconds:.3f} replay_s={confirmation:.3f}"
    )
    for key in sorted(keep):
        n, s = key
        parent = graph[key]
        link = f" requires {parent[0]}.{parent[1]}" if parent else ""
        emit(f"{n}.{s} {expected(n, s)}{link}")
    emit(
        shlex.join(
            [
                "python3",
                "tools/reduce.py",
                "check",
                str(seed),
                str(nights),
                probe,
                fixture,
                target,
            ]
        )
    )

    return (
        target,
        original,
        best,
        len(seen) + 2,
        prefix_seconds,
        reduced - start - prefix_seconds,
        confirmation,
    )


def check(seed, nights, probe, fixture, target, emit=print):
    keep = decode(fixture, nights, choices(nights))
    for _ in range(2):
        diff, _ = replay(seed, nights, probe, keep)
        if not diff or diff != target:
            raise RuntimeError("fixture does not reproduce the exact difference")
    emit(f"MATCH twice, test-only {target}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("linked", "whole", "check"))
    parser.add_argument("seed", type=int)
    parser.add_argument("nights", type=int)
    parser.add_argument("probe", choices=PROBES)
    parser.add_argument("fixture", nargs="*")
    args = parser.parse_args()
    if not 0 <= args.seed <= 999999999 or not 3 <= args.nights <= 40:
        parser.error("seed must be 0..999999999 and nights 3..40")
    if args.action == "check" and len(args.fixture) == 2:
        check(args.seed, args.nights, args.probe, *args.fixture)
    elif args.action != "check" and not args.fixture:
        reduce_case(args.seed, args.nights, args.probe, args.action == "whole")
    else:
        parser.error("only check takes a mask and difference")


if __name__ == "__main__":
    main()
