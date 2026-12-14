#!/bin/sh
#
# Usage: run-chromium.sh <command> [args...]
#
# Starts Chromium, optionally locked to one website. Runs as root to write the
# browser policy, then drops to $USER to run the given command.
#
#   START_URL      the page to open. When set, Chromium runs in kiosk mode (no
#                  address bar, tabs or menus) and may only visit the sites in
#                  URL_ALLOWLIST.
#   URL_ALLOWLIST  sites the browser may visit, separated by commas or spaces,
#                  in Chromium's URL filter format (example.com also allows its
#                  subdomains). Defaults to the host of START_URL. Add the
#                  sites of any login or payment pages the website redirects
#                  to. Set it to * to open START_URL without locking.
#
# Without START_URL or URL_ALLOWLIST, Chromium starts as before.
set -eu

POLICY_TEMPLATE=/etc/neko/chromium-policies.json
POLICY_FILE=/etc/chromium/policies/managed/policies.json

START_URL="${START_URL:-}"
URL_ALLOWLIST="${URL_ALLOWLIST:-}"

if [ -n "$START_URL" ]; then
  case "$START_URL" in
    http://*|https://*) ;;
    *)
      echo "run-chromium: START_URL must start with http:// or https://" >&2
      exit 1
      ;;
  esac

  if [ -z "$URL_ALLOWLIST" ]; then
    # the host of START_URL: drop the scheme, path, query, user and port
    host="${START_URL#*://}"
    host="${host%%[/?#]*}"
    host="${host##*@}"
    host="${host%:*}"
    URL_ALLOWLIST="$host"
  fi
fi

if [ -n "$URL_ALLOWLIST" ]; then
  echo "run-chromium: allowing only: $URL_ALLOWLIST"
  # block every site, allow only the listed ones, and turn off incognito
  echo "$URL_ALLOWLIST" | tr ', ' '\n\n' | jq -R . | jq -s \
    --slurpfile base "$POLICY_TEMPLATE" '
      map(select(length > 0)) as $allow
      | $base[0]
      | .URLBlocklist = ["*"]
      | .URLAllowlist = $allow
      | .IncognitoModeAvailability = 1
    ' > "$POLICY_FILE.tmp"
  mv "$POLICY_FILE.tmp" "$POLICY_FILE"
else
  # restore the default policy, in case an earlier start locked it
  cp "$POLICY_TEMPLATE" "$POLICY_FILE"
fi
chmod 644 "$POLICY_FILE"

if [ -n "$START_URL" ]; then
  set -- "$@" --kiosk "$START_URL"
fi

exec setpriv --reuid="$USER" --regid="$USER" --init-groups -- "$@"
