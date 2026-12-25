#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# Gate BC on a real machine (bc-gate.py --native), in the image as
# /usr/local/tests/bc/bc-session.sh; run as root before each pass:
#
#   bc-session.sh --disk SERIAL USER
#
# Ends the desktop session, empties USER's home (made again from the user
# template) and its temporary folders, and starts a session of USER without
# the login window (autoLoginUser, set on this machine: images do not carry
# it). USER's files are lost, so nothing is touched unless the disk the
# system runs from has the serial number SERIAL and USER is a login
# account with its home in /Users.

usage() { echo "usage: bc-session.sh --disk SERIAL USER" >&2; exit 2; }
fail() { echo "bc-session: $1" >&2; exit 1; }
[ $# -eq 3 ] && [ "$1" = --disk ] && [ -n "$2" ] && [ -n "$3" ] || usage
serial=$2 user=$3
[ "$(id -u)" -eq 0 ] || fail "needs root"

# The serial number of the disk / is on, from its driver.
root=$(df / | tail -1 | sed 's, .*,,; s,^/dev/,,; s,s[0-9]*$,,')
found=$(ioreg -r -c IOBlockStorageDevice -l -w0 | awk -v d="\"$root\"" '
	/"Serial Number"="/ { s = $0; sub(/.*"Serial Number"="/, "", s); sub(/".*/, "", s); gsub(/^ +| +$/, "", s) }
	/"BSD Name" = / && $NF == d { print s; exit }')
[ "$found" = "$serial" ] || fail "the system runs from disk '$found', not '$serial': nothing done"

uid=$(id -u "$user" 2>/dev/null) || fail "no user $user"
gid=$(id -g "$user")
home=/Users/$user
[ "$uid" -ge 501 ] || fail "$user is not a login account"
[ "$(eval echo "~$user")" = "$home" ] && [ -d "$home" ] && [ ! -L "$home" ] ||
    fail "$user's home is not $home"

job=/System/Library/LaunchDaemons/org.minkar.loginwindow.plist
prefs=/Library/Preferences/com.apple.loginwindow
launchctl unload "$job" 2>/dev/null
for p in loginwindow LoginWindow Dock Files SystemUIServer; do pkill -x "$p"; done
pkill -u "$uid"; sleep 2
pkill -9 -u "$uid"; pkill -9 -x loginwindow
sleep 1
[ -z "$(pgrep -u "$uid")" ] || fail "$user still has processes: $(pgrep -l -u "$uid" | tr '\n' ' ')"
chown root:wheel /dev/console

chflags -R nouchg,noschg "$home" 2>/dev/null
rm -rf "${home:?}" || fail "$home could not be emptied"
ditto "/System/Library/User Template/Non_localized" "$home" || fail "$home could not be made"
chown -R "$uid:$gid" "$home"
chmod 755 "$home"
find /private/var/folders -mindepth 2 -maxdepth 2 -type d -user "$uid" -exec rm -rf {} +
find /private/tmp -mindepth 1 -maxdepth 1 -user "$uid" -exec rm -rf {} +

defaults write "$prefs" autoLoginUser -string "$user" || fail "autoLoginUser could not be set"
launchctl load "$job"
i=0
while [ $i -lt 60 ]; do
	[ "$(ps -o user= -p "$(pgrep -x Dock | head -1)" 2>/dev/null | tr -d ' ')" = "$user" ] &&
	    pgrep -x -u "$uid" Files > /dev/null && break
	sleep 1; i=$((i + 1))
done
[ $i -lt 60 ] || fail "$user's session did not start in 60 s"
sleep 3
echo "bc-session: $user's session, its home empty"
