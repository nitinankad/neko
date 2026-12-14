#!/bin/sh
# Waits for the Android device to boot, then shows it full screen on neko's
# display. supervisord restarts this script whenever scrcpy exits, for example
# when the redroid container restarts.
set -u

SERIAL="${ANDROID_SERIAL:-redroid:5555}"

echo "connecting to $SERIAL"
adb disconnect "$SERIAL" >/dev/null 2>&1
until adb connect "$SERIAL" | grep -q "connected to"; do
  sleep 2
done

echo "waiting for $SERIAL to finish booting"
until [ "$(adb -s "$SERIAL" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ]; do
  sleep 2
done

# Audio is off by default: set SCRCPY_AUDIO=1 to play it through neko.
AUDIO_FLAG="--no-audio"
[ "${SCRCPY_AUDIO:-0}" = "1" ] && AUDIO_FLAG=""

echo "starting scrcpy"
# SCRCPY_ARGS is split into words on purpose, to pass extra flags.
# shellcheck disable=SC2086
exec scrcpy \
  --serial="$SERIAL" \
  --fullscreen \
  --window-borderless \
  --render-driver=software \
  --no-mipmaps \
  --max-fps="${SCRCPY_MAX_FPS:-30}" \
  --video-bit-rate="${SCRCPY_BIT_RATE:-4M}" \
  $AUDIO_FLAG \
  ${SCRCPY_ARGS:-}
