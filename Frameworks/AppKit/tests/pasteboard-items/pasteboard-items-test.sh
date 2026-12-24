#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# A drag of several items between two apps (group cr/pasteboard-items), in
# the image as /usr/local/tests/pasteboard-items/pasteboard-items-test.sh;
# run as root in the desktop session (gate BC's), over ssh. Written from
# the group's usage contract (uses 9 to 12) with DragTest: its source app
# drags two file URLs and an item whose data provider gives one type when
# asked; its destination app takes the drop. Each case prints
#
#   pasteboard-items: CASE passed | pasteboard-items: CASE FAILED (what)
#
# and the last line is "pasteboard-items: every case passed" or
# "pasteboard-items: N cases failed".

d=/usr/local/tests/pasteboard-items
t=/tmp/pasteboard-items
app=$d/DragTest.app/Contents/MacOS/DragTest
failed=0

user=$(ps -o user= -p "$(pgrep -x Dock | head -1)" 2>/dev/null | tr -d ' ')
[ -z "$user" ] || [ "$user" = root ] && user=$(id -nu 501 2>/dev/null || echo root)

as_user() {
	if [ "$user" != root ]; then
		launchctl asuser "$(id -u "$user")" /usr/bin/su -l "$user" -c "$1"
	else
		sh -c "$1"
	fi
}

pass() { echo "pasteboard-items: $1 passed"; }
fail() {
	echo "pasteboard-items: $1 FAILED ($2)"; failed=$((failed + 1))
	sed 's/^/pasteboard-items-detail: /' $t/source.out $t/dest.out 2>/dev/null | tail -40
}

expect() {
	c=$1 f=$2; shift 2
	for p in "$@"; do
		grep -Eq -- "$p" "$f" || { fail "$c" "no \"$p\""; return 1; }
	done
	pass "$c"
}

absent() {
	if grep -Eq -- "$3" "$2"; then fail "$1" "\"$3\" is there"; return 1; fi
	return 0
}

stop_apps() {
	pkill -9 -f "/DragTest.app/Contents/MacOS/DragTest -mode"
	sleep 1
}

# start MODE: the app in that mode, its output in $t/MODE.out; its view's
# center on stdout.
start() {
	: > $t/$1.out
	chown "$user" $t/$1.out
	as_user "exec '$app' -mode $1 >> $t/$1.out 2>&1" < /dev/null > /dev/null 2>&1 &
	for i in $(seq 100); do
		grep -q '^ready ' $t/$1.out && break
		sleep 0.2
	done
	sleep 1
	sed -n 's/^ready .* at \([0-9-]*\) \([0-9-]*\)$/\1 \2/p' $t/$1.out | head -1
}

stop_apps
rm -rf $t
mkdir -p $t
echo one > $t/one.txt
echo two > $t/two.txt
chown -R "$user" $t
echo "pasteboard-items: as $user"

dest=$(start dest)
source=$(start source)
echo "pasteboard-items: source at $source, destination at $dest"
if [ -z "$dest" ] || [ -z "$source" ]; then
	fail apps "an app did not start"
else
	"$app" -drag $source $dest
	for i in $(seq 200); do
		grep -q '^source ended' $t/source.out && grep -q '^dest dropped' $t/dest.out && break
		sleep 0.1
	done
	sleep 1

	# 1. The source walks its session's items: NSURL gives the two URLs at
	#    their own indexes (the third item is no URL), NSPasteboardItem
	#    reads each item and stops where the block says.
	if absent source-enumerate $t/source.out 'source enumerate NSURL idx=2' &&
	   absent source-enumerate-stop $t/source.out 'source enumerate NSPasteboardItem idx=2'; then
		expect source-enumerate $t/source.out \
		    "^source enumerate NSURL idx=0 $t/one.txt\$" \
		    "^source enumerate NSURL idx=1 $t/two.txt\$" \
		    '^source enumerate NSPasteboardItem idx=0 item\[' \
		    '^source enumerate NSPasteboardItem idx=1 item\['
	fi

	# 2. The destination in the other process sees three items, each by
	#    its index (Firefox), and the list of paths of the two files.
	expect dest-items $t/dest.out '^dest items=3$' \
	    '^dest item 0 types=.*public.file-url' '^dest item 1 types=.*public.file-url' \
	    '^dest item 2 types=public.utf8-plain-text,org.minkar.test.drag.later$' \
	    "^dest filenames=$t/one.txt $t/two.txt\$"

	# 3. Its walk: NSURL at the items' own indexes, NSPasteboardItem with
	#    each item's own data, NSString stopped by the block.
	if absent dest-enumerate $t/dest.out 'dest enumerate NSURL idx=2' &&
	   absent dest-enumerate-stop $t/dest.out 'dest enumerate NSString idx=2'; then
		expect dest-enumerate $t/dest.out \
		    "^dest enumerate NSURL idx=0 $t/one.txt\$" \
		    "^dest enumerate NSURL idx=1 $t/two.txt\$" \
		    '^dest enumerate NSString idx=0$' '^dest enumerate NSString idx=1$'
	fi

	# 4. The third item's data provider, in the source, is asked for its
	#    type with that item, while the destination reads it.
	expect item-provider $t/source.out \
	    '^source provider item=third type=org.minkar.test.drag.later$' &&
	expect item-provider-data $t/dest.out \
	    '^dest enumerate NSPasteboardItem idx=2 item\[.*\] later=given by the source$'

	# 5. The drop is done: the source is told the copy.
	expect drop $t/source.out '^source ended operation=1 asked=1$'
fi

stop_apps
if [ $failed -eq 0 ]; then
	echo "pasteboard-items: every case passed"
else
	echo "pasteboard-items: $failed cases failed"
fi
