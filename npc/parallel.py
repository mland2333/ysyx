"""Run RV32I microbench cases in isolated NPC processes."""

import argparse
import csv
import os
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import time

NPC = Path(__file__).resolve().parent
BENCH = NPC / "tests/microbench"
CASES = ("qsort", "queen", "bf", "fib", "sieve", "15pz", "dinic", "lzip", "ssort", "md5")
COUNTERS = ("instructions", "cycles", "branches", "direction_misses", "flushes")
PLACEHOLDER = b"The insert-arg rule in Makefile will insert mainargs here."


def run_case(sim, size, case, image, offset, directory, timeout):
    work = directory / case
    work.mkdir()
    args = f"{size}/{case}".encode().ljust(64, b"\0")
    (work / "microbench.bin").write_bytes(image[:offset] + args + image[offset + 64:])
    start = time.monotonic()
    with (work / "sim.log").open("w") as log:
        subprocess.run([sim, "microbench.bin", "-b", "-p", "--no-replay"],
                       cwd=work, stdout=log, stderr=subprocess.STDOUT,
                       timeout=timeout, check=True)
    elapsed = time.monotonic() - start
    output = (work / "sim.log").read_text(errors="replace")
    if (re.findall(r"^\[([\w]+)\] .*", output, re.M) != [case]
            or not re.search(rf"^\[{case}\].* Passed\.$", output, re.M)
            or "MicroBench PASS" not in output or "HIT GOOD TRAP" not in output):
        raise ValueError("case validation failed")
    inst = re.search(r"^inst_num = (\d+) clk_num = (\d+)$", output, re.M)
    branch = re.search(r"^branch: [^:\n]+:\s*(\d+)\s+(\d+)\s+(\d+)\s+(\d+)$", output, re.M)
    flush = re.search(r"^flush_num = (\d+)$", output, re.M)
    if not (inst and branch and flush):
        raise ValueError("missing NPC performance counters")
    right, false_taken, correct_nt, false_nt = map(int, branch.groups())
    return dict(instructions=int(inst[1]), cycles=int(inst[2]),
                branches=right + false_taken + correct_nt + false_nt,
                direction_misses=false_taken + false_nt, flushes=int(flush[1]),
                wall_s=elapsed)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("sim", type=Path)
    parser.add_argument("--size", choices=("test", "train"), default="test")
    parser.add_argument("--timeout", type=float, help="host seconds per case")
    args = parser.parse_args()
    if args.timeout is not None and args.timeout <= 0:
        parser.error("timeout must be positive")
    sim = args.sim.resolve(strict=True)
    root = NPC / "build/performance/parallel"
    root.mkdir(parents=True, exist_ok=True)
    directory = Path(tempfile.mkdtemp(prefix=f"{args.size}-", dir=root))
    print(f"Results: {directory}", flush=True)
    env = dict(os.environ, AM_HOME=str(NPC.parent / "abstract-machine"))
    prefix = env.get("CROSS_COMPILE", "riscv64-unknown-elf-")
    # Extract the unpatched arguments from the ELF even after an AM 'insert-arg' run.
    with (directory / "build.log").open("w") as log:
        subprocess.run(["make", "-C", BENCH, "ARCH=riscv32-npc",
                        f"CROSS_COMPILE={prefix}", "image"], env=env, stdout=log,
                       stderr=subprocess.STDOUT, check=True)
    template = directory / "template.bin"
    subprocess.run([prefix + "objcopy", "-S", "--set-section-flags", ".bss=alloc,contents",
                    "-O", "binary", BENCH / "build/microbench-riscv32-npc.elf", template],
                   check=True)
    image = template.read_bytes()
    if image.count(PLACEHOLDER.ljust(64, b"\0")) != 1:
        raise ValueError("missing or ambiguous AM mainargs placeholder")
    offset = image.index(PLACEHOLDER)
    results = {}
    errors = {}
    start = time.monotonic()
    with ThreadPoolExecutor(max_workers=len(CASES)) as pool:
        futures = {pool.submit(run_case, sim, args.size, case, image, offset,
                               directory, args.timeout): case for case in CASES}
        for future in as_completed(futures):
            case = futures[future]
            try:
                results[case] = future.result()
                print(f"{case}: PASS ({results[case]['wall_s']:.2f}s)", flush=True)
            except (ValueError, OSError, subprocess.SubprocessError) as exc:
                errors[case] = str(exc)
                print(f"{case}: FAIL ({exc}); see {directory / case / 'sim.log'}", flush=True)
    elapsed = time.monotonic() - start
    fields = ("case", "status", *COUNTERS, "ipc", "direction_accuracy", "wall_s")
    with (directory / "summary.csv").open("w", newline="") as stream:
        writer = csv.DictWriter(stream, fieldnames=fields, lineterminator="\n")
        writer.writeheader()
        if not errors:
            results["TOTAL"] = {k: sum(row[k] for row in results.values()) for k in COUNTERS}
            results["TOTAL"]["wall_s"] = elapsed
        for case in (*CASES, "TOTAL"):
            if case not in results:
                writer.writerow(dict(case=case, status="FAIL"))
                continue
            row = results[case]
            row["ipc"] = row["instructions"] / row["cycles"]
            row["direction_accuracy"] = (1 - row["direction_misses"] / row["branches"]
                                         if row["branches"] else "")
            writer.writerow(dict(case=case, status="PASS", **row))
    archive = NPC / "performance/parallel" / f"{directory.name}.csv"
    archive.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(directory / "summary.csv", archive)
    print(f"Summary: {archive}")
    print(f"{len(CASES) - len(errors)}/{len(CASES)} passed; wall {elapsed:.2f}s")
    if not errors:
        total = results["TOTAL"]
        print(f"cycles {total['cycles']}, instructions {total['instructions']}, "
              f"IPC {total['ipc']:.6f}, branch accuracy {total['direction_accuracy']:.2%}, "
              f"flushes {total['flushes']}")
    return int(bool(errors))


if __name__ == "__main__":
    raise SystemExit(main())
