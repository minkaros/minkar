#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# Group cr/appkit-interaction-1's tests, in the image as
# /usr/local/tests/interaction/interaction-test.sh; run as root in the
# desktop session, over ssh. Runs each case of InteractionTest in the
# session's user and prints its lines:
#
#   interaction: CASE passed | interaction: CASE FAILED (why)
#
# and at the end "interaction: every case passed" or "interaction: N
# cases failed".
#
#   interaction-test.sh [DIR]       DIR: where InteractionTest.app is
#                                   (default: this script's directory)
#   interaction-test.sh --show NAME light|dark [SECONDS] [DIR]
#                                   shows a window (collection, table) in
#                                   that appearance, for a screenshot

d=$(cd "$(dirname "$0")" && pwd)
show=
if [ "$1" = --show ]; then
	show=$2 appearance=$3 seconds=${4:-40}; shift 4 2>/dev/null || shift $#
fi
[ -n "$1" ] && d=$1
app=$d/InteractionTest.app/Contents/MacOS/InteractionTest
t=/tmp/interaction-test
mkdir -p $t; chmod 777 $t

# The desktop session's user, as gate BC's runner finds it.
user=$(ps -o user= -p "$(pgrep -x Dock | head -1)" 2>/dev/null | tr -d ' ')
[ -z "$user" ] || [ "$user" = root ] && user=$(id -nu 501 2>/dev/null || echo root)

as_user() {
	if [ "$user" != root ]; then
		launchctl asuser "$(id -u "$user")" /usr/bin/su -l "$user" -c "$1"
	else
		sh -c "$1"
	fi
}

if [ -n "$show" ]; then
	if [ "$appearance" = dark ]; then
		as_user "defaults write -g AppleInterfaceStyle Dark"
	else
		as_user "defaults delete -g AppleInterfaceStyle" 2>/dev/null
	fi
	pkill -x InteractionTest 2>/dev/null
	as_user "nohup '$app' -show $show -seconds $seconds > $t/show.out 2>&1 &"
	for i in $(seq 30); do grep -q '^interaction-ready' $t/show.out 2>/dev/null && break; sleep 1; done
	cat $t/show.out
	exit 0
fi

failed=0
for c in collection-mouse collection-keyboard collection-delegate collection-items text-table \
    path-control table-autosave core-image object-specifier dictionary-description; do
	as_user "'$app' -case $c > $t/$c.out 2>&1"
	grep '^interaction' $t/$c.out
	if ! grep -q '^interaction-done' $t/$c.out; then
		echo "interaction: $c FAILED (it did not finish)"
		sed 's/^/interaction-detail: /' $t/$c.out | tail -15
	fi
	n=$(grep -c '^interaction: .* FAILED' $t/$c.out)
	grep -q '^interaction-done' $t/$c.out || n=$((n + 1))
	failed=$((failed + n))
done
if [ $failed -eq 0 ]; then
	echo "interaction: every case passed"
else
	echo "interaction: $failed cases failed"
fi
