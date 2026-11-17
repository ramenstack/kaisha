"""Kaisha performance audit against the PRD §7 budgets — fully isolated from the real ~/.claude.

    python3 -I -B scripts/perf/audit.py --app path/to/Kaisha.app [--minutes 10] [--sessions 16]
                                        [--rate 50] [--hidden-minutes 2] [--out report.json]

What it does (temp KAISHA_HOME / KAISHA_CLAUDE_ROOT under /tmp, a fake `gh`, no network):
  1. Status line: runs an original status line command directly and through the wrapper,
     and reports the added latency.
  2. Cold launch: launches the app 3 times and times exec → first office frame.
  3. Load (panel visible): `--sessions` live fake sessions (sleep processes with registry
     entries) get hook events through the real `kaisha-bridge hook` at `--rate` events/s in
     total, for `--minutes`; two more zero-config sessions flip their registry status every 8 s.
     A session's events are at least 0.12 s apart and each PermissionRequest is held 0.5 s, as a
     person would before answering. Measures hook → sprite and registry → sprite latency (from
     the app's KAISHA_PERF_TRACE probe; an event whose sprite never showed counts as a miss),
     bridge wall time, dropped needs-you events, CPU and peak RSS. Only 12 desks are drawn, so
     sprite latency covers the seated sessions; needs-you drops are checked for all of them.
  4. Typical office (panel shown): 2 events/s for `--typical-minutes`; CPU and RSS. This is the
     "visible" CPU budget; the stress phase's CPU is reported too (no PRD budget for it).
  5. Hidden panel: relaunches with the panel hidden, 1 event/s, and measures CPU and RSS.
Prints a table against every budget and exits 1 if any budget is missed.
"""

import argparse
import concurrent.futures
import json
import math
import os
import shutil
import statistics
import subprocess
import sys
import tempfile
import threading
import time

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
HOOKS = os.path.join(ROOT, "Packages", "KaishaCore", "Tests", "KaishaCoreTests", "Fixtures", "hooks")
WRAPPER = os.path.join(ROOT, "Bridge", "kaisha-statusline.sh")
STATUS_INPUT = os.path.join(ROOT, "Packages", "KaishaCore", "Tests", "KaishaCoreTests", "Fixtures", "statusline",
                            "full.json")

# metric: (p50, p95, p99) in ms — PRD §7.
PERCENTILE_BUDGETS = {
    "hook_to_sprite_ms": (60, 250, 500),
    "registry_to_sprite_ms": (400, 1_500, 3_000),
    "bridge_hook_ms": (8, 25, 60),
    "statusline_added_ms": (10, 30, 80),
}
LIMITS = {  # metric: maximum
    "cold_launch_ms": 1_000,
    "cpu_visible_pct": 5.0,  # typical office (2 events/s), panel shown
    "cpu_hidden_pct": 1.0,
    "rss_peak_mb": 150.0,
    "needs_you_dropped": 0,
}

# Per hook session, a repeating workday: (fixture, tool, expected activity code, hold seconds).
CYCLE = [
    ("PreToolUse", "Read", "reading", 0),
    ("PostToolUse", "Read", "thinking", 0),
    ("PreToolUse", "Edit", "coding", 0),
    ("PostToolUse", "Edit", "thinking", 0),
    ("PreToolUse", "Bash", "running", 0),
    ("PermissionRequest", "Bash", "needsPermission", 0.5),
    ("PostToolUse", "Bash", "thinking", 0),
]


def display_asleep():
    """True when the main display sleeps: windows then draw no frames, so first-frame and
    visible-CPU numbers can't be measured (they're reported as not measured)."""
    try:
        import ctypes
        import ctypes.util
        graphics = ctypes.CDLL(ctypes.util.find_library("CoreGraphics"))
        graphics.CGMainDisplayID.restype = ctypes.c_uint32
        graphics.CGDisplayIsAsleep.argtypes = [ctypes.c_uint32]
        graphics.CGDisplayIsAsleep.restype = ctypes.c_bool
        return bool(graphics.CGDisplayIsAsleep(graphics.CGMainDisplayID()))
    except (OSError, AttributeError):
        return False


def percentile(values, share):
    if not values:
        return None
    ordered = sorted(values)
    rank = math.ceil(share * len(ordered) - 1e-9)  # nearest-rank
    return ordered[max(0, min(len(ordered), rank) - 1)]


def now_ms():
    return time.time() * 1_000


class World:
    """Temp dirs, fake live sessions and a fake gh; cleans everything up."""

    def __init__(self, sessions):
        sessions += 2  # plus two zero-config sessions for the registry measurement
        self.work = tempfile.mkdtemp(prefix="kperf.", dir="/tmp")  # short: the socket path must fit
        self.home = os.path.join(self.work, "h")
        self.claude = os.path.join(self.work, "c")
        self.bin = os.path.join(self.work, "bin")
        for path in (self.home, os.path.join(self.claude, "sessions"), os.path.join(self.claude, "projects"),
                     self.bin):
            os.makedirs(path)
        # A fake gh (no network): created executable for the owner only, just this audit runs it.
        descriptor = os.open(os.path.join(self.bin, "gh"), os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o700)
        with os.fdopen(descriptor, "w", encoding="utf-8") as handle:
            handle.write("#!/bin/sh\necho '[]'\n")
        # Skip the first-run welcome (any version at or above the app's counts as done).
        os.makedirs(os.path.join(self.home, "AppSupport"))
        with open(os.path.join(self.home, "AppSupport", "onboarding.json"), "w", encoding="utf-8") as handle:
            json.dump({"version": 1000, "completedAt": "2026-01-01T00:00:00Z"}, handle)
        self.sleepers = []
        self.sessions = []
        for index in range(sessions):
            sid = f"{index + 1:08x}-0000-4000-8000-{index + 1:012x}"
            process = subprocess.Popen(["/bin/sleep", "3600"])
            self.sleepers.append(process)
            cwd = os.path.join(self.work, f"repo{index:02d}")
            os.makedirs(cwd)
            self.sessions.append({"id": sid, "pid": process.pid, "cwd": cwd, "name": f"Perf {index:02d}"})
            self.write_registry(self.sessions[-1], "busy")

    def write_registry(self, session, status):
        start = subprocess.run(["/bin/ps", "-o", "lstart=", "-p", str(session["pid"])], capture_output=True,
                               text=True, env={"TZ": "UTC", "PATH": "/bin:/usr/bin"}).stdout.strip()
        entry = {"pid": session["pid"], "sessionId": session["id"], "cwd": session["cwd"], "name": session["name"],
                 "status": status, "entrypoint": "cli", "kind": "interactive", "procStart": start,
                 "startedAt": int(time.time() * 1000)}
        path = os.path.join(self.claude, "sessions", f"{session['pid']}.json")
        temp = path + ".tmp"
        with open(temp, "w", encoding="utf-8") as handle:
            json.dump(entry, handle)
        os.replace(temp, path)

    def env(self, trace, extra=None):
        env = {"KAISHA_HOME": self.home, "KAISHA_CLAUDE_ROOT": self.claude, "KAISHA_PERF_TRACE": trace,
               "PATH": f"{self.bin}:/usr/bin:/bin", "HOME": os.environ.get("HOME", "/tmp"),
               "TMPDIR": os.environ.get("TMPDIR", "/tmp")}
        env.update(extra or {})
        return env

    def close(self):
        for process in self.sleepers:
            process.terminate()
        for process in self.sleepers:
            process.wait()
        shutil.rmtree(self.work, ignore_errors=True)


class App:
    def __init__(self, app, world, trace, extra_env=None):
        self.trace = trace
        self.started_ms = now_ms()
        self.process = subprocess.Popen([os.path.join(app, "Contents", "MacOS", "Kaisha")],
                                        env=world.env(trace, extra_env), stdout=subprocess.DEVNULL,
                                        stderr=subprocess.DEVNULL)

    def records(self):
        rows = []
        try:
            with open(self.trace, encoding="utf-8") as handle:
                for line in handle:
                    parts = line.rstrip("\n").split("\t")
                    if len(parts) == 4:
                        rows.append((float(parts[0]), parts[1], parts[2], parts[3]))
        except OSError:
            pass
        return rows

    def first_ms(self, wanted, timeout=15):
        """ms from exec to the first trace row of kind `wanted`."""
        deadline = time.time() + timeout
        while time.time() < deadline:
            for at, kind, _, _ in self.records():
                if kind == wanted:
                    return at - self.started_ms
            time.sleep(0.02)
        return None

    def usage(self):
        """(cpu seconds, rss MB) of the app process."""
        out = subprocess.run(["/bin/ps", "-o", "time=,rss=", "-p", str(self.process.pid)], capture_output=True,
                             text=True).stdout.split()
        if len(out) < 2:
            return None
        seconds = 0.0
        for part in out[0].split(":"):
            seconds = seconds * 60 + float(part)
        return seconds, int(out[1]) / 1024

    def stop(self):
        self.process.terminate()
        try:
            self.process.wait(timeout=10)
        except subprocess.TimeoutExpired:
            self.process.kill()
            self.process.wait()


def hook_payload(kind, tool, session, world):
    with open(os.path.join(HOOKS, f"{kind}.json"), encoding="utf-8") as handle:
        payload = json.load(handle)
    payload["session_id"] = session["id"]
    payload["cwd"] = session["cwd"]
    payload["transcript_path"] = os.path.join(world.claude, "projects", "p", f"{session['id']}.jsonl")
    if kind in ("PreToolUse", "PostToolUse", "PermissionRequest"):
        payload["tool_name"] = tool
        payload["tool_input"] = {"Read": {"file_path": "/tmp/x/README.md"}, "Edit": {"file_path": "/tmp/x/a.swift"},
                                 "Bash": {"command": "swift test"}}[tool]
        payload.pop("tool_response", None)
    return json.dumps(payload).encode()


def send_hook(bridge, payload, home):
    started = now_ms()
    result = subprocess.run([bridge, "hook"], input=payload, capture_output=True,
                            env={"KAISHA_HOME": home, "PATH": "/usr/bin:/bin"})
    return started, now_ms() - started, result.returncode, len(result.stdout)


def sample_usage(app, stop, samples, interval=2.0):
    while not stop.wait(interval):
        value = app.usage()
        if value:
            samples.append((time.time(), *value))


def cpu_percent(samples):
    if len(samples) < 2:
        return None
    (t0, cpu0, _), (t1, cpu1, _) = samples[0], samples[-1]
    return (cpu1 - cpu0) / (t1 - t0) * 100


def run_load(app_path, world, minutes, rate, out_dir):
    trace = os.path.join(out_dir, "trace-load.tsv")
    app = App(app_path, world, trace)
    first_frame = app.first_ms("first-frame", timeout=5 if display_asleep() else 15)
    time.sleep(5)  # let every session take its desk
    bridge = os.path.join(app_path, "Contents", "Helpers", "kaisha-bridge")
    registry_sessions = world.sessions[:2]
    hook_sessions = world.sessions[2:]
    state = {s["id"]: {"step": 0, "ready_at": 0.0} for s in hook_sessions}
    payloads = {}
    sent, registry_changes, bridge_runs = [], [], []
    lock = threading.Lock()
    stop = threading.Event()
    samples = []
    sampler = threading.Thread(target=sample_usage, args=(app, stop, samples), daemon=True)
    sampler.start()

    def fire(session, step):
        kind, tool, code, _ = CYCLE[step]
        key = (session["id"], kind, tool)
        if key not in payloads:
            payloads[key] = hook_payload(kind, tool, session, world)
        started, wall, code_out, stdout_bytes = send_hook(bridge, payloads[key], world.home)
        with lock:
            sent.append((session["id"], code, started))
            bridge_runs.append((wall, code_out, stdout_bytes))

    end = time.time() + minutes * 60
    interval = 1 / rate
    next_tick = time.time()
    next_flip = time.time() + 8
    flip_status = "idle"
    due = 0.0
    with concurrent.futures.ThreadPoolExecutor(max_workers=12) as pool:
        while time.time() < end:
            now = time.time()
            if now >= next_flip:
                for session in registry_sessions:
                    # busy → idle shows the turn-done bow first (4 s), then idle.
                    wanted = ("done", "idle") if flip_status == "idle" else ("thinking",)
                    registry_changes.append((session["id"], wanted, now_ms()))
                    world.write_registry(session, flip_status)
                flip_status = "busy" if flip_status == "idle" else "idle"
                next_flip = now + 8
            # Fire the events due by now (a tick with no ready session carries over), each to the
            # session that has been ready longest.
            due = min(due + 1, 5)
            while due >= 1:
                ready = [session for session in hook_sessions if state[session["id"]]["ready_at"] <= now]
                if not ready:
                    break
                session = min(ready, key=lambda item: state[item["id"]]["ready_at"])
                entry = state[session["id"]]
                step = entry["step"]
                entry["step"] = (step + 1) % len(CYCLE)
                # A session's events are at least 0.12 s apart; needs-you is held longer.
                entry["ready_at"] = now + max(0.12, CYCLE[step][3])
                pool.submit(fire, session, step)
                due -= 1
            next_tick += interval
            delay = next_tick - time.time()
            if delay > 0:
                time.sleep(delay)
    time.sleep(3)
    stop.set()
    sampler.join()
    records = app.records()
    app.stop()
    return analyze_load(records, sent, registry_changes, bridge_runs, samples, first_frame, minutes)


def match(records, kinds, events):
    """Per event (session, code, sent at): ms until the trace first shows that code for that
    session (preferring the earlier `kinds`), before the session's next event with the same code.
    Events never shown count as misses (latency = infinity)."""
    rows = {}
    for at, kind, session, code in records:
        if kind in kinds:
            rows.setdefault(session, []).append((at, kind, code))
    ordered = sorted(events, key=lambda event: event[2])
    bound, next_same = [None] * len(ordered), {}
    for index in range(len(ordered) - 1, -1, -1):
        session, code, at = ordered[index]
        bound[index] = next_same.get((session, code))
        next_same[(session, code)] = at
    latencies, misses = [], 0
    for (session, code, at), limit in zip(ordered, bound):
        wanted = code if isinstance(code, tuple) else (code,)
        found = None
        for kind in kinds:
            hits = [row_at for row_at, row_kind, row_code in rows.get(session, [])
                    if row_kind == kind and row_code in wanted and row_at >= at and (limit is None or row_at < limit)]
            if hits:
                found = min(hits) - at
                break
        if found is None:
            misses += 1
            latencies.append(float("inf"))
        else:
            latencies.append(found)
    return latencies, misses


def analyze_load(records, sent, registry_changes, bridge_runs, samples, first_frame, minutes):
    seated = {session for _, kind, session, _ in records if kind == "sprite"}
    seated_events = [event for event in sent if event[0] in seated]
    hook_latencies, hook_misses = match(records, ["sprite"], seated_events)
    needs_you = [event for event in sent if event[1] == "needsPermission"]
    _, needs_you_dropped = match(records, ["sprite", "snapshot"], needs_you)
    registry_latencies, registry_misses = match(records, ["sprite", "snapshot"], registry_changes)
    walls = [wall for wall, _, _ in bridge_runs]
    return {
        "minutes": minutes,
        "events_sent": len(sent),
        "events_per_second": round(len(sent) / (minutes * 60), 1),
        "seated_hook_sessions": len({event[0] for event in seated_events}),
        "hook_events_measured": len(seated_events),
        "hook_events_missed": hook_misses,
        "needs_you_sent": len(needs_you),
        "needs_you_dropped": needs_you_dropped,
        "registry_changes": len(registry_changes),
        "registry_missed": registry_misses,
        "bridge_nonzero_exits": sum(1 for _, code, _ in bridge_runs if code != 0),
        "bridge_stdout_bytes": sum(size for _, _, size in bridge_runs),
        "first_frame_ms": first_frame,
        "hook_to_sprite_ms": hook_latencies,
        "registry_to_sprite_ms": registry_latencies,
        "bridge_hook_ms": walls,
        "cpu_stress_pct": cpu_percent(samples),
        "rss_peak_mb": max((rss for _, _, rss in samples), default=None),
        "rss_end_mb": samples[-1][2] if samples else None,
    }


def run_steady(app_path, world, minutes, rate, out_dir, name, extra_env=None):
    """CPU and RSS over `minutes` of a calm office: `rate` hook events per second."""
    trace = os.path.join(out_dir, f"trace-{name}.tsv")
    asleep_before = display_asleep()
    app = App(app_path, world, trace, extra_env)
    time.sleep(8)
    bridge = os.path.join(app_path, "Contents", "Helpers", "kaisha-bridge")
    samples = []
    stop = threading.Event()
    sampler = threading.Thread(target=sample_usage, args=(app, stop, samples, 5.0), daemon=True)
    sampler.start()
    end = time.time() + minutes * 60
    step = 0
    sessions = world.sessions[2:]
    while time.time() < end:
        session = sessions[step % len(sessions)]
        kind, tool, _, _ = CYCLE[step % len(CYCLE)]
        send_hook(bridge, hook_payload(kind, tool, session, world), world.home)
        step += 1
        time.sleep(1 / rate)
    stop.set()
    sampler.join()
    app.stop()
    return cpu_percent(samples), max((rss for _, _, rss in samples), default=None), asleep_before or display_asleep()


def cold_launches(app_path, world, out_dir, runs=3):
    """[(exec → first office frame, exec → first live snapshot)] per launch, in ms."""
    times = []
    asleep = display_asleep()
    for index in range(runs):
        asleep = asleep or display_asleep()
        app = App(app_path, world, os.path.join(out_dir, f"trace-launch-{index}.tsv"))
        snapshot = app.first_ms("snapshot")
        frame = None if asleep else app.first_ms("first-frame")
        times.append((frame, snapshot))
        time.sleep(1)
        app.stop()
        time.sleep(1)
    return times, asleep


def statusline_overhead(app_path, runs=200):
    work = tempfile.mkdtemp(prefix="kslp.", dir="/tmp")
    try:
        os.makedirs(os.path.join(work, "bin"))
        shutil.copy(os.path.join(app_path, "Contents", "Helpers", "kaisha-bridge"), os.path.join(work, "bin"))
        original = 'printf "%s" "$(wc -c | tr -d " ")"'
        with open(os.path.join(work, "original-statusline"), "w", encoding="utf-8") as handle:
            handle.write(original)
        with open(STATUS_INPUT, "rb") as handle:
            data = handle.read()
        env = {"KAISHA_HOME": work, "PATH": "/usr/bin:/bin"}
        direct, wrapped = [], []
        for _ in range(runs):
            started = time.perf_counter()
            subprocess.run(["/bin/sh", "-c", original], input=data, capture_output=True, env=env)
            direct.append((time.perf_counter() - started) * 1_000)
            started = time.perf_counter()
            subprocess.run(["/bin/sh", WRAPPER], input=data, capture_output=True, env=env)
            wrapped.append((time.perf_counter() - started) * 1_000)
        base = statistics.median(direct)
        return [value - base for value in wrapped]
    finally:
        shutil.rmtree(work, ignore_errors=True)


def summarize(results):
    rows, failures = [], 0
    for metric, budget in PERCENTILE_BUDGETS.items():
        if metric not in results:
            continue
        values = results.get(metric) or []
        measured = [percentile(values, share) for share in (0.5, 0.95, 0.99)]
        ok = bool(values) and all(m is not None and m <= b for m, b in zip(measured, budget))
        failures += not ok
        shown = " / ".join("—" if m is None else ("miss" if m == float("inf") else f"{m:.0f}") for m in measured)
        rows.append((metric, f"{shown} (n={len(values)})", " / ".join(str(b) for b in budget), ok))
    for metric, limit in LIMITS.items():
        if metric not in results:
            continue
        value = results.get(metric)
        if isinstance(value, str):
            rows.append((metric, value, f"≤ {limit}", None))
            continue
        ok = value is not None and value <= limit
        failures += not ok
        rows.append((metric, "—" if value is None else f"{value:.1f}", f"≤ {limit}", ok))
    width = max(len(row[0]) for row in rows)
    lines = [f"{'metric'.ljust(width)}  measured (p50 / p95 / p99)        budget            result"]
    for metric, measured, budget, ok in rows:
        verdict = "SKIP" if ok is None else "PASS" if ok else "FAIL"
        lines.append(f"{metric.ljust(width)}  {measured.ljust(32)}  {budget.ljust(16)}  {verdict}")
    return "\n".join(lines), failures


def main(argv):
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("--app", required=True)
    parser.add_argument("--minutes", type=float, default=10)
    parser.add_argument("--sessions", type=int, default=16)
    parser.add_argument("--rate", type=float, default=50)
    parser.add_argument("--hidden-minutes", type=float, default=2)
    parser.add_argument("--typical-minutes", type=float, default=2)
    parser.add_argument("--phases", default="statusline,launch,load,typical,hidden",
                        help="comma-separated subset to run (default: all)")
    parser.add_argument("--out", default=None, help="write the full results (JSON) here")
    args = parser.parse_args(argv)
    app_path = os.path.abspath(args.app)
    out_dir = tempfile.mkdtemp(prefix="kperf-out.")
    phases = set(args.phases.split(","))
    results = {"phases": sorted(phases)}
    if "statusline" in phases:
        results["statusline_added_ms"] = statusline_overhead(app_path)
    world = World(args.sessions)
    try:
        if "launch" in phases:
            launches, launch_asleep = cold_launches(app_path, world, out_dir)
            frames = [frame for frame, _ in launches]
            results["cold_launch_runs_ms"] = frames
            results["launch_to_first_snapshot_ms"] = [snapshot for _, snapshot in launches]
            results["cold_launch_ms"] = (
                "not measured (display asleep)" if launch_asleep
                else max(frames) if all(value is not None for value in frames) else None)
        if "load" in phases:
            results.update(run_load(app_path, world, args.minutes, args.rate, out_dir))
        if "typical" in phases:
            cpu, rss, asleep = run_steady(app_path, world, args.typical_minutes, 2, out_dir, "typical")
            results["rss_typical_peak_mb"] = rss
            # With the display asleep (or waking mid-phase) no frames are drawn: not a visible measurement.
            results["cpu_visible_pct"] = f"{cpu:.1f}%, display asleep (no rendering)" if asleep else cpu
        if "hidden" in phases:
            cpu, rss, _ = run_steady(app_path, world, args.hidden_minutes, 1, out_dir, "hidden",
                                     {"KAISHA_PERF_PANEL": "hidden"})
            results["cpu_hidden_pct"], results["rss_hidden_peak_mb"] = cpu, rss
    finally:
        world.close()
    table, failures = summarize(results)
    print(table)
    if "events_sent" in results:
        print(f"\nevents sent {results['events_sent']} ({results['events_per_second']}/s) · seated hook sessions "
              f"{results['seated_hook_sessions']} · measured {results['hook_events_measured']} · never shown "
              f"{results['hook_events_missed']} · needs-you {results['needs_you_sent']} sent, "
              f"{results['needs_you_dropped']} dropped · bridge non-zero exits {results['bridge_nonzero_exits']}, "
              f"stdout bytes {results['bridge_stdout_bytes']} · RSS end {results['rss_end_mb']:.0f} MB · CPU under "
              f"stress {results['cpu_stress_pct']:.1f}%")
    if "launch_to_first_snapshot_ms" in results:
        print("launch → first frame " + ", ".join("—" if v is None else f"{v:.0f}" for v in results["cold_launch_runs_ms"])
              + " ms · → first live snapshot " + ", ".join(f"{v:.0f}" for v in results["launch_to_first_snapshot_ms"] if v)
              + " ms")
    if args.out:
        with open(args.out, "w", encoding="utf-8") as handle:
            json.dump(results, handle, indent=1, default=str)
    shutil.rmtree(out_dir, ignore_errors=True)
    return 1 if failures or results.get("bridge_nonzero_exits") or results.get("bridge_stdout_bytes") else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
