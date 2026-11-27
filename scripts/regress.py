#!/usr/bin/env python3
"""Run the FIFO testbench across many random seeds and summarize results.

Usage: python3 scripts/regress.py --seeds 50 [--txns 1000] [--test all]
Expects the simulator binary at obj_dir/sim (build with `make build`).
"""
import argparse
import re
import subprocess
import sys

COV_RE = re.compile(r"functional coverage: ([\d.]+)%")
CHK_RE = re.compile(r"checks=(\d+) errors=(\d+)")


def run_seed(seed, txns, test):
    cmd = ["./obj_dir/sim", f"+TEST={test}", f"+NUM_TXNS={txns}", f"+verilator+seed+{seed}"]
    out = subprocess.run(cmd, capture_output=True, text=True).stdout
    passed = "TEST PASSED" in out
    cov = float(COV_RE.search(out).group(1)) if COV_RE.search(out) else 0.0
    checks, errors = map(int, CHK_RE.search(out).groups()) if CHK_RE.search(out) else (0, -1)
    return passed, cov, checks, errors


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--seeds", type=int, default=50)
    ap.add_argument("--txns", type=int, default=1000)
    ap.add_argument("--test", default="all")
    args = ap.parse_args()

    results = []
    for seed in range(1, args.seeds + 1):
        passed, cov, checks, errors = run_seed(seed, args.txns, args.test)
        results.append((seed, passed, cov, checks, errors))
        print(f"seed {seed:3d}: {'PASS' if passed else 'FAIL'}  cov={cov:5.1f}%  "
              f"checks={checks}  errors={errors}")

    n_pass = sum(r[1] for r in results)
    total_checks = sum(r[3] for r in results)
    min_cov = min(r[2] for r in results)
    print("-" * 60)
    print(f"{n_pass}/{len(results)} seeds passed | {total_checks:,} scoreboard checks | "
          f"min coverage {min_cov:.1f}%")
    failing = [r[0] for r in results if not r[1]]
    if failing:
        print("Failing seeds (rerun with `make run SEED=<n>`):", failing)
        sys.exit(1)


if __name__ == "__main__":
    main()
