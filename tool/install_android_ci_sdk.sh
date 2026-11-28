#!/usr/bin/env bash
set -euo pipefail

sdk_root="${ANDROID_HOME:-/usr/local/lib/android/sdk}"
sdk_manager="$(find "$sdk_root/cmdline-tools" -type f -name sdkmanager 2>/dev/null | sort -V | tail -1 || true)"
if [[ -z "$sdk_manager" ]]; then
  archive="$RUNNER_TEMP/android-tools.zip"
  curl --fail --location --silent --show-error https://dl.google.com/android/repository/commandlinetools-linux-15859902_latest.zip -o "$archive"
  echo "4e4c464f145a7512b57d088ac6c278c03c9eea610886b35a5e0804e74eedf583  $archive" | sha256sum --check
  unzip -q "$archive" -d "$RUNNER_TEMP/android-tools"
  sdk_manager="$RUNNER_TEMP/android-tools/cmdline-tools/bin/sdkmanager"
fi
echo "ANDROID_HOME=$sdk_root" >> "$GITHUB_ENV"
printf '%s\n' "$(dirname "$sdk_manager")" "$sdk_root/emulator" "$sdk_root/platform-tools" >> "$GITHUB_PATH"
"$sdk_manager" --sdk_root="$sdk_root" "$@"
