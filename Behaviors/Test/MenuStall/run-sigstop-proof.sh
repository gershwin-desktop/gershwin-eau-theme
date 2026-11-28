#!/bin/sh
#
# Copyright (c) 2026 Simon Peter
#
# SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
#
# Proves that window changes do not wait for Menu.app: runs MenuStall once
# against a running Menu.app and once against a stopped one (SIGSTOP), on a
# private X display with a Menu.app of its own.
#
# Run it as an isolated test user, never as the desktop user: Menu.app and
# the DO names are per user, so only then are the Menu.app it talks to and
# the one it stops its own.
#
#   sudo -u uitest88 env -i HOME=/home/uitest88 PATH=/usr/bin:/bin \
#     sh run-sigstop-proof.sh :188 <path>/GershwinBehaviors.bundle
#
# Exit status 0 when both runs stay under the limit (MENUSTALL_LIMIT_MS,
# default 20).


set -u
DISP=${1:?usage: run-sigstop-proof.sh :DISPLAY <GershwinBehaviors.bundle>}
BUNDLE=${2:?usage: run-sigstop-proof.sh :DISPLAY <GershwinBehaviors.bundle>}
LIMIT=${MENUSTALL_LIMIT_MS:-20}
HERE=$(cd "$(dirname "$0")" && pwd)
PROBE="$HERE/MenuStall.app/MenuStall"
MENU=/System/Library/CoreServices/Applications/Menu.app/Menu

if [ "$(id -un)" = "${SUDO_USER:-}" ] || [ -n "${DISPLAY:-}" ]; then
  echo "run this as an isolated test user with a clean environment (see header)" >&2
  exit 2
fi
[ -x "$PROBE" ] || { echo "build MenuStall first (gmake in $HERE)" >&2; exit 2; }
[ -d "$BUNDLE" ] || { echo "no bundle at $BUNDLE" >&2; exit 2; }

set +u
. /System/Library/Makefiles/GNUstep.sh
set -u
unset DBUS_SESSION_BUS_ADDRESS
LOG=${TMPDIR:-/tmp}/menustall.$$
mkdir -p "$LOG"

XPID=""
MPID=""
cleanup()
{
  [ -n "$MPID" ] && kill -CONT "$MPID" 2>/dev/null
  # Menu.app does not always quit on TERM.
  [ -n "$MPID" ] && kill -KILL "$MPID" 2>/dev/null
  [ -n "$XPID" ] && kill "$XPID" 2>/dev/null
}
trap cleanup EXIT INT TERM HUP

N=${DISP#:}
if [ -e "/tmp/.X11-unix/X$N" ] || [ -e "/tmp/.X$N-lock" ]; then
  echo "display $DISP is in use" >&2
  exit 2
fi
Xvfb "$DISP" -screen 0 1280x800x24 -nolisten tcp >"$LOG/xvfb.log" 2>&1 &
XPID=$!
i=0
while [ ! -e "/tmp/.X11-unix/X$N" ] && [ $i -lt 50 ]; do sleep 0.1; i=$((i + 1)); done
[ "$(tr -d ' ' <"/tmp/.X$N-lock")" = "$XPID" ] || { echo "not our Xvfb" >&2; exit 2; }

DISPLAY=$DISP "$MENU" -GSTheme Eau >"$LOG/menu.log" 2>&1 &
MPID=$!
# Menu.app takes a few seconds to register its server name.
sleep 5
kill -0 "$MPID" 2>/dev/null || { echo "Menu.app did not start, see $LOG/menu.log" >&2; exit 2; }

probe()
{
  DISPLAY=$DISP timeout -s KILL 180 "$PROBE" -GSTheme Eau -maxStallMs "$LIMIT" \
    -GSAppKitUserBundles "(\"$BUNDLE\")" "$@" 2>>"$LOG/probe.log" | grep '^MENUSTALL'
}

fail=0
echo "== Menu.app running"
probe > "$LOG/running.txt"
cat "$LOG/running.txt"
tail -1 "$LOG/running.txt" | grep -q PASS || fail=$((fail + 1))
echo "== Menu.app stopped (SIGSTOP) after the app connected"
probe -stopPid "$MPID" > "$LOG/stopped.txt"
kill -CONT "$MPID"
cat "$LOG/stopped.txt"
tail -1 "$LOG/stopped.txt" | grep -q PASS || fail=$((fail + 1))
echo "== app launched while Menu.app is stopped"
kill -STOP "$MPID"
probe > "$LOG/launch-stopped.txt"
kill -CONT "$MPID"
cat "$LOG/launch-stopped.txt"
tail -1 "$LOG/launch-stopped.txt" | grep -q PASS || fail=$((fail + 1))

# The sender gives up on a stopped Menu.app mid-message; Menu.app has to
# survive reading the rest once it runs again.
sleep 2
if ! kill -0 "$MPID" 2>/dev/null; then
  echo "Menu.app died after it was continued"
  fail=$((fail + 1))
fi

echo "logs in $LOG"
[ $fail -eq 0 ] && echo "PROOF PASS" || echo "PROOF FAIL ($fail runs over ${LIMIT}ms)"
exit $fail
