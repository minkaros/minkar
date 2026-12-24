#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# Services' tests (the Services menu, NSPerformService, the index), in the
# image as /usr/local/tests/services/services-test.sh; run as root in the
# desktop session (gate BC's), over ssh. Written from the documentation and
# the cases of the group's brief, with two apps of its own:
# ServicesTestProvider (a text service with a return type, a file service
# without one, one that fails) and ServicesTestRequestor. Each case prints
#
#   services: CASE passed | services: CASE FAILED (what was missing)
#
# and the last line is "services: every case passed" or
# "services: N cases failed".

d=/usr/local/tests/services
t=/tmp/services-test
provider=$d/ServicesTestProvider.app
requestor=$d/ServicesTestRequestor.app/Contents/MacOS/ServicesTestRequestor
failed=0

# The desktop session's user, as gate BC's runner finds it.
user=$(ps -o user= -p "$(pgrep -x Dock | head -1)" 2>/dev/null | tr -d ' ')
[ -z "$user" ] || [ "$user" = root ] && user=$(id -nu 501 2>/dev/null || echo root)
home=$(eval echo "~$user")

as_user() {
	if [ "$user" != root ]; then
		launchctl asuser "$(id -u "$user")" /usr/bin/su -l "$user" -c "$1"
	else
		sh -c "$1"
	fi
}

pass() { echo "services: $1 passed"; }
fail() {
	echo "services: $1 FAILED ($2)"; failed=$((failed + 1))
	sed 's/^/services-detail: /' $t/last $t/provider.log 2>/dev/null | tail -30
}

# expect CASE FILE PATTERN...: each pattern (grep -E) in FILE.
expect() {
	c=$1 f=$2; shift 2
	for p in "$@"; do
		grep -Eq -- "$p" "$f" || { fail "$c" "no \"$p\""; return 1; }
	done
	pass "$c"
}

# absent CASE FILE PATTERN: the pattern is not in FILE.
absent() {
	if grep -Eq -- "$3" "$2"; then fail "$1" "\"$3\" is there"; return 1; fi
	return 0
}

# cmd COMMANDS...: the requestor runs them (one per argument), then the
# output it printed for them is in $t/last.
cmd() {
	before=$(wc -l < $t/requestor.out)
	printf '%s\n' "$@" > $t/requestor.cmd.new
	chown "$user" $t/requestor.cmd.new
	mv $t/requestor.cmd.new $t/requestor.cmd
	n=$#
	for i in $(seq 900); do
		[ "$(tail -n +$((before + 1)) $t/requestor.out | grep -c '^done ')" -ge "$n" ] && break
		sleep 0.1
	done
	tail -n +$((before + 1)) $t/requestor.out > $t/last
}

start_requestor() {
	: > $t/requestor.out
	chown "$user" $t/requestor.out
	as_user "exec '$requestor' -mode $1 >> $t/requestor.out 2>&1" < /dev/null > /dev/null 2>&1 &
	for i in $(seq 100); do
		grep -q '^requestor ready' $t/requestor.out && break
		sleep 0.2
	done
	sleep 1
}

# kill NAME...: each app's process gone, found by its executable's path
# (a process's name is cut to 16 characters, too short for these).
kill_apps() {
	for n in "$@"; do pkill -9 -f "/$n.(app|service)/Contents/MacOS/$n"; done
	for i in $(seq 50); do
		alive=0
		for n in "$@"; do pgrep -f "/$n.(app|service)/Contents/MacOS/$n" > /dev/null && alive=1; done
		[ $alive -eq 0 ] && break
		sleep 0.2
	done
	sleep 1
}

stop_apps() {
	kill_apps ServicesTestRequestor ServicesTestProvider ServicesTestExtra
}

cleanup() {
	stop_apps
	rm -rf /Applications/ServicesTestProvider.app "$home/Library/Services/ServicesTestExtra.service"
}

stop_apps
rm -rf $t
mkdir -p $t
chown "$user" $t
echo "services: as $user"
rm -rf "$home/Library/Services/ServicesTestExtra.service"

# 1. The index: the provider installed in /Applications is listed, its
#    port name left out given as its name.
cp -R $provider /Applications/
sleep 1
start_requestor text
cmd index
cp $t/last $t/index.out
expect index $t/last \
    '^index port=ServicesTestProvider item=Services Test/Make Upper Case message=makeUpperCase$' \
    '^index port=ServicesTestProvider item=Count Services Test Files message=countFiles$' \
    '^index port=ServicesTestProvider item=Services Test/Fail Always message=failAlways$'

# 2. The menu of a requestor of text: the text services (in their
#    submenu), enabled with a selection only; the file service is not
#    there.
cmd deselect menu
cp $t/last $t/menu-none.out
cmd 'select hello world' menu
cp $t/last $t/menu-sel.out
if absent menu $t/menu-none.out 'Count Services Test Files' &&
   absent menu $t/menu-sel.out 'Count Services Test Files'; then
	expect menu $t/menu-none.out '^menu-item Services Test/Make Upper Case enabled=no' &&
	expect menu-selection $t/menu-sel.out '^menu-item Services Test/Make Upper Case enabled=yes' \
	    '^menu-item Services Test/Fail Always enabled=yes'
fi

# 3. The text service with the provider not running: it is launched, gets
#    the text and the user data (NSStringPboardType declared, the
#    requestor's NSPasteboardTypeString sent), on its main thread, and the
#    requestor reads the upper case text back.
: > $t/provider.log; chown "$user" $t/provider.log
cmd 'select hello world' 'perform Services Test/Make Upper Case'
cp $t/last $t/perform-launch.out
expect perform-launch $t/provider.log '^provider launched' '^provider registered' \
    '^provider makeUpperCase userData=upper text=hello world main=1$' &&
expect perform-launch-return $t/perform-launch.out '^requestor write types=public.utf8-plain-text$' \
    '^requestor read HELLO WORLD$' '^selection HELLO WORLD$'

# 4. Again, the provider running.
cmd 'select second' 'perform Services Test/Make Upper Case'
expect perform-running $t/last '^requestor read SECOND$'

# 5. A provider that registers two seconds after launching (as iTerm2 does
#    on its main queue): the request waits for it and arrives.
kill_apps ServicesTestProvider
touch $t/late; chown "$user" $t/late
: > $t/provider.log
cmd 'select late' 'perform Services Test/Make Upper Case'
rm -f $t/late
expect perform-late $t/provider.log '^provider launched' '^provider registered' \
    '^provider makeUpperCase userData=upper text=late' &&
expect perform-late-return $t/last '^requestor read LATE$'

# 6. NSPerformService by the item's name: YES and the effect; a name that
#    no service has: NO.
cmd 'nsperform Services Test/Make Upper Case|abc' 'nsperform No Such Service|abc'
expect nsperform $t/last '^nsperform Services Test/Make Upper Case ok=YES result=ABC' \
    '^nsperform No Such Service ok=NO result=abc'

# 7. A provider's error reaches the requestor (its log) and hangs nothing.
cmd 'select oops' 'perform Services Test/Fail Always' 'nsperform Services Test/Fail Always|x' \
    'select still' 'perform Services Test/Make Upper Case'
expect provider-error $t/last 'Services: Services Test/Fail Always: services-test: deliberate failure' \
    'NSPerformService\(Services Test/Fail Always\): services-test: deliberate failure' \
    '^nsperform Services Test/Fail Always ok=NO result=x seconds=[0-9]$' '^requestor read STILL$'

# 8. Older types and UTIs: the file service (NSFilenamesPboardType) serves
#    a requestor that sends public.file-url, and reads the path; the text
#    services are not in its menu.
kill_apps ServicesTestRequestor
start_requestor fileurl
echo data > $t/a.txt; chown "$user" $t/a.txt
: > $t/provider.log
cmd "file $t/a.txt" menu "perform Count Services Test Files"
cp $t/last $t/files.out
if absent file-types $t/files.out 'Make Upper Case'; then
	expect file-types $t/files.out '^menu-item Count Services Test Files enabled=yes' \
	    '^requestor write types=public.file-url$' &&
	expect file-types-provider $t/provider.log "^provider countFiles userData=files count=1 $t/a.txt\$"
fi

# 9. NSUpdateDynamicServices: a service bundle added to
#    ~/Library/Services is in the index after it, not before.
mkdir -p "$home/Library/Services"
cp -R $d/ServicesTestExtra.app "$home/Library/Services/ServicesTestExtra.service"
chown -R "$user" "$home/Library/Services"
cmd index
cp $t/last $t/update-before.out
cmd update index
cp $t/last $t/update-after.out
if absent update-dynamic $t/update-before.out 'item=Services Test Extra'; then
	expect update-dynamic $t/update-after.out '^index port=ServicesTestExtra item=Services Test Extra message=extra$'
fi

# 10. Two files (writeObjects:, one public.file-url item each): the file
#     service (NSFilenamesPboardType) gets both paths, in order.
echo data > $t/b.txt; chown "$user" $t/b.txt
: > $t/provider.log
cmd "files $t/a.txt $t/b.txt" "perform Count Services Test Files"
cp $t/last $t/files-two.out
expect files-two $t/provider.log "^provider countFiles userData=files count=2 $t/a.txt $t/b.txt\$"

# 11. An editable NSTextView is the requestor by itself: the text services
#     are enabled with a selection and not without one, and what comes
#     back replaces the selection.
kill_apps ServicesTestRequestor
start_requestor textview
cmd deselect menu
cp $t/last $t/textview-none.out
cmd 'select hello text view' menu
cp $t/last $t/textview-sel.out
expect textview-requestor $t/textview-none.out '^menu-item Services Test/Make Upper Case enabled=no' &&
expect textview-requestor-selection $t/textview-sel.out '^menu-item Services Test/Make Upper Case enabled=yes'
: > $t/provider.log
cmd 'select hello text view' 'perform Services Test/Make Upper Case'
expect textview-perform $t/provider.log '^provider makeUpperCase userData=upper text=hello text view' &&
expect textview-perform-return $t/last '^selection HELLO TEXT VIEW$'

# 12. A text view that is not editable sends its selection and takes
#     nothing back.
kill_apps ServicesTestRequestor
start_requestor textview-readonly
: > $t/provider.log
cmd 'select read only' menu 'perform Services Test/Make Upper Case'
expect textview-readonly $t/last '^menu-item Services Test/Make Upper Case enabled=yes' \
    '^selection read only$' &&
expect textview-readonly-provider $t/provider.log '^provider makeUpperCase userData=upper text=read only'

cleanup
if [ $failed -eq 0 ]; then
	echo "services: every case passed"
else
	echo "services: $failed cases failed"
fi
