#!/usr/bin/env bash
# Opens fresh installs of two builds and reports what each shows.
set -uo pipefail
app=app.rememberyou.remember_you
cd "$RUNNER_TEMP"
gh release download v1.0.5-dev.1 --repo "$GITHUB_REPOSITORY" -p remember-you-1.0.5-dev.1.apk -O new.apk
gh release download v1.0.4 --repo "$GITHUB_REPOSITORY" -p remember-you-1.0.4.apk -O old.apk
echo 'KERNEL=="kvm", MODE="0666", GROUP="kvm"' | sudo tee /etc/udev/rules.d/99-kvm.rules
sudo udevadm control --reload-rules
sudo udevadm trigger --name-match=kvm
export ANDROID_AVD_HOME="$RUNNER_TEMP/avd"
mkdir -p "$ANDROID_AVD_HOME"
printf 'no\n' | avdmanager create avd --name t --package 'system-images;android-34;default;x86_64' --path "$ANDROID_AVD_HOME/t.avd"
sed -i -E '/^hw\.lcd\.(width|height|density)=/d' "$ANDROID_AVD_HOME/t.avd/config.ini"
printf '\nhw.lcd.width=720\nhw.lcd.height=1600\nhw.lcd.density=300\n' >> "$ANDROID_AVD_HOME/t.avd/config.ini"

look() { # build, when
  adb logcat -c
  adb shell am start -n "$app/.MainActivity" > /dev/null
  local xml= state=unknown
  for _ in 1 2 3 4 5 6 7 8; do
    sleep 1
    adb shell rm -f /data/local/tmp/w.xml
    adb shell uiautomator dump /data/local/tmp/w.xml > /dev/null 2>&1
    xml=$(adb shell cat /data/local/tmp/w.xml 2>/dev/null)
    if grep -qi 'get started' <<< "$xml"; then state=opened; break; fi
    if grep -q 'Could not open Remember You' <<< "$xml"; then state=FAILED; break; fi
  done
  echo "RESULT $1 $2 $state"
  if [[ $state != opened ]]; then
    adb logcat -d | grep -iE "flutter|sqlite|$app" | head -60
    if [[ $state == FAILED ]]; then
      # Does Retry get past it?
      adb shell input tap 360 800
      sleep 3
      adb shell uiautomator dump /data/local/tmp/w.xml > /dev/null 2>&1
      adb shell cat /data/local/tmp/w.xml | grep -qi 'get started' && echo "RESULT $1 $2 retry-opened" || echo "RESULT $1 $2 retry-failed"
    fi
  fi
}

for round in 1 2 3 4; do
  for build in new old; do
    emulator -avd t -wipe-data -no-window -no-audio -no-boot-anim -no-snapshot -gpu swiftshader -feature -Vulkan > emulator.log 2>&1 &
    pid=$!
    for _ in {1..120}; do
      [[ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" == 1 ]] && break
      sleep 2
    done
    adb shell input keyevent KEYCODE_WAKEUP
    adb shell wm dismiss-keyguard
    adb install "$build.apk" > /dev/null
    look "$build" "just-booted-$round"
    for again in 1 2 3 4; do
      adb uninstall "$app" > /dev/null
      adb install "$build.apk" > /dev/null
      look "$build" "reinstalled-$round.$again"
    done
    adb emu kill > /dev/null
    wait "$pid" || true
  done
done
