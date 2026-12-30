"""Exercise a fresh Remember You installation on the CI Android emulator."""

import argparse
import base64
import json
import os
from pathlib import Path
import re
import subprocess
import time
import xml.etree.ElementTree as ET


PACKAGE = "app.rememberyou.remember_you"
WINDOW = "/data/local/tmp/remember-you-window.xml"
BACKUP_FOLDER = "/sdcard/Download/RememberYouSmoke"
BACKUP_PASSWORD = "FictionalBackupSmokePassword"


def adb(*args, timeout=30):
    return subprocess.check_output(["adb", *args], text=True, timeout=timeout)


def visible_node(label, *, edit_index=None, fail_on=(), scroll=False):
    for attempt in range(10):
        try:
            # A failed Android dump can leave the previous screen's XML in place.
            adb("shell", "rm", "-f", WINDOW)
            adb("shell", "uiautomator", "dump", WINDOW)
            root = ET.fromstring(adb("shell", "cat", WINDOW))
        except (subprocess.SubprocessError, ET.ParseError):
            time.sleep(1)
            continue
        nodes = list(root.iter("node"))
        if edit_index is not None:
            fields = [node for node in nodes if node.get("class") == "android.widget.EditText"]
            nodes = fields[edit_index : edit_index + 1]
        for node in nodes:
            labels = [
                value.strip().casefold()
                for attribute in ("text", "content-desc", "hint")
                for value in node.get(attribute, "").splitlines()
            ]
            for error in fail_on:
                if error.casefold() in labels:
                    raise AssertionError(f"Android restore reported: {error}")
            bounds = re.fullmatch(
                r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", node.get("bounds", "")
            )
            if (edit_index is not None or label.casefold() in labels) and bounds:
                left, top, right, bottom = map(int, bounds.groups())
                if left < right and top < bottom:
                    return (left + right) // 2, (top + bottom) // 2
        # Longer setup steps keep their button below the fold.
        if scroll and attempt >= 2:
            adb("shell", "input", "swipe", "360", "1200", "360", "500", "300")
        time.sleep(1)
    raise AssertionError(f"Could not find {label!r} on screen")


def tap(label, *, edit_index=None, scroll=False):
    x, y = visible_node(label, edit_index=edit_index, scroll=scroll)
    adb("shell", "input", "tap", str(x), str(y))
    print(f"Tapped {label}", flush=True)


def launch():
    print(adb("shell", "am", "start", "-n", f"{PACKAGE}/.MainActivity", timeout=90))


def set_up(*, keep_christmas):
    """Goes through setup on this phone, without the other usual occasions."""
    tap("Get started")
    tap("No, set up on my own")
    # A new emulator is set to US English, which ticks different occasions.
    tap("UK")
    for occasion in ("Easter", "Mother’s Day", "Father’s Day", "Valentine’s Day"):
        tap(occasion)
    if not keep_christmas:
        tap("Christmas")
    # Occasions, people, Life Admin and lists.
    for title in (
        "Who matters most?",
        "Any life admin to",
        "Lists for everything else",
        "You’re all set!",
    ):
        tap("Next", scroll=True)
        visible_node(title)
    tap("Go to my home", scroll=True)


def open_shopping():
    tap("More")
    tap("Shopping")
    visible_node("Shopping options")


def open_from_home_screen_icon():
    """Starts the app the way Shopping's own home screen icon does."""
    extra = ("--es", "app.rememberyou.LIST", "shopping")
    for closed in (True, False):
        if closed:
            adb("shell", "am", "force-stop", PACKAGE)
        else:
            tap("Home")
            visible_node("Today’s page")
        adb("shell", "am", "start", "-n", f"{PACKAGE}/.MainActivity", *extra, timeout=90)
        visible_node("BackupSmokeBread")
        visible_node("Shopping options")
    print("A home screen icon opens its list, with the app closed and open.")


def shot(name):
    folder = Path(os.environ["RUNNER_TEMP"]) / "shots"
    folder.mkdir(exist_ok=True)
    data = subprocess.check_output(["adb", "exec-out", "screencap", "-p"], timeout=30)
    (folder / f"{name}.png").write_bytes(data)
    text = base64.b64encode(data).decode()
    for start in range(0, len(text), 4000):
        print(f"SHOT {name} {text[start:start + 4000]}", flush=True)


def print_shopping():
    tap("Shopping options")
    time.sleep(2)
    shot("menu")
    tap("Send a copy")
    time.sleep(2)
    tap("Send")
    time.sleep(4)
    shot("share")
    adb("shell", "input", "keyevent", "KEYCODE_BACK")
    time.sleep(2)
    shot("after-share")
    tap("Shopping options")
    tap("Add to home screen")
    time.sleep(4)
    shot("pin")
    adb("shell", "input", "keyevent", "KEYCODE_BACK")
    time.sleep(2)
    tap("Shopping options")
    tap("Print or save as PDF")
    tap("Choose a printer or PDF")
    # Android's own print screen, with the page already laid out.
    time.sleep(6)
    shot("print")
    visible_node("Page 1 of 1")
    print("The Shopping List reached Android's print screen.")
    for label in ("Choose a printer or PDF", "Shopping options"):
        adb("shell", "input", "keyevent", "KEYCODE_BACK")
        visible_node(label)


def verify_scheduled_backup():
    adb("shell", "mkdir", "-p", BACKUP_FOLDER)
    for label in ("Home", "Settings", "Backup", "Backup and restore", "Scheduled backups", "Every day"):
        tap(label, scroll=label == "Backup")
    for index in range(2):
        tap("Backup password", edit_index=index)
        adb("shell", "input", "text", BACKUP_PASSWORD)
    tap("Choose folder")

    # The fresh emulator opens its internal storage root for folder selection.
    tap("Download")
    tap("RememberYouSmoke")
    tap("Use this folder")
    tap("Allow")
    visible_node("Waiting for the first backup")

    # Exercise the real Android job without waiting for the daily interval.
    adb("shell", "cmd", "jobscheduler", "run", "-f", PACKAGE, "7252")
    for _ in range(45):
        files = adb("shell", "ls", "-1", BACKUP_FOLDER).splitlines()
        for name in files:
            if not re.fullmatch(r"remember-you-[\d_-]+\.rybackup", name):
                continue
            contents = adb("shell", "cat", f"{BACKUP_FOLDER}/{name}")
            try:
                envelope = json.loads(contents)
            except json.JSONDecodeError:
                continue
            assert envelope["format"] == "remember-you-personal-backup-1"
            assert len(base64.b64decode(envelope["data"], validate=True)) > 16
            assert "BackupSmokeBread" not in contents
            print("Scheduled backup wrote an encrypted file to the chosen Android folder.")
            return name
        time.sleep(2)
    raise AssertionError("The scheduled Android job did not produce a backup file")


def verify_restore(backup):
    adb("push", str(backup), f"/sdcard/Download/{backup.name}")
    launch()
    set_up(keep_christmas=False)
    visible_node("Nothing coming up yet")
    for label in ("Settings", "Backup", "Backup and restore", "Restore from a backup"):
        tap(label, scroll=label == "Backup")
    # The file picker can reopen in the backup folder or show it in Recents.
    try:
        tap(backup.name)
    except AssertionError:
        tap("Show roots")
        tap("Downloads")
        tap(backup.name)
    visible_node("Unlock backup")
    tap("Backup password", edit_index=0)
    adb("shell", "input", "text", BACKUP_PASSWORD)
    tap("Restore")
    visible_node(
        "1 of 8 ticked off",
        fail_on=(
            "Could not restore this backup. Check the file and password.",
            "Restore needs an empty personal workspace. Your current data is safe.",
        ),
    )
    open_shopping()
    visible_node("BackupSmokeBread")
    print("Restored the scheduled file in a fresh app workspace.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("phase", choices=("create", "restore"))
    parser.add_argument("exchange", type=Path)
    args = parser.parse_args()
    if os.environ.get("GITHUB_ACTIONS") != "true" or adb(
        "shell", "getprop", "ro.kernel.qemu"
    ).strip() != "1":
        raise RuntimeError("This smoke test needs a disposable GitHub Actions emulator.")
    if args.phase == "restore":
        verify_restore(args.exchange)
        return
    launch()
    set_up(keep_christmas=True)

    for label in ("Christmas", "Add Christmas starter checklist"):
        tap(label)
    visible_node("8 things left to do")
    visible_node("Get the Christmas tree down from storage")
    tap("Plan the Christmas menu")
    visible_node("7 things left to do")
    adb("shell", "input", "keyevent", "KEYCODE_BACK")
    visible_node("1 of 8 ticked off")

    open_shopping()
    tap("Jot something down")
    tap("Add a shopping item")
    visible_node("Add shopping item")
    tap("Item", edit_index=0)
    adb("shell", "input", "text", "BackupSmokeBread")
    tap("Add new item")
    # Aisles are picked from the list in Shopping settings, not typed.
    # Android reads the picker's value and then its label.
    tap("Choose an aisle, Aisle")
    tap("Bakery")
    tap("Add")
    visible_node("BackupSmokeBread")

    adb("shell", "am", "force-stop", PACKAGE)
    launch()
    open_shopping()
    visible_node("BackupSmokeBread")
    print("Personal setup, Christmas checklist and shopping persistence passed.")
    open_from_home_screen_icon()
    print_shopping()
    adb("shell", "input", "keyevent", "KEYCODE_BACK")
    filename = verify_scheduled_backup()
    adb("pull", f"{BACKUP_FOLDER}/{filename}", str(args.exchange))


if __name__ == "__main__":
    main()
