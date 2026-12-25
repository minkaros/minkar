#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# The accessibility tests between processes (Docs/Atlas.md, "Accessibility
# between processes"), in the image as
# /usr/local/tests/accessibility/ax-test.sh; run as root in the desktop
# session (gate BC's), over ssh. Two processes each time: AXTestProvider,
# the app read and observed, and ax-client, the client, both run as the
# session's user. Each case prints
#
#   ax: CASE passed | ax: CASE FAILED (what was missing)
#
# and the last line is "ax: every case passed" or "ax: N cases failed".
# It leaves the permission as it found none: reset.

d=/usr/local/tests/accessibility
t=/tmp/ax-test
provider=$d/AXTestProvider.app/Contents/MacOS/AXTestProvider
db=/private/var/db/accessibility
failed=0
pid=

user=$(ps -o user= -p "$(pgrep -x Dock | head -1)" 2>/dev/null | tr -d ' ')
[ -z "$user" ] || [ "$user" = root ] && user=$(id -nu 501 2>/dev/null || echo root)

as_user() {
	if [ "$user" != root ]; then
		launchctl asuser "$(id -u "$user")" /usr/bin/su -l "$user" -c "$1"
	else
		sh -c "$1"
	fi
}

pass() { echo "ax: $1 passed"; }
fail() {
	echo "ax: $1 FAILED ($2)"; failed=$((failed + 1))
	sed 's/^/ax-detail: /' $t/last 2>/dev/null | tail -20
	sed 's/^/ax-provider: /' $t/provider.log 2>/dev/null | tail -8
}

# expect CASE FILE PATTERN...: each pattern (grep -E) is in FILE.
expect() {
	c=$1 f=$2; shift 2
	for p in "$@"; do
		grep -Eq -- "$p" "$f" || { fail "$c" "no \"$p\""; return 1; }
	done
	pass "$c"
}

# absent CASE FILE PATTERN...: no pattern is in FILE.
absent() {
	c=$1 f=$2; shift 2
	for p in "$@"; do
		if grep -Eq -- "$p" "$f"; then fail "$c" "\"$p\" is there"; return 1; fi
	done
	pass "$c"
}

# client ARGS...: ax-client as the user; its output in $t/last.
client() { as_user "$d/ax-client $*" > $t/last 2>&1; }

# wait_for FILE PATTERN SECONDS
wait_for() {
	i=0
	while [ $i -lt $(($3 * 10)) ]; do
		grep -Eq -- "$2" "$1" 2>/dev/null && return 0
		sleep 0.1; i=$((i + 1))
	done
	return 1
}

# send COMMAND...: one command line for the provider, and waits until it
# has taken it.
send() {
	printf '%s\n' "$*" > $t/cmd.new && chmod 666 $t/cmd.new && mv $t/cmd.new $t/cmd
	i=0
	while [ -e $t/cmd ] && [ $i -lt 50 ]; do sleep 0.1; i=$((i + 1)); done
	sleep 0.3
}

start_provider() {
	: > $t/provider.log
	chmod 666 $t/provider.log
	as_user "AX_TEST_DIR=$t $provider > $t/provider.out 2>&1 &"
	if ! wait_for $t/provider.log "^ready pid=" 20; then
		echo "ax: the provider did not start"; cat $t/provider.out 2>/dev/null | tail -20
		return 1
	fi
	pid=$(sed -n 's/^ready pid=//p' $t/provider.log | tail -1)
	sleep 1
}

stop_provider() {
	[ -n "$pid" ] && kill "$pid" 2>/dev/null
	sleep 0.5
}

rm -rf $t && mkdir -p $t && chmod 777 $t
accessibilityctl reset > /dev/null
start_provider || { echo "ax: 1 cases failed"; exit 1; }

# ---- Without the permission ----

client trusted
expect untrusted-says-no $t/last "^trusted no"
client tree $pid
expect untrusted-reads-nothing $t/last "^error AXRole -25211"
client press $pid "Press\ Me"
sleep 0.5
absent untrusted-acts-on-nothing $t/provider.log "^pressed"
client prompt
expect prompt-says-no $t/last "^trusted no"
accessibilityctl requests > $t/last
expect prompt-is-recorded $t/last "^$d/ax-client$"
send selfcheck
wait_for $t/provider.log "^self thread" 10
cp $t/provider.log $t/last
expect own-elements $t/last "^self main err=0 role=AXApplication" "^self thread err=0 title=AXTestProvider"

# ---- With it ----

accessibilityctl grant $d/ax-client > $t/last 2>&1
expect grant $t/last "^granted: $d/ax-client \(cdhash"
client trusted
expect trusted-says-yes $t/last "^trusted yes"
client tree $pid
expect hierarchy $t/last "^role=AXApplication .*title=AXTestProvider" "^  role=AXWindow subrole=AXStandardWindow title=AX Test Window" \
	"role=AXStaticText" "role=AXTextField subrole=- " "role=AXTextField subrole=AXSecureTextField" "role=AXButton .*title=Press Me"
client title $pid
expect window-title $t/last "^title AX Test Window$"
client value $pid
expect field-value $t/last "^value hello$"
client set $pid typed
client value $pid
expect set-value $t/last "^value typed$"
client press $pid "Press\ Me"
wait_for $t/provider.log "^pressed" 5
cp $t/provider.log $t/last
expect press $t/last "^pressed main=1"
client center $pid "Press\ Me"
xy=$(sed -n 's/^center //p' $t/last)
if [ -n "$xy" ]; then
	client at $pid $xy
	expect element-at-point $t/last "^at role=AXButton title=Press Me"
	client at-sys $xy
	expect system-wide-at-point $t/last "^pid $pid$" "^at-sys role=AXButton title=Press Me"
else
	fail element-at-point "no center"
fi
client secure $pid
expect password-field $t/last "^secure found" "^secure AXValue error -25212" "^secure AXSelectedText error -25212" \
	"^secure AXNumberOfCharacters error -25212" "^secure AXStringForRange error -25212"
absent password-gives-no-text $t/last "GAVE" "s3cret"

# ---- Notifications ----

names="AXValueChanged AXFocusedUIElementChanged AXWindowCreated AXWindowMoved AXWindowResized \
AXMainWindowChanged AXFocusedWindowChanged AXUIElementDestroyed AXApplicationHidden AXApplicationShown \
AXApplicationActivated AXApplicationDeactivated kAXMenuOpenedNotification kAXMenuClosedNotification \
AXAnnouncementRequested AXLayoutChanged AXTitleChanged AXSelectedRowsChanged AXSelectedTextChanged \
AXSelectedColumnsChanged AXRowCountChanged"
as_user "$d/ax-client observe $pid 40 $names > $t/observe 2>&1 &"
wait_for $t/observe "^observing" 15
for c in "set changed" focus newwindow move resize closewindow main hide unhide menu \
	"announce hello there" layout "post custom AXTitleChanged" "post custom AXTitleChanged info" \
	"post field AXSelectedRowsChanged" "post field AXSelectedRowsChanged info" \
	"post field AXSelectedTextChanged" "post window AXSelectedColumnsChanged info" \
	"post app AXRowCountChanged" "post app AXRowCountChanged info"; do
	send "$c"
done
sleep 2
cp $t/observe $t/last
expect value-changed $t/last "^notification AXValueChanged role=AXTextField info=none"
expect focus-changed $t/last "^notification AXFocusedUIElementChanged role=AXTextField"
expect window-created $t/last "^notification AXWindowCreated role=AXWindow"
expect window-moved $t/last "^notification AXWindowMoved role=AXWindow"
expect window-resized $t/last "^notification AXWindowResized role=AXWindow"
expect window-main $t/last "^notification AXMainWindowChanged role=AXWindow" "^notification AXFocusedWindowChanged role=AXWindow"
expect element-destroyed $t/last "^notification AXUIElementDestroyed"
expect app-hidden-shown $t/last "^notification AXApplicationHidden role=AXApplication" "^notification AXApplicationShown role=AXApplication"
expect menu-opened-closed $t/last "^notification kAXMenuOpenedNotification" "^notification kAXMenuClosedNotification"
expect announcement $t/last "^notification AXAnnouncementRequested role=AXApplication info=.*AXAnnouncementKey:hello there"
expect layout-with-elements $t/last "^notification AXLayoutChanged .*info=.*AXUIElementsKey:\[2\]"
expect custom-element $t/last "^notification AXTitleChanged role=AXGroup info=none" "^notification AXTitleChanged role=AXGroup info=AXTestKey:with-info"
expect without-and-with-info $t/last "^notification AXSelectedRowsChanged role=AXTextField info=none" \
	"^notification AXSelectedRowsChanged role=AXTextField info=AXTestKey:with-info" \
	"^notification AXRowCountChanged role=AXApplication info=none" "^notification AXRowCountChanged role=AXApplication info=AXTestKey:with-info"
expect selected-text $t/last "^notification AXSelectedTextChanged role=AXTextField"

# ---- An observed app that quits ----

send quit
sleep 1
client tree $pid
expect quit-app-is-gone $t/last "^error AXRole -25202"
wait_for $t/observe "^observed" 45
cp $t/observe $t/last
expect observer-not-hung $t/last "^observed"

# ---- An app that does not answer, and posting with nobody listening ----

start_provider
send "hang 8"
client timed $pid
ms=$(sed -n 's/^timed error -25204 ms //p' $t/last)
if [ -n "$ms" ] && [ "$ms" -lt 2500 ]; then pass hung-app-does-not-hang; else fail hung-app-does-not-hang "a cut-off of 1 s"; fi
wait_for $t/provider.log "^unhung" 15
client title $pid
expect answers-again $t/last "^title AX Test Window$"
send "flood 0"
send "flood 10000"
wait_for $t/provider.log "^flood 10000" 30
cp $t/provider.log $t/last
expect no-listener-no-messages $t/last "^flood 10000 posted, 0 messages sent \(measuring sends [0-9]+\)"
grep "^flood" $t/provider.log | sed 's/^/ax-info: /'

# ---- What the permission does not reach ----

client_other() { as_user "$d/ax-client-other $*" > $t/last 2>&1; }
client_other trusted
expect other-signature-says-no $t/last "^trusted no"
client_other tree $pid
expect other-signature-reads-nothing $t/last "^error AXRole -25211"
other=nobody
su -m $other -c "$d/ax-client tree $pid" > $t/last 2>&1
expect other-user-reads-nothing $t/last "^error AXRole -25211"
$d/ax-client tree $pid > $t/last 2>&1
expect other-session-reads-nothing $t/last "^error AXRole -25211"
stat -f '%Su %Lp' $db $db/Trusted.plist > $t/last
expect permission-file-is-roots $t/last "^root 700$" "^root 600$"
as_user "echo junk >> $db/Trusted.plist" > $t/last 2>&1
as_user "mv $db/Trusted.plist $db/x" >> $t/last 2>&1
if accessibilityctl list | grep -q "ax-client"; then pass user-cannot-write-permission; else fail user-cannot-write-permission "the list changed"; fi
as_user "/usr/sbin/accessibilityctl grant $d/ax-client-other" > $t/last 2>&1
client_other trusted
expect user-cannot-grant $t/last "^trusted no"
chmod 666 $db/Trusted.plist
client tree $pid
chmod 600 $db/Trusted.plist
expect writable-file-trusts-nobody $t/last "^error AXRole -25211"
client tree $pid
expect file-restored $t/last "^role=AXApplication"
accessibilityctl revoke $d/ax-client > /dev/null
client tree $pid
expect revoked $t/last "^error AXRole -25211"

stop_provider
accessibilityctl reset > /dev/null
if [ $failed -eq 0 ]; then echo "ax: every case passed"; else echo "ax: $failed cases failed"; fi
[ $failed -eq 0 ]
