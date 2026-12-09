#!/usr/bin/env python3
"""Real process fault injection against production Swift journal code, on Linux/macOS."""
import json
import signal
import subprocess
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
TIMEOUT = 20

def require(condition, message):
    if not condition:
        raise RuntimeError(message)

def main():
    with tempfile.TemporaryDirectory(prefix="g-stress-") as directory:
        root = Path(directory)
        worker = root / "worker"
        sources = ["AlarmRecord.swift", "GTimeEngine.swift", "AlarmTone.swift", "AlarmCountdownPolicy.swift",
                   "AlarmJournal.swift", "JournalRecovery.swift"]
        subprocess.run(["swiftc", "-swift-version", "6", "-O",
                        *[str(ROOT / "Sources/GAlarmCore" / name) for name in sources],
                        str(ROOT / "scripts/stress-worker.swift"), "-o", str(worker)],
                       check=True, timeout=180)
        children = []

        def start(*args):
            p = subprocess.Popen([str(worker), *map(str, args)], stdout=subprocess.PIPE,
                                 stderr=subprocess.PIPE, text=True)
            children.append(p)
            return p

        def finish(p, expected=(0,)):
            out, err = p.communicate(timeout=TIMEOUT)
            require(p.returncode in expected, f"worker exit {p.returncode}: {out} {err}")
            return p.returncode, out.strip()

        def run(*args, expected=(0,)):
            return finish(start(*args), expected)

        def ready(path, process):
            deadline = time.monotonic() + TIMEOUT
            while not path.exists():
                require(process.poll() is None, "worker exited before ready marker")
                require(time.monotonic() < deadline, "ready timeout")
                time.sleep(0.002)

        def kill(p):
            require(p.poll() is None, "worker unexpectedly exited before fault injection")
            p.kill()
            finish(p, (-signal.SIGKILL,))

        try:
            # Eight rounds with eight independent OS processes competing for the
            # same base snapshot; exactly one may commit, all others fail closed.
            for round_no in range(8):
                case = root / f"concurrent-{round_no}"
                case.mkdir()
                archive, gate = case / "archive.json", case / "go"
                run("seed", archive)
                processes = []
                for i in range(8):
                    marker = case / f"ready-{i}"
                    p = start("contend", archive, f"winner-{i}", marker, gate)
                    processes.append((i, marker, p))
                for _, marker, p in processes:
                    ready(marker, p)
                gate.touch()
                winners = [i for i, _, p in processes if finish(p, (0, 20, 21))[0] == 0]
                require(len(winners) == 1, f"expected one winner, got {winners}")
                run("check-winner", archive, f"winner-{winners[0]}")
            print("G STRESS PROCESS: 64 independent writer attempts; 8 winners; 56 rejections", flush=True)

            # Confirm a real SIGKILL releases the cooperative lock without
            # changing the archive. A new process must be able to commit.
            for round_no in range(8):
                case = root / f"lock-{round_no}"
                case.mkdir()
                archive, marker, gate = case / "archive.json", case / "held", case / "go"
                run("seed", archive)
                original = archive.read_bytes()
                holder = start("hold-lock", archive, marker)
                ready(marker, holder)
                gate.touch()
                run("contend", archive, "blocked", case / "blocked", gate, expected=(20,))
                require(archive.read_bytes() == original, "archive modified under held lock")
                kill(holder)
                require(archive.read_bytes() == original, "archive modified by killed lock holder")
                run("contend", archive, "after-kill", case / "next", gate)
                run("check-winner", archive, "after-kill")
            print("G STRESS PROCESS: 8 confirmed SIGKILL lock-release trials", flush=True)

            # Race the actual atomic write with SIGKILL. This samples boundaries;
            # it does not claim that a kill landed inside a particular syscall.
            killed = old = new = 0
            for i in range(16):
                case = root / f"write-{i}"
                case.mkdir()
                archive, marker = case / "archive.json", case / "ready"
                run("seed", archive)
                p = start("race-write", archive, marker)
                ready(marker, p)
                time.sleep([0, 0.002, 0.010, 0.030][i % 4])
                if p.poll() is None:
                    p.kill()
                code, _ = finish(p, (0, -signal.SIGKILL))
                killed += code == -signal.SIGKILL
                _, result = run("check-race", archive)
                require(result in ("OLD", "NEW"), "unexpected archive after write race")
                old += result == "OLD"
                new += result == "NEW"
            require(old + new == 16, "missing write-race outcomes")
            print(f"G STRESS PROCESS: 16 write races; confirmed kills={killed}; old={old}; new={new}", flush=True)

            # Crash after mock cancellation is durably applied but before the
            # resulting journal is committed. Restart must not cancel twice.
            for i in range(8):
                case = root / f"recovery-{i}"
                case.mkdir()
                archive, state, marker = case / "archive.json", case / "system.json", case / "cancelled"
                run("seed-pending", archive, state)
                pending = archive.read_bytes()
                p = start("recover-kill", archive, state, marker)
                ready(marker, p)
                kill(p)
                require(archive.read_bytes() == pending, "pending journal changed before confirmed commit")
                run("check-pending", archive, state)
                run("recover", archive, state)
                run("recover", archive, state)
            print("G STRESS PROCESS: 8 confirmed post-cancellation SIGKILL recoveries; no repeated cancellation; unknown ID preserved (mock system)", flush=True)
        finally:
            for p in children:
                if p.poll() is None:
                    p.kill()
                p.communicate(timeout=TIMEOUT)

if __name__ == "__main__":
    main()
