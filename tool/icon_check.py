"""Puts broken icons on the home screen, updates, and looks at them again."""
import base64, re, subprocess, sys, time
from android_smoke_test import PACKAGE, adb, launch, open_shopping, set_up, tap, visible_node


def shot(name):
    data = subprocess.check_output(["adb", "exec-out", "screencap", "-p"], timeout=30)
    text = base64.b64encode(data).decode()
    for start in range(0, len(text), 4000):
        print(f"SHOT {name} {text[start:start + 4000]}", flush=True)


def shortcuts():
    text = adb("shell", "dumpsys", "shortcut", PACKAGE)
    print("\n".join(l[:400] for l in text.splitlines() if "ShortcutInfo" in l or "bitmapPath" in l), flush=True)


def home():
    adb("shell", "input", "keyevent", "KEYCODE_HOME")
    time.sleep(3)


def pin(button, name):
    tap(button)
    tap("Add to home screen")
    time.sleep(4)
    shot(name)
    tap("Add to home screen")
    time.sleep(3)


launch()
set_up(keep_christmas=False)
open_shopping()
pin("Shopping options", "old-sheet")
adb("shell", "input", "keyevent", "KEYCODE_BACK")
time.sleep(2)
home()
shot("before")
shortcuts()
print(adb("install", "-r", sys.argv[1], timeout=120))
time.sleep(3)
home()
shot("updated-not-opened")
launch()
visible_node("Shopping", scroll=False) if False else time.sleep(12)
shot("app")
home()
shot("after")
shortcuts()
launch()
time.sleep(3)
tap("More")
tap("Life Admin")
pin("Life Admin options", "new-sheet")
home()
shot("both")
shortcuts()
for area, label in (("Occasions", "Occasion options"), ("People", "People options")):
    launch()
    time.sleep(2)
    tap(area)
    tap(label)
    time.sleep(2)
    shot(area)
    adb("shell", "input", "keyevent", "KEYCODE_BACK")
    time.sleep(1)
