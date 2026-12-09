#!/usr/bin/env python3
"""Fail the build on any engine error emitted while the game draws.

A rejected polygon or a broken shader does not crash and does not change any
game state: it prints one ERROR per frame and the element silently never
appears. State tests (hp, counters, arrays) cannot see that class of bug, so
this runs a draw-heavy scene headless and treats every ERROR block on stderr as
a failure.

    python tools/error_scan.py
    python tools/error_scan.py --project . --script tests/draw_scan.gd --show 3

Exit code 0 = clean, 1 = errors found or the run never reached its end marker.
"""

from __future__ import annotations

import argparse
import glob
import os
import re
import subprocess
import sys
from collections import OrderedDict
from pathlib import Path

HEADER = re.compile(r"^(ERROR|SCRIPT ERROR|SHADER ERROR|USER ERROR|WARNING):\s*(.*)$")
CONT = re.compile(r"^(\s{3,}\S|\s{7,}\[)")
MARKER = "DRAW_SCAN done"

# Godot is chatty about things that are not defects on a headless Pi.
BENIGN = (
    "Attempt to open the file at path",
    "Condition \"!is_inside_tree()\"",
)


def find_godot(explicit: str | None) -> str:
    for candidate in (explicit, os.environ.get("GODOT_PATH"), "godot", "godot4"):
        if not candidate:
            continue
        if Path(candidate).is_file() and os.access(candidate, os.X_OK):
            return candidate
        on_path = subprocess.run(
            ["bash", "-lc", f"command -v {candidate}"], capture_output=True, text=True
        ).stdout.strip()
        if on_path:
            return on_path
    # a hand-unpacked download (the usual Pi layout) and the system locations
    for pattern in ("~/godot/Godot_v*", "/usr/local/bin/godot*", "/usr/bin/godot"):
        for match in sorted(glob.glob(os.path.expanduser(pattern)), reverse=True):
            if os.path.isfile(match) and os.access(match, os.X_OK):
                return match
    sys.exit("error: no Godot binary found (set GODOT_PATH or --godot)")


def parse(text: str) -> "OrderedDict[tuple[str, str], dict]":
    groups: "OrderedDict[tuple[str, str], dict]" = OrderedDict()
    block: dict | None = None
    for raw in text.splitlines():
        match = HEADER.match(raw)
        if match:
            kind, message = match.group(1), match.group(2).strip()
            block = {"kind": kind, "message": message, "location": "", "raw": [raw]}
            key = (kind, message)
            entry = groups.get(key)
            if entry is None:
                groups[key] = {"kind": kind, "message": message, "location": "", "raw": [raw], "count": 1, "block": block}
            else:
                entry["count"] += 1
            continue
        if block is not None and CONT.match(raw):
            block["raw"].append(raw)
            entry = groups.get((block["kind"], block["message"]))
            if entry is not None:
                entry["raw"].append(raw)
                if not entry["location"] and raw.strip().startswith("at:"):
                    entry["location"] = raw.strip()[3:].strip()
            continue
        block = None
    return groups


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--project", default=".")
    ap.add_argument("--script", default="tests/draw_scan.gd")
    ap.add_argument("--godot", default=None)
    ap.add_argument("--timeout", type=float, default=180.0)
    ap.add_argument("--show", type=int, default=8, help="how many raw lines to print per group")
    args = ap.parse_args()

    project = Path(args.project).resolve()
    if not (project / "project.godot").is_file():
        sys.exit(f"error: not a Godot project: {project}")
    binary = find_godot(args.godot)

    env = dict(os.environ)
    env["GODOT_DEV_BRIDGE_DISABLE"] = "1"  # never hold a port during a scan
    env.setdefault("LIBGL_ALWAYS_SOFTWARE", "1")

    cmd = [binary, "--headless", "--path", str(project), "--script", args.script]
    try:
        run = subprocess.run(cmd, capture_output=True, text=True, timeout=args.timeout, env=env)
    except subprocess.TimeoutExpired:
        print(f"FAIL  the scan did not finish in {args.timeout:.0f}s")
        return 1

    finished = MARKER in run.stdout
    groups = parse(run.stderr)
    actionable = {
        key: entry
        for key, entry in groups.items()
        if not any(b in entry["message"] for b in BENIGN)
    }
    warned = {
        key: entry for key, entry in groups.items() if key[0] == "WARNING"
    }

    for key, entry in actionable.items():
        if key[0] == "WARNING":
            continue
        print(f"\n{entry['kind']}: {entry['message']}")
        if entry["location"]:
            print(f"  at: {entry['location']}")
        print(f"  seen {entry['count']}x")
        for line in entry["raw"][: args.show]:
            print("   ", line.strip())

    errors = [e for e in actionable.values() if e["kind"] != "WARNING"]
    prints = [
        line for line in run.stdout.splitlines()
        if line.startswith(("DRAW_SCAN", "PASS", "FAIL")) or "passed," in line
    ]

    print()
    if not finished:
        print("FAIL  the run never reached the end marker — it crashed or hung")
        print("      stdout:", " | ".join(prints[-3:]) or "(empty)")
        return 1
    if errors:
        total = sum(e["count"] for e in errors)
        print(f"FAIL  {len(errors)} distinct engine error(s), {total} occurrence(s)")
        print("      a repeating error is a per-frame error: that element never draws")
        return 1

    print(f"PASS  no engine errors ({len(warned)} warning group(s) ignored)")
    for line in prints[-2:]:
        print("      ", line)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
