#!/usr/bin/env python3
"""Conservative, allowlisted scope classifier for G Registry rule 8."""
import os
import subprocess
import sys
import unittest
from pathlib import Path

DOCS = frozenset({"G_REGISTRY.md", "AGENTS.md", "README.md", "NATIVE-BUILD.md",
                  "IPHONE-FREE.md", "G-ECOSYSTEM.md"})
MEDIUM = frozenset({"Shared/GDesign.swift", "App/HeaderDots.swift"})
LARGE = frozenset({"Sources/GAlarmCore/GIconCatalog.swift", "Sources/GAlarmCore/GMotion.swift",
                   "Tests/GAlarmCoreTests/GMotionTests.swift"})
NATIVE_ROOT = frozenset({"Package.swift", "project.yml", "codemagic.yaml", "DEVICE-QA.md",
                         "RELEASE-GATE.md", "TEST-RESULTS.txt"})
NATIVE_PREFIX = ("App/", "Shared/", "Sources/", "Tests/", "LiveActivity/", "scripts/")
RANK = {"minor": 0, "medium": 1, "large": 2, "critical": 3}


def classify(changes):
    # Missing or ambiguous history must never silently select a cheap audit.
    if not changes:
        return "critical", True, True
    risk = "minor"
    native = web = False
    for status, path in changes:
        if status in {"A", "M"} and path in DOCS:
            continue
        if status == "M" and path in MEDIUM:
            candidate, native = "medium", True
        elif status == "M" and path in LARGE:
            candidate, native = "large", True
        elif path.startswith("preview/"):
            candidate, web = "critical", True
        elif path in NATIVE_ROOT or path.startswith(NATIVE_PREFIX):
            candidate, native = "critical", True
        else:
            # CI, deletions of policy docs, unknown paths and global config.
            candidate, native, web = "critical", True, True
        risk = max((risk, candidate), key=RANK.__getitem__)
    return risk, native, web


def git(*args):
    return subprocess.check_output(["git", *args])


def collect(base, head):
    if not base or base == "0" * 40 or not head:
        return None
    if subprocess.run(["git", "merge-base", "--is-ancestor", base, head],
                      stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode:
        return None
    raw = git("diff", "--name-status", "-z", "--no-renames", base, head, "--")
    items = raw.rstrip(b"\0").split(b"\0") if raw else []
    if len(items) % 2:
        return None
    pairs = [(items[i].decode("ascii"), os.fsdecode(items[i + 1]))
             for i in range(0, len(items), 2)]
    for status, path in pairs:
        if path in DOCS and status in {"A", "M"}:
            entry = git("ls-tree", "-z", head, "--", path)
            # Do not let symlinks, executable files, or other modes bypass full CI.
            if not entry.startswith(b"100644 blob "):
                return None
    return pairs


class PolicyTests(unittest.TestCase):
    def test_docs(self):
        for path in DOCS:
            self.assertEqual(classify([("M", path)]), ("minor", False, False))
        self.assertEqual(classify([("A", "README.md"), ("M", "AGENTS.md")]),
                         ("minor", False, False))

    def test_mixed_and_risk(self):
        self.assertEqual(classify([("M", "README.md"), ("M", "App/HeaderDots.swift")]),
                         ("medium", True, False))
        self.assertEqual(classify([("M", "Shared/GDesign.swift"), ("M", "Sources/GAlarmCore/GMotion.swift")]),
                         ("large", True, False))
        for path in ("App/AlarmStore.swift", "App/SystemAlarmService.swift",
                     "Sources/GAlarmCore/AlarmRecord.swift", "project.yml", "RELEASE-GATE.md"):
            self.assertEqual(classify([("M", path)]), ("critical", True, False))

    def test_unknown_and_deletions(self):
        for changes in (None, [], [("D", "README.md")], [("M", "unknown.txt")],
                        [("M", ".github/workflows/verify-ios.yml")]):
            self.assertEqual(classify(changes), ("critical", True, True))
        self.assertEqual(classify([("D", "App/HeaderDots.swift")]), ("critical", True, False))
        self.assertEqual(classify([("M", "preview/index.html")]), ("critical", False, True))
        self.assertEqual(classify([("M", "preview/index.html"), ("M", "App/AlarmStore.swift")]),
                         ("critical", True, True))


def main():
    if "--self-test" in sys.argv:
        unittest.main(argv=[sys.argv[0]])
        return
    base, head = os.environ.get("BASE_SHA"), os.environ.get("HEAD_SHA")
    if os.environ.get("EVENT_NAME") == "workflow_dispatch":
        changes = None
        risk, native, web = "critical", True, False
    else:
        try:
            changes = collect(base, head)
        except (OSError, UnicodeError, subprocess.CalledProcessError):
            changes = None
        risk, native, web = classify(changes)
    print(f"G Registry rule 8: risk={risk}, native={native}, web={web}, paths={changes!r}")
    if risk == "minor":
        # First targeted check: patch hygiene. Second: actual readable UTF-8 files.
        subprocess.run(["git", "diff", "--check", base, head, "--"], check=True)
        for status, path in changes:
            if status not in {"A", "M"} or path not in DOCS:
                raise RuntimeError("Unexpected minor path")
            data = Path(path).read_bytes()
            if not data or b"\0" in data or not data.decode("utf-8").strip():
                raise RuntimeError("Invalid documentation: " + path)
        print("Minor audit: patch hygiene and independent content check passed")
    with open(os.environ["GITHUB_OUTPUT"], "a", encoding="utf-8") as out:
        print(f"risk={risk}\nnative={str(native).lower()}\nweb={str(web).lower()}", file=out)


if __name__ == "__main__":
    main()
