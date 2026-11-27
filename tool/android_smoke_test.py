"""Exercise a fresh Remember You installation on the CI Android emulator."""

import re
import subprocess
import time
import xml.etree.ElementTree as ET


PACKAGE = "app.rememberyou.remember_you"
WINDOW = "/data/local/tmp/remember-you-window.xml"


def adb(*args, timeout=30):
    return subprocess.check_output(["adb", *args], text=True, timeout=timeout)


def visible_node(label, *, edit_index=None):
    for _ in range(10):
        try:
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
                value.strip()
                for attribute in ("text", "content-desc", "hint")
                for value in node.get(attribute, "").splitlines()
            ]
            bounds = re.fullmatch(
                r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", node.get("bounds", "")
            )
            if (edit_index is not None or label in labels) and bounds:
                left, top, right, bottom = map(int, bounds.groups())
                if left < right and top < bottom:
                    return (left + right) // 2, (top + bottom) // 2
        time.sleep(1)
    raise AssertionError(f"Could not find {label!r} on screen")


def tap(label, *, edit_index=None):
    x, y = visible_node(label, edit_index=edit_index)
    adb("shell", "input", "tap", str(x), str(y))
    print(f"Tapped {label}", flush=True)


def launch():
    print(adb("shell", "am", "start", "-n", f"{PACKAGE}/.MainActivity", timeout=90))


def open_shopping():
    tap("Lists")
    tap("Shopping List")


def main():
    launch()
    for label in ("Get started", "Just for me", "Next", "Next", "Go to my home"):
        tap(label)

    for label in ("Christmas", "Add Christmas starter checklist"):
        tap(label)
    visible_node("3 things left to do")
    tap("Plan the Christmas menu")
    visible_node("2 things left to do")
    adb("shell", "input", "keyevent", "KEYCODE_BACK")
    visible_node("2 things left to do")

    open_shopping()
    tap("Add item")
    visible_node("Add shopping item")
    tap("Item", edit_index=0)
    adb("shell", "input", "text", "BackupSmokeBread")
    tap("Aisle", edit_index=1)
    adb("shell", "input", "text", "Bakery")
    tap("Add")
    visible_node("BackupSmokeBread")

    adb("shell", "am", "force-stop", PACKAGE)
    launch()
    open_shopping()
    visible_node("BackupSmokeBread")
    print("Personal setup, Christmas checklist and shopping persistence passed.")


if __name__ == "__main__":
    main()
