import argparse
import json
import os
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path

BUNDLE_ID = "com.goldenphasmid.ikonika"
MOBILE_SCREENS = "today,vocabulary,dictionary,settings,profile,reader"
REGULAR_LOG = "Documents/logs/Ikonika.log"
HEADLESS_ROOT = "tmp/Ikonika-headless"
HEADLESS_LOG = f"{HEADLESS_ROOT}/logs/Ikonika.log"
STARTED = "Startup to first frame"
NARRATION_SENTENCES = "Bonjour.|Le chat dort sur la table."
SHARED_BOOK_NAME = "Essai partage.fb2"
SHARED_BOOK = """<?xml version="1.0" encoding="utf-8"?>
<FictionBook xmlns="http://www.gribuser.ru/xml/fictionbook/2.0">
<description><title-info><book-title>Essai partage</book-title><lang>fr</lang></title-info></description>
<body><section><p>Bonjour. Le chat dort sur la table. Il fait beau aujourd'hui.</p></section></body>
</FictionBook>
"""
STORE_SHOT_COMMON = {
    "IKONIKA_STORE_SHOT_LUFI": "paw-boop:32:Happy",
    "IKONIKA_STORE_SHOT_SWIPE": "0",
    "IKONIKA_STORE_SHOT_CARD": "lit",
}
STORE_SHOTS = [
    ("1-today", {}, "Lufi store shot: held", 4),
    ("2-flip", {"IKONIKA_STORE_SHOT_PRACTICE": "flip"}, "Store shot: swipe held", 3),
    ("3-book", {"IKONIKA_STORE_SHOT_BOOK": "Les Malheurs de Sophie|poup|bois blanc"}, "Store shot: read-aloud paused", 3),
    ("4-word", {"IKONIKA_STORE_SHOT_WORD": "glace:noun"}, "Store shot: dictionary word", 4),
    ("5-sentence", {"IKONIKA_STORE_SHOT_SENTENCE": "compose:3:254301"}, "Store shot: sentence exercise", 3),
    ("6-vocabulary", {"IKONIKA_STORE_SHOT_SCREEN": "vocabulary"}, "Store shot: screen", 10),
    ("7-library", {"IKONIKA_STORE_SHOT_SCREEN": "reader:free"}, "Store shot: reader section", 6),
    ("8-account", {"IKONIKA_STORE_SHOT_SCREEN": "settings:account"}, "Store shot: account scrolled", 3),
]
FAILURE = re.compile(r"NAV FAIL|\| warnings [1-9]|\] critical |Package install failed")
WARNING = re.compile(r"\] warning ")


def simctl(*arguments, check=True):
    result = subprocess.run(["xcrun", "simctl", *arguments], capture_output=True, text=True)

    if check and result.returncode != 0:
        sys.exit(f"simctl {' '.join(arguments)} failed: {result.stderr.strip()}")

    return result.stdout.strip()


def pick_device(pattern):
    devices = json.loads(simctl("list", "devices", "available", "--json"))["devices"]
    names = []

    for runtime in sorted((name for name in devices if "iOS" in name), reverse=True):
        for device in devices[runtime]:
            names.append(device["name"])

            if re.search(pattern, device["name"]):
                print(f"Simulator {device['name']} on {runtime.rsplit('.', 1)[-1]}", flush=True)
                return device["udid"]

    sys.exit(f"No available simulator matches {pattern}; available: {', '.join(sorted(set(names)))}")


def dress_status_bar(device):
    simctl("status_bar", device, "override", "--time", "9:41", "--dataNetwork", "wifi", "--wifiMode", "active",
           "--wifiBars", "3", "--cellularMode", "active", "--cellularBars", "4", "--batteryState", "discharging",
           "--batteryLevel", "100", check=False)


def read_lines(path):
    if not path.exists():
        return []

    return path.read_text(encoding="utf-8", errors="replace").splitlines()


def file_name(label):
    return label.lower().replace(" ", "-")


class Simulator:
    def __init__(self, device, output):
        self.device = device
        self.output = output
        self.failures = 0

    def container(self):
        return Path(simctl("get_app_container", self.device, BUNDLE_ID, "data"))

    def restart(self):
        # A stalled simulator stays stalled: the app launches but never draws, so a retry reboots it first.
        print("  rebooting the simulator", flush=True)
        simctl("shutdown", self.device, check=False)
        simctl("boot", self.device, check=False)
        simctl("bootstatus", self.device, "-b", check=False)
        dress_status_bar(self.device)

    def is_running(self):
        return f"UIKitApplication:{BUNDLE_ID}" in simctl("spawn", self.device, "launchctl", "list", check=False)

    def launch(self, arguments, variables, log):
        simctl("terminate", self.device, BUNDLE_ID, check=False)
        time.sleep(2)

        if log.exists():
            log.unlink()

        environment = dict(os.environ)
        environment.update({f"SIMCTL_CHILD_{key}": value for key, value in variables.items()})

        result = subprocess.run(["xcrun", "simctl", "launch", self.device, BUNDLE_ID, *arguments],
                                capture_output=True, text=True, env=environment)

        if result.returncode != 0:
            sys.exit(f"Launch failed: {result.stderr.strip()}")

    def find_marker(self, log, markers):
        for line in read_lines(log):
            if any(marker in line for marker in markers):
                return line

        return None

    def wait_for(self, log, markers, timeout):
        deadline = time.monotonic() + timeout

        while time.monotonic() < deadline:
            found = self.find_marker(log, markers)

            if found is not None:
                return found

            if not self.is_running():
                return self.find_marker(log, markers)

            time.sleep(5)

        return None

    def phase(self, label, arguments, variables, log_name, markers, timeout, strict, action=None, required=()):
        print(f"== {label}", flush=True)

        log = self.container() / log_name
        self.launch(arguments, variables, log)

        if action is not None:
            action(log)

        found = self.wait_for(log, markers, timeout)

        simctl("io", self.device, "screenshot", str(self.output / f"{file_name(label)}.png"), check=False)

        lines = read_lines(log)
        (self.output / f"{file_name(label)}.log").write_text("\n".join(lines), encoding="utf-8")

        pattern = re.compile(f"{FAILURE.pattern}|{WARNING.pattern}") if strict else FAILURE
        problems = [line.strip() for line in lines if pattern.search(line)]

        if found is None:
            problems.append(f"no line with {markers} within {timeout} seconds, app running: {self.is_running()}")

        for line in required:
            if not any(line in logged for logged in lines):
                problems.append(f"no line with '{line}'")

        if problems:
            print(f"{label} FAILED")

            for line in problems:
                print(f"  {line}")

            self.failures += 1

            return

        print(f"{label} passed: {found.strip()}")

    def share_book(self, log):
        if self.wait_for(log, [STARTED], 300) is None:
            return

        book = self.container() / "tmp" / SHARED_BOOK_NAME
        book.write_text(SHARED_BOOK, encoding="utf-8")
        time.sleep(3)

        print(f"  handing over {book.as_uri()}", flush=True)
        result = subprocess.run(["xcrun", "simctl", "openurl", self.device, book.as_uri()], capture_output=True, text=True)

        if result.returncode != 0:
            print(f"  simctl openurl failed: {result.stderr.strip()}", flush=True)

    def report(self, label, needle):
        for line in read_lines(self.output / f"{file_name(label)}.log"):
            if needle in line:
                print(f"  {line.strip()}", flush=True)

    def store_shot(self, name, variables, database, marker, settle, attempts=2):
        for attempt in range(1, attempts + 1):
            if attempt > 1:
                self.restart()

            if self.store_shot_attempt(name, variables, database, marker, settle):
                print(f"{name} passed on attempt {attempt}")
                return

        print(f"{name} FAILED after {attempts} attempts")
        self.failures += 1

    def store_shot_attempt(self, name, variables, database, marker, settle):
        print(f"== {name}", flush=True)

        copy = self.container() / "tmp" / "screenshot.db"
        copy.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(database, copy)

        log = self.container() / HEADLESS_LOG
        self.launch(["-headless", "-keep-dictionaries", f"-database-file={copy}"], {**STORE_SHOT_COMMON, **variables}, log)
        found = self.wait_for(log, [marker], 180)
        time.sleep(settle)

        image = self.output / f"{name}.png"
        simctl("io", self.device, "screenshot", str(image), check=False)
        subprocess.run(["sips", "-s", "format", "jpeg", "-s", "formatOptions", "100", str(image),
                        "--out", str(image.with_suffix(".jpg"))], capture_output=True)
        (self.output / f"{name}.log").write_text("\n".join(read_lines(log)), encoding="utf-8")

        if found is None:
            print(f"  no line with '{marker}', app running: {self.is_running()}", flush=True)
            return False

        print(f"  {found.strip()}", flush=True)
        return True

    def check_dictionaries(self, label):
        directory = self.container() / HEADLESS_ROOT / "dictionaries"

        for database in sorted(directory.rglob("*.db")):
            result = subprocess.run(["sqlite3", "-readonly", str(database), "PRAGMA quick_check;"],
                                    capture_output=True, text=True)
            verdict = (result.stdout + result.stderr).strip().splitlines()[:3]
            print(f"  {label}: {database.name} {database.stat().st_size} bytes, quick_check {verdict}", flush=True)


def boot(arguments):
    arguments.output.mkdir(parents=True, exist_ok=True)

    device = pick_device(arguments.device)
    (arguments.output / "simulator-udid.txt").write_text(device, encoding="utf-8")

    simctl("boot", device, check=False)


def walk(arguments):
    device = (arguments.output / "simulator-udid.txt").read_text(encoding="utf-8").strip()

    simctl("bootstatus", device, "-b")
    print("Simulator booted", flush=True)
    simctl("install", device, str(arguments.app))

    simulator = Simulator(device, arguments.output)

    simulator.phase("First launch", [], {}, REGULAR_LOG, [STARTED], 300, strict=False)

    simulator.phase("Dictionary install", ["-headless"], {"IKONIKA_INSTALL_PACKAGE": arguments.dictionary},
                    HEADLESS_LOG, ["Package install finished", "Package install failed"], 900, strict=False)
    time.sleep(10)
    simulator.check_dictionaries("after install")

    simulator.phase("Screen walk", ["-headless", "-keep-dictionaries"], {"IKONIKA_SCREEN_WALK": MOBILE_SCREENS},
                    HEADLESS_LOG, ["screen walk done"], 900, strict=True)
    simulator.check_dictionaries("after screen walk")
    simulator.report("Screen walk", "Translation model for")

    simulator.phase("Navigation walk", ["-headless", "-keep-dictionaries"], {"IKONIKA_NAV_WALK": "1"},
                    HEADLESS_LOG, ["navigation walk done"], 900, strict=True)

    simulator.phase("Platform checks", ["-headless", "-keep-dictionaries"],
                    {"IKONIKA_NARRATION_CHECK": NARRATION_SENTENCES, "IKONIKA_CHECKPOINT_CHECK": "1"},
                    HEADLESS_LOG, ["narration check done", "narration check failed"], 120, strict=True,
                    required=["checkpoint check done"])

    simulator.phase("Shared book", ["-headless", "-keep-dictionaries"], {}, HEADLESS_LOG,
                    ["Reader: opening a book handed over by another app"], 120, strict=True,
                    action=simulator.share_book)

    simctl("terminate", device, BUNDLE_ID, check=False)

    sys.exit(1 if simulator.failures else 0)


def shots(arguments):
    device = (arguments.output / "simulator-udid.txt").read_text(encoding="utf-8").strip()

    simctl("bootstatus", device, "-b")
    dress_status_bar(device)
    simctl("install", device, str(arguments.app))

    simulator = Simulator(device, arguments.output)

    simulator.phase("Dictionary install", ["-headless"], {"IKONIKA_INSTALL_PACKAGE": arguments.dictionary},
                    HEADLESS_LOG, ["Package install finished", "Package install failed"], 900, strict=False)
    time.sleep(10)

    for name, variables, marker, settle in STORE_SHOTS:
        simulator.store_shot(name, variables, arguments.database, marker, settle)

    simctl("terminate", device, BUNDLE_ID, check=False)

    sys.exit(1 if simulator.failures else 0)


def main():
    parser = argparse.ArgumentParser(description="Boots a simulator, then installs the app in it and either walks "
                                                 "its screens or takes the store screenshots.")
    commands = parser.add_subparsers(dest="command", required=True)

    boot_command = commands.add_parser("boot", help="Pick a simulator and start booting it")
    boot_command.add_argument("output", type=Path, help="Directory for screenshots and logs")
    boot_command.add_argument("--device", default="^iPhone", help="Pattern the simulator's name must match")

    walk_command = commands.add_parser("walk", help="Install the app in the booted simulator and walk it")
    walk_command.add_argument("app", type=Path, help="Built IkonikaApp.app for the simulator")
    walk_command.add_argument("output", type=Path, help="Directory for screenshots and logs")
    walk_command.add_argument("--dictionary", default="dictionary-fr", help="Catalog package the walks learn with")

    shots_command = commands.add_parser("shots", help="Install the app in the booted simulator and take the store "
                                                       "screenshots on a seeded database")
    shots_command.add_argument("app", type=Path, help="Built IkonikaApp.app for the simulator")
    shots_command.add_argument("database", type=Path, help="Database made by seed-screenshot-stats.py")
    shots_command.add_argument("output", type=Path, help="Directory for screenshots and logs")
    shots_command.add_argument("--dictionary", default="dictionary-fr", help="Catalog package the screenshots use")

    arguments = parser.parse_args()

    if arguments.command == "boot":
        boot(arguments)
    elif arguments.command == "shots":
        shots(arguments)
    else:
        walk(arguments)


if __name__ == "__main__":
    main()
