"""Run the fixed 20-field comparison in independent temporary banks."""

import argparse
from concurrent.futures import ThreadPoolExecutor
from statistics import median

import reduce as story

# The order fixes the seed for each probe independently of implementation order.
PROBES = (
    "H-REF",
    "H-PAYER",
    "H-PAYEE",
    "H-CENTS",
    "H-CREATED",
    "H-EXPIRY",
    "H-STATUS",
    "H-OWNER",
    "R-AGENT",
    "R-ROW",
    "R-REF",
    "R-CODE",
    "J-ACCT",
    "J-REF",
    "J-CODE",
    "J-AGENT",
    "J-COUNTER",
    "J-SIGN",
    "J-CENTS",
    "J-SOURCE",
)


def trial(seed):
    probe = PROBES[seed - 1]
    nights = (6, 8, 12, 40)[(seed - 1) % 4]
    log = []
    clean, rows = story.replay(seed, nights, "TRACE", set(story.choices(nights)))
    if clean or rows != 18 * nights + 10:
        raise RuntimeError(f"unexpected clean control for {seed}")
    log.append(f"CLEAN seed={seed} nights={nights} rows={rows}")
    results = []
    for whole in (False, True):
        result = story.reduce_case(seed, nights, probe, whole, log.append)
        target, original, kept, count = result[:4]
        if (
            not target
            or original != rows
            or not 0 < kept <= rows
            or count > story.LIMIT
        ):
            raise RuntimeError(f"invalid reduction for {seed}")
        if results and results[0][0] != target:
            raise RuntimeError(f"different first mismatch for {seed}")
        results.append(result)
    return log, results


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--jobs", type=int, choices=range(1, 7), default=1)
    args = parser.parse_args()
    if len(set(PROBES)) != 20 or set(PROBES) != set(story.FIELDS):
        raise RuntimeError("changed field inventory")
    with ThreadPoolExecutor(max_workers=args.jobs) as pool:
        runs = []
        for log, results in pool.map(trial, range(1, 21)):
            print("\n".join(log), flush=True)
            runs.append(results)
    for i, name in enumerate(("linked", "whole")):
        methods = [pair[i] for pair in runs]
        ratios = [r[1] / r[2] for r in methods]
        print(
            f"SUMMARY {name} cases={len(methods)} median_reduction={median(ratios):.2f}x "
            f"max_replays={max(r[3] for r in methods)} "
            f"median_prefix_s={median(r[4] for r in methods):.3f} "
            f"median_search_s={median(r[5] for r in methods):.3f} "
            f"median_replay_s={median(r[6] for r in methods):.3f}"
        )


if __name__ == "__main__":
    main()
