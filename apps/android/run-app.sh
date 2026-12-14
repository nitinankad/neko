#!/bin/sh
# Installs an app on the Android device, opens it, and keeps it in front, so
# testers cannot leave it for the home screen, settings or other apps.
# supervisord restarts this script if it exits.
#
#   ANDROID_APK          an .apk file, or a folder of split .apk files of one
#                        app, mounted into this container. Installed once per
#                        container start.
#   ANDROID_PACKAGE      the app's package name, such as com.example.app. If
#                        not set, it is taken from the APK when it installs a
#                        new package on the device.
#   ANDROID_LOCK         1 (default) brings the app back whenever another one
#                        comes to the front; 0 only opens it.
#   ANDROID_ALLOW        other packages that may be in front, separated by
#                        commas or spaces, such as a browser the app opens for
#                        logging in. The permission dialogs are always allowed.
#   ANDROID_DISABLE      packages to turn off on the device, such as
#                        com.android.settings, separated by commas or spaces.
#   ANDROID_LOCK_INTERVAL  seconds between checks, 1 by default.
#
# With neither ANDROID_APK nor ANDROID_PACKAGE set, this does nothing.
set -u

SERIAL="${ANDROID_SERIAL:-redroid:5555}"
APK="${ANDROID_APK:-}"
PACKAGE="${ANDROID_PACKAGE:-}"
LOCK="${ANDROID_LOCK:-1}"
INTERVAL="${ANDROID_LOCK_INTERVAL:-1}"
INSTALLED_MARK=/tmp/android-app-installed

if [ -z "$APK" ] && [ -z "$PACKAGE" ]; then
  echo "no ANDROID_APK or ANDROID_PACKAGE set, nothing to do"
  # stay running, so supervisord does not restart this over and over
  exec sleep infinity
fi

# words of a comma or space separated list, one per line
words() {
  echo "$1" | tr ', ' '\n\n' | grep -v '^$'
}

device() {
  adb -s "$SERIAL" "$@"
}

wait_for_device() {
  until device get-state 2>/dev/null | grep -q device; do
    adb connect "$SERIAL" >/dev/null 2>&1
    sleep 2
  done
  until [ "$(device shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ]; do
    sleep 2
  done
}

packages() {
  device shell pm list packages 2>/dev/null | tr -d '\r' | sed -n 's/^package://p' | sort
}

echo "waiting for $SERIAL"
wait_for_device

if [ -n "$APK" ] && [ ! -e "$INSTALLED_MARK" ]; then
  packages > /tmp/android-packages-before

  echo "installing $APK"
  if [ -d "$APK" ]; then
    # shellcheck disable=SC2046
    device install-multiple -r -g $(find "$APK" -maxdepth 1 -name '*.apk' | sort) || exit 1
  else
    device install -r -g "$APK" || exit 1
  fi

  if [ -z "$PACKAGE" ]; then
    added="$(packages | comm -13 /tmp/android-packages-before -)"
    if [ "$(echo "$added" | grep -c .)" -ne 1 ]; then
      echo "cannot tell the app's package from the install, set ANDROID_PACKAGE" >&2
      exec sleep infinity
    fi
    PACKAGE="$added"
  fi
  echo "$PACKAGE" > "$INSTALLED_MARK"
elif [ -z "$PACKAGE" ] && [ -e "$INSTALLED_MARK" ]; then
  # restarted after installing: use the package found then
  PACKAGE="$(cat "$INSTALLED_MARK")"
fi

echo "app package: $PACKAGE"

for pkg in $(words "${ANDROID_DISABLE:-}"); do
  echo "turning off $pkg"
  device shell pm disable-user --user 0 "$pkg" >/dev/null || echo "could not turn off $pkg" >&2
done

# the app's main activity, as package/activity
ACTIVITY="$(device shell cmd package resolve-activity --brief \
  -a android.intent.action.MAIN -c android.intent.category.LAUNCHER "$PACKAGE" \
  2>/dev/null | tr -d '\r' | tail -n 1)"
case "$ACTIVITY" in
  */*) ;;
  *)
    echo "$PACKAGE has no launcher activity, is it installed?" >&2
    exec sleep infinity
    ;;
esac

open_app() {
  device shell am start -n "$ACTIVITY" \
    -a android.intent.action.MAIN -c android.intent.category.LAUNCHER >/dev/null 2>&1
}

# the package of the activity in front, or nothing while switching
front_package() {
  device shell dumpsys activity activities 2>/dev/null \
    | grep -m 1 -E 'topResumedActivity|mResumedActivity' \
    | sed -n 's/.* u[0-9]* \([^ /]*\)\/.*/\1/p'
}

ALLOWED="$PACKAGE
com.android.permissioncontroller
com.google.android.permissioncontroller
$(words "${ANDROID_ALLOW:-}")"

echo "opening $ACTIVITY"
open_app

if [ "$LOCK" != "1" ]; then
  exec sleep infinity
fi

echo "keeping $PACKAGE in front"
while :; do
  sleep "$INTERVAL"

  if ! device get-state >/dev/null 2>&1; then
    # the device went away, for example redroid restarted
    wait_for_device
    open_app
    continue
  fi

  front="$(front_package)"
  [ -z "$front" ] && continue

  if ! echo "$ALLOWED" | grep -qxF "$front"; then
    echo "$front came to the front, reopening $PACKAGE"
    open_app
  fi
done
