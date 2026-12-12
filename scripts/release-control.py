#!/usr/bin/env python3
"""Fail-closed cloud evidence gate. Never authorizes signing or distribution."""
import argparse
import hashlib
import json
import re
import subprocess
import tempfile
import unittest
import zipfile
from pathlib import Path

TEST_NAMES = ("testDisabledAlarmCreateEditRestartAndDelete",
              "testReadOnlyNavigationAndSettingsPersistence")
SHOTS = {"01-home-before", "02-editor-before", "03-home-created",
         "04-editor-after-restart-locked", "05-home-after-delete", "06-diagnostics",
         "07-sleep", "08-command", "09-diagnostics-expired", "10-settings",
         "11-protection-before", "12-protection-after"}
BLOCKERS = ["signed_installation_and_physical_alarm_delivery",
            "arm64_simulator_compatibility_current_candidate_unverified",
            "device_backup_recovery_and_tamper_rejection",
            "device_bridge_shortcuts_permissions_and_lifecycle",
            "device_accessibility_visual_battery_memory",
            "native_update_or_explicitly_documented_absence",
            "privacy_licensing_branding_and_user_release_approval"]

def require(ok, message):
    if not ok:
        raise ValueError(message)

def sha256(path):
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()

def one(root, name):
    matches = list(root.rglob(name))
    require(len(matches) == 1 and matches[0].is_file(), "missing/ambiguous " + name)
    return matches[0]

def fields(path):
    result = {}
    for line in path.read_text().splitlines():
        key, sep, value = line.partition("=")
        require(sep and key and key not in result, "malformed/duplicate evidence field")
        result[key] = value
    return result

def match_fields(data, expected):
    for key, value in expected.items():
        require(data.get(key) == value, "wrong or missing evidence: " + key)

def validate_results(results, web):
    require(web in {"true", "false"}, "unknown web applicability")
    match_fields(results, {"classify": "success", "core": "success",
                          "verify": "success", "simulator": "success",
                          "simulator_gate": "success",
                          "preview": "success" if web == "true" else "skipped"})

def validate_build(root, sha, version, build):
    evidence = one(root, "build-evidence.txt")
    match_fields(fields(evidence), {"commit": sha, "version": version, "build": build,
                                  "signed": "false", "device_qa": "false",
                                  "app_bundle": "com.galarm.prototype",
                                  "widget_bundle": "com.galarm.prototype.liveactivity"})
    archive = one(root, "GAlarm-unsigned-app.zip")
    checksum = one(root, "GAlarm-unsigned-app.zip.sha256")
    actual = sha256(archive)
    require(checksum.read_text().split() == [actual, "GAlarm-unsigned-app.zip"],
            "unsigned build digest mismatch")
    with zipfile.ZipFile(archive) as z:
        require(z.testzip() is None, "corrupt build zip")
        names = set(z.namelist())
        require({"GAlarm.app/Info.plist", "GAlarm.app/GAlarm",
                 "GAlarm.app/PlugIns/GAlarmLiveActivity.appex/Info.plist",
                 "GAlarm.app/PlugIns/GAlarmLiveActivity.appex/GAlarmLiveActivity"} <= names,
                "incomplete app/widget archive")
    log = one(root, "build.log")
    require("** BUILD SUCCEEDED **" in log.read_text(errors="replace"), "build success absent")
    return archive, {"archive_sha256": actual, "signed": False, "device_qa": False,
                     "build_evidence_sha256": sha256(evidence), "build_log_sha256": sha256(log)}

def validate_sim(root, sha, index, passes, arch):
    evidence = one(root, "evidence.txt")
    match_fields(fields(evidence), {"commit": sha, "physical_device": "false",
                                   "real_alarm_delivery_tested": "false",
                                   "requested_passes": str(passes),
                                   "first_pass": str(index), "last_pass": str(index),
                                   "pass_" + str(index): "success"})
    env = one(root, "environment.txt")
    require(env.read_text().splitlines()[0] == arch, "wrong runner architecture")
    log = one(root, "pass-%d.log" % index)
    content = log.read_text(errors="replace")
    require("** TEST SUCCEEDED **" in content, "test success absent")
    for name in TEST_NAMES:
        require(any(name in line and "passed (" in line for line in content.splitlines()),
                "missing passed UI journey " + name)
    require(not re.search(r"Test Case .* failed \(|\*\* TEST FAILED \*\*|exceeded execution time allowance",
                          content), "failure or timeout in UI log")
    manifest = one(root, "manifest.json")
    found = {}
    for test in json.loads(manifest.read_text()):
        for attachment in test["attachments"]:
            name = attachment["suggestedHumanReadableName"].split("_", 1)[0]
            if name not in SHOTS:
                continue
            relative = Path(attachment["exportedFileName"])
            require(not relative.is_absolute() and ".." not in relative.parts,
                    "unsafe attachment path")
            image = manifest.parent / relative
            require(image.is_file() and image.suffix.lower() == ".png" and
                    image.stat().st_size > 1000, "missing or invalid screenshot " + name)
            with image.open("rb") as stream:
                require(stream.read(8) == b"\x89PNG\r\n\x1a\n", "invalid PNG " + name)
            require(name not in found, "duplicate named screenshot " + name)
            found[name] = sha256(image)
    require(set(found) == SHOTS, "incomplete named screenshot set")
    return {"pass": index, "architecture": arch, "ui_cases": len(TEST_NAMES),
            "screenshots": found, "evidence_sha256": sha256(evidence),
            "log_sha256": sha256(log), "environment_sha256": sha256(env)}

def select_sim(root, sha, index):
    # A specific workflow-run download only. On a partial retry, choose the
    # newest artifact for this pass; never fall back from invalid newer evidence.
    prefix = "GAlarm-simulator-%s-pass-%d-attempt-" % (sha, index)
    candidates = []
    for path in root.iterdir():
        if path.is_dir() and path.name.startswith(prefix):
            attempt = path.name[len(prefix):]
            require(re.fullmatch(r"[1-9][0-9]*", attempt), "invalid attempt suffix")
            candidates.append((int(attempt), path))
    require(candidates, "missing simulator artifact %d" % index)
    return max(candidates)[1]

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--artifacts", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--sha", required=True)
    parser.add_argument("--run-id", required=True)
    parser.add_argument("--attempt", required=True)
    parser.add_argument("--risk", choices=["medium", "large", "critical"], required=True)
    parser.add_argument("--web", choices=["true", "false"], required=True)
    for job in ("classify", "core", "verify", "simulator", "simulator-gate", "preview"):
        parser.add_argument("--" + job, required=True)
    args = parser.parse_args()
    require(re.fullmatch(r"[0-9a-f]{40}", args.sha), "invalid SHA")
    require(re.fullmatch(r"[1-9][0-9]*", args.run_id) and
            re.fullmatch(r"[1-9][0-9]*", args.attempt), "invalid run identity")
    require(subprocess.check_output(["git", "rev-parse", "HEAD"], text=True).strip() == args.sha,
            "checkout SHA mismatch")
    require(not subprocess.check_output(["git", "status", "--porcelain", "--untracked-files=no"],
                                       text=True).strip(), "tracked source changed")
    results = {key: getattr(args, key) for key in
               ("classify", "core", "verify", "simulator", "simulator_gate", "preview")}
    validate_results(results, args.web)
    config = subprocess.check_output(["git", "show", args.sha + ":project.yml"], text=True)
    versions = re.findall(r"^\s*MARKETING_VERSION: '([0-9]+\.[0-9]+\.[0-9]+)'$", config, re.M)
    builds = re.findall(r"^\s*CURRENT_PROJECT_VERSION: '([0-9]+)'$", config, re.M)
    require(len(versions) == len(builds) == 2 and len(set(versions)) == len(set(builds)) == 1,
            "app/widget version mismatch")
    version, build = versions[0], builds[0]
    require(version.startswith("0.") and int(build) > 0, "pre-release only")
    app, build_record = validate_build(args.artifacts / ("GAlarm-unsigned-" + args.sha),
                                      args.sha, version, build)
    passes = 3 if args.risk == "critical" else 2
    sim = []
    for index in range(1, passes + 1):
        root = select_sim(args.artifacts, args.sha, index)
        record = validate_sim(root, args.sha, index, passes,
                              "x86_64")
        record["artifact_name"] = root.name
        sim.append(record)
    report = {"schema": 1, "project": "G Alarm", "version": version, "build": build,
              "commit": args.sha, "run_id": args.run_id, "run_attempt": args.attempt,
              "risk": args.risk, "jobs": results, "native_build": build_record,
              "simulators": sim, "cloud_evidence_verified": True,
              "simulator_architecture_policy": "intel_only_functional",
              "arm64_simulator_verified": False,
              "release_approved": False, "installable": False,
              "physical_device_verified": False, "remaining_release_gates": BLOCKERS}
    args.output.mkdir(parents=True, exist_ok=False)
    report_path = args.output / "release-evidence.json"
    report_path.write_text(json.dumps(report, indent=2, sort_keys=True) + "\n")
    # Exact tracked sources, no credentials from environment or untracked data.
    # This archive is a candidate, NOT the stable independent backup.
    with tempfile.TemporaryDirectory() as temp:
        sources = Path(temp) / "source.zip"
        subprocess.run(["git", "archive", "--format=zip", "--output=" + str(sources),
                        args.sha], check=True)
        with zipfile.ZipFile(sources) as z:
            require(z.testzip() is None, "source archive damaged")
        candidate = args.output / "GAlarm-UNSIGNED-CANDIDATE.zip"
        with zipfile.ZipFile(candidate, "w", compression=zipfile.ZIP_STORED) as z:
            z.write(sources, "source.zip")
            z.write(app, "GAlarm-unsigned-app.zip")
            z.write(report_path, "release-evidence.json")
            z.writestr("README.txt", "UNSIGNED PRE-RELEASE. NOT INSTALLABLE. NOT APPROVED FOR DISTRIBUTION.\n"
                       "See source.zip for build, tests and device QA instructions.\n"
                       "Physical-device and user approval gates remain mandatory.\n")
            z.writestr("SHA256SUMS", "".join(sha256(path) + "  " + name + "\n"
                       for path, name in [(sources, "source.zip"), (app, "GAlarm-unsigned-app.zip"),
                                          (report_path, "release-evidence.json")]))
        with zipfile.ZipFile(candidate) as z:
            require(z.testzip() is None, "candidate archive damaged")
        (args.output / "GAlarm-UNSIGNED-CANDIDATE.zip.sha256").write_text(
            sha256(candidate) + "  " + candidate.name + "\n")
    print("G RELEASE CONTROL: cloud evidence verified; unsigned candidate only; RELEASE BLOCKED")

class PolicyTests(unittest.TestCase):
    def test_job_results(self):
        valid = dict(classify="success", core="success", verify="success",
                     simulator="success", simulator_gate="success", preview="success")
        validate_results(valid, "true")
        for job in valid:
            for status in ("failure", "cancelled", "skipped", ""):
                with self.assertRaises(ValueError):
                    validate_results(dict(valid, **{job: status}), "true")
        validate_results(dict(valid, preview="skipped"), "false")
        with self.assertRaises(ValueError):
            validate_results(valid, "false")

    def test_evidence_identity_and_duplicates(self):
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp) / "evidence.txt"
            path.write_text("commit=abc\ncommit=def\n")
            with self.assertRaises(ValueError):
                fields(path)
            with self.assertRaises(ValueError):
                match_fields({"commit": "abc"}, {"commit": "def"})

    def test_latest_attempt_no_fallback(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            with self.assertRaises(ValueError):
                select_sim(root, "a"*40, 1)
            for i in (1, 2):
                (root / ("GAlarm-simulator-" + "a"*40 + "-pass-1-attempt-" + str(i))).mkdir()
            self.assertTrue(select_sim(root, "a"*40, 1).name.endswith("attempt-2"))
            with self.assertRaises(ValueError):
                validate_sim(select_sim(root, "a"*40, 1), "a"*40, 1, 3, "arm64")

    def test_release_blockers(self):
        self.assertIn("arm64_simulator_compatibility_current_candidate_unverified", BLOCKERS)
        self.assertIn("signed_installation_and_physical_alarm_delivery", BLOCKERS)
        self.assertIn("privacy_licensing_branding_and_user_release_approval", BLOCKERS)

if __name__ == "__main__":
    import sys
    if sys.argv[1:] == ["--self-test"]:
        unittest.main(argv=[sys.argv[0]])
    else:
        main()
