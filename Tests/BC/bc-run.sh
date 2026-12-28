#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# Gate BC's runner (Docs/ROADMAP.md, lane BC), in the image as
# /usr/local/tests/bc/bc-run.sh; boottest runs it over ssh for each app:
#
#   bc-run.sh NAME ARCHIVE BUNDLE EXECUTABLE [SECONDS]
#
# ARCHIVE is the app's published download (a disk image, a zip or a tar),
# copied into the VM by boottest. The app is installed as a user would:
# a disk image attached with hdiutil and the app copied to /Applications
# with ditto, a zip or a tar expanded there. Then BUNDLE's EXECUTABLE is
# started as published, with nothing inserted into it, and watched for
# SECONDS (40 by default) until it shows a window or exits; bcwatch follows
# from outside how far dyld got in it (before-main or at-start). One line says how far it
# got, then the app is quit and removed:
#
#   bc: NAME stage=N result=WORD menus=yes|no reason=TEXT
#
#   0 install      the archive could not be installed
#   1 signature    the kernel refused the signature (MinkarCodeIntegrity)
#   2 no-load      dyld could not load it (a library or symbol missing)
#   3 before-main  it ended before its libraries' initializers had run
#   4 at-start     it ended after them, before showing a window
#   5 no-window    it runs, but showed no window in SECONDS (a panel or
#                  an alert alone does not count)
#   6 window       it shows a window at the normal level
#   7 works        and then, in this order: its menus work (the app menu
#                  opened from the keyboard, its first item, About, shows
#                  a window that closes again), an action of its own
#                  checked by its effect (below, per app), Quit ends it
#                  within 30 s with no crash, and it starts again and
#                  shows its window. The reason says how far it got.
#
# menus=yes when it also shows its menu bar.
#
# An app that lives in the menu bar (LSUIElement in its Info.plist) has no
# window to show (decided 16 Dec 2026): for it, window (6) is its item in
# the menu bar, and works (7) is, in this order: a secondary click on the
# item opens its menu and Escape closes it, a click turns it on and its
# effect shows, another click turns it off and the effect ends, Quit from
# its menu ends it within 30 s with no crash and nothing it started left
# running, and a second launch shows its item again.

name=$1 archive=$2 bundle=$3 exe=$4 wait=${5:-40}
work=/private/tmp/bc/$name
watch=/usr/local/tests/bc/bcwatch
app=/Applications/$bundle
# The checks' own waits grow with WAIT: 40 s is a machine with KVM, 120 s
# (the CI, without it) three times as slow.
slow=$((wait / 40)); [ "$slow" -ge 1 ] || slow=1

report() {
	# report STAGE WORD REASON
	reason=$(printf '%s%s%s' "${note:-}" "${user:+as $user; }" "$3" | tr '\t\n' '  ' | cut -c1-300)
	echo "bc: $name stage=$1 result=$2 menus=${menus:-no} reason=$reason"
	echo "bc: $name end"
	cleanup
	exit 0
}

# ---- Above window: works ----------------------------------------------

# The app's windows on screen at the normal level.
visible() {
	/usr/local/bin/wsctl windows 2>/dev/null |
	    awk -v p="$pid" '$2 == p && $4 == "yes" && $3 == 0 { n++ } END { print n + 0 }'
}

# pause SECONDS (times $slow): what a user would wait before the next key.
pause() { sleep "$(echo "$1 $slow" | awk '{ print $1 * $2 }')"; }

# wait_for SECONDS TEST...: until TEST holds, at most SECONDS (times $slow).
wait_for() {
	_until=$(($(date +%s) + $1 * slow))
	shift
	while [ "$(date +%s)" -le $_until ]; do
		"$@" && return 0
		sleep 0.2
	done
	"$@"
}

# used: the processor time so far of the app's processes, in hundredths of
# a second (all of them: an editor's page is drawn by a helper).
used() {
	ps axo time,command | awk -v a="$app/" 'index($0, a) && !/awk/ { n = split($1, t, ":"); s = 0; for (i = 1; i <= n; i++) s = s * 60 + t[i]; u += s } END { printf "%d\n", u * 100 }'
}

# quiet SECONDS (times $slow) [COMMAND...]: until the app has done what it was asked:
# for a second and a half its processes use less than a tenth of a
# processor and its windows are the same; at most SECONDS. For a step whose
# end no window or title tells: keys that come before it go to what is
# there until then. With COMMAND, only until it succeeds, if that comes
# first (a question drawn inside a window that was there has no window or
# title of its own: Firefox's at Quit, VSCodium's about a file).
quiet() {
	_end=$(($(date +%s) + $1 * slow)); _still=0; _was=$(used); _had=$(visible)
	shift
	while [ $_still -lt 3 ] && [ "$(date +%s)" -lt $_end ]; do
		[ $# -gt 0 ] && "$@" && return 0
		sleep 0.5
		_is=$(used); _has=$(visible)
		if [ $((_is - _was)) -le 5 ] && [ "$_has" = "$_had" ]; then _still=$((_still + 1)); else _still=0; fi
		_was=$_is _had=$_has
	done
}

# The app's menu that is open: its window, or nothing.
menu() {
	/usr/local/bin/wsctl windows 2>/dev/null |
	    awk -v p="$pid" '$2 == p && $4 == "yes" && $3 == 101 { print $1; exit }'
}
menu_after() { _m=$(menu); [ -n "$_m" ] && [ "$_m" != "$1" ]; }

# The window of the app's that has the keyboard: a question it asks, or a
# panel or a sheet it opens, takes it.
keyed() { /usr/local/bin/wsctl front 2>/dev/null | sed -n "s/^front pid=$pid key window=//p"; }
asks() { _k=$(keyed); [ -n "$_k" ] && [ "$_k" != "$1" ]; }

more_than() { [ "$(visible)" -gt "$1" ]; }
exactly() { [ "$(visible)" -eq "$1" ]; }
gone() { ! alive; }
gone_or_asks() { gone || asks "$1"; }
front() { /usr/local/bin/wsctl front 2>/dev/null | grep -q "^front pid=$pid "; }
titled_or_asks() { titled "$1" || asks "$2"; }
titled() { "$keys" titles "$pid" | grep -q -F "$1"; }

# Whether the app's process (PID) crashed since FILE's copy of the kernel's
# log: the kernel keeps a corpse of a process ended by an exception and says
# so ("NAME[PID] Corpse allowed"). Minkar writes no crash report yet, so
# this is the word a crash leaves.
crashed() {
	dmesg | diff "$1" - | grep -q "\[$2\] Corpse allowed"
}

# Stops at window, saying how far works got.
short() {
	report 6 window "$shown; works: $1"
}

# The app in front, as a user's click on its window puts it.
to_front() {
	wait_for 5 front && return 0
	as_user "open -a '$app'" > /dev/null 2>&1
	wait_for 10 front
}

# Its menus: the app menu, from the keyboard (Control-F2 to the menu bar,
# Down opens the system menu, Right the app's), its first item (About)
# shows a window, and Command-W closes it.
open_about() {
	"$keys" ctrl+f2; pause 0.3	# no window tells it
	"$keys" down; wait_for 3 menu_after ""
	system=$(menu)
	"$keys" right; wait_for 3 menu_after "$system"
	"$keys" return
}

check_menus() {
	[ "$menus" = yes ] || short "menus: its menu bar is not shown"
	to_front || short "menus: it does not come to the front"
	# A first launch's question (an updater's: check automatically?)
	# answered no, as a user would, before the windows are counted.
	"$keys" esc; pause 0.3
	quiet 20
	# Until the app has its own menus: VSCodium starts with an app menu
	# whose one item is Quit, and it was chosen here.
	type "ready_$name" > /dev/null 2>&1 && "ready_$name"
	n=$(visible)
	# The keys go once more if no window came: on a loaded machine a key
	# can reach the menu bar before its menu is open (VLC, 18 Dec 2026,
	# once in three full runs). The window must still come.
	open_about
	wait_for 10 more_than "$n" || {
		"$keys" esc esc; pause 2
		open_about
		wait_for 10 more_than "$n"
	} || { "$keys" esc esc; short "menus: About (the app menu's first item) showed no window"; }
	# Command-W, or Escape in a dialog that takes no Command-W
	# (KeePassXC's and VSCodium's).
	"$keys" cmd+w
	wait_for 2 exactly "$n" || { "$keys" esc; wait_for 10 exactly "$n"; } ||
	    short "menus: the About window did not close"
}

# What an app that does not quit is doing, for the gate's log: who has the
# keyboard, its windows, its processes, and its main thread's stack.
still_there() {
	{
		/usr/local/bin/wsctl front
		/usr/local/bin/wsctl windows | awk -v p="$pid" '$2 == p'
		"$keys" titles "$pid"
		ps axo pid,ppid,stat,time,command | grep -F "$app/" | grep -v grep | cut -c1-160
		sample "$pid" 2 2>/dev/null | head -60
	} 2>&1 | sed "s/^/bc-diag: $name still: /" >&2
}

# Quit (Command-Q) ends it within 30 s, with no crash: not ended by a
# signal and no new crash report. A question it asks first is answered
# with its default button.
check_quit() {
	to_front || short "quit: it does not come to the front"
	before=$(ls /Library/Logs/DiagnosticReports ${user:+/Users/$user/Library/Logs/DiagnosticReports} 2>/dev/null | grep -c -i "$exe")
	dmesg > "$work/dmesg.quit"
	k=$(keyed)
	"$keys" cmd+q
	# Its question first, when it asks one (Firefox: close the window and
	# quit?): its default button, Quit, as a user answers it.
	quiet 6 gone_or_asks "$k"
	gone || { pause 0.3; "$keys" return; }
	wait_for 30 gone || { still_there; short "quit: still running $((30 * slow)) s after Command-Q"; }
	wait "$launcher" 2>/dev/null
	rc=$?
	[ $rc -ge 128 ] && short "quit: ended by signal $((rc - 128))"
	after=$(ls /Library/Logs/DiagnosticReports ${user:+/Users/$user/Library/Logs/DiagnosticReports} 2>/dev/null | grep -c -i "$exe")
	[ "$after" -gt "$before" ] && short "quit: a crash report was written"
	crashed "$work/dmesg.quit" "$pid" && short "quit: it crashed (the kernel kept its corpse)"
	return 0
}

# A second launch shows its window again.
check_again() {
	launch "$work/out2.txt"
	wait_for "$wait" more_than 0 || short "second launch: no window in ${wait}s"
}

works() {
	shown=$1
	type "action_$name" > /dev/null 2>&1 || short "no check of its own action yet"
	check_menus
	acted=$("action_$name") || short "action: $acted"
	check_quit
	check_again
	report 7 works "$shown; menus, About, $acted, Quit and a second launch"
}

# ---- An app in the menu bar --------------------------------------------

# Its item's middle: sets ix and iy.
item() {
	b=$("$keys" status "$pid") || return 1
	set -- $b
	ix=$(($1 + $3 / 2)) iy=$(($2 + $4 / 2))
}

# The app's windows on screen, any level.
shown_all() {
	/usr/local/bin/wsctl windows 2>/dev/null |
	    awk -v p="$pid" '$2 == p && $4 == "yes" { n++ } END { print n + 0 }'
}
all_more_than() { [ "$(shown_all)" -gt "$1" ]; }
all_exactly() { [ "$(shown_all)" -eq "$1" ]; }

# Stops at window, saying how far works got, and what panel it shows if
# it shows one (a panel the app holds up takes every click).
short_item() {
	why=$1
	b=$("$keys" panel "$pid") && set -- $b && b=" (it shows a panel, $3x$4, at $1,$2)"
	short "$why${b:-}"
}

# What each app's click turns on, checked by its effect: on_NAME says
# whether it is on, left_NAME prints what of it is still running once the
# app has quit.
on_KeepingYouAwake() { pgrep -P "$pid" -x caffeinate > /dev/null; }
left_KeepingYouAwake() { pgrep -x caffeinate | tr '\n' ' '; }
effect_KeepingYouAwake="caffeinate running"

off() { ! "on_$name"; }

works_item() {
	shown=$1
	type "on_$name" > /dev/null 2>&1 || short "no check of its own action yet"
	eval effect=\$effect_$name
	# Settled: what it shows by itself at start comes first.
	quiet 10
	item || short_item "its item in the menu bar is gone"
	n=$(shown_all)
	"$keys" click "$ix" "$iy" right
	wait_for 5 all_more_than "$n" || short_item "menu: a secondary click on its item opened no menu"
	"$keys" esc
	wait_for 5 all_exactly "$n" || short_item "menu: Escape did not close its menu"
	"on_$name" && short_item "it is on before a click"
	"$keys" click "$ix" "$iy"
	wait_for 5 "on_$name" || short_item "a click on its item did not turn it on ($effect)"
	"$keys" click "$ix" "$iy"
	wait_for 5 off
	"on_$name" && short_item "a second click did not turn it off ($effect)"
	# Quit, the last item of its menu (Up from the open menu chooses the
	# last item).
	before=$(ls /Library/Logs/DiagnosticReports ${user:+/Users/$user/Library/Logs/DiagnosticReports} 2>/dev/null | grep -c -i "$exe")
	dmesg > "$work/dmesg.quit"
	"$keys" click "$ix" "$iy" right; wait_for 5 all_more_than "$n"; pause 0.3
	"$keys" up return
	wait_for 30 gone || short_item "quit: still running 30 s after Quit from its menu"
	wait "$launcher" 2>/dev/null
	rc=$?
	[ $rc -ge 128 ] && short "quit: ended by signal $((rc - 128))"
	after=$(ls /Library/Logs/DiagnosticReports ${user:+/Users/$user/Library/Logs/DiagnosticReports} 2>/dev/null | grep -c -i "$exe")
	[ "$after" -gt "$before" ] && short "quit: a crash report was written"
	crashed "$work/dmesg.quit" "$pid" && short "quit: it crashed (the kernel kept its corpse)"
	left=$("left_$name")
	[ -z "$left" ] || short "quit: left running what it started (pid $left)"
	launch "$work/out2.txt"
	wait_for "$wait" item || short "second launch: no item in the menu bar in ${wait}s"
	report 7 works "$shown; its menu, on and off ($effect), Quit and a second launch"
}

# ---- Each app's action, checked by its effect (stdout: what it did) -----

# A file of the user's, for an app to open (opened as from Files).
user_file() {
	f=$work/$1
	printf '%s' "$2" > "$f"
	[ -n "$user" ] && chown "$user" "$f"
	chmod 666 "$f"
}

action_TextMate() {
	user_file note.txt "hello
"
	n=$(visible)
	as_user "open -a '$app' '$work/note.txt'" > /dev/null 2>&1
	wait_for 10 titled note.txt || { echo "its document window did not open"; return 1; }
	"$keys" text:minkar cmd+s
	wait_for 5 grep -q '^minkarhello$' "$work/note.txt" ||
	    { echo "typed and saved: the file has '$(head -c 40 "$work/note.txt")'"; return 1; }
	"$keys" cmd+w
	echo "a document typed into and saved"
}

action_LibreOffice() {
	user_file note.txt "hello
"
	as_user "open -a '$app' '$work/note.txt'" > /dev/null 2>&1
	wait_for 40 titled note.txt || { echo "its document window did not open (its windows: $("$keys" titles "$pid" | tr '\n' '|'))"; return 1; }
	# Its title comes before the document has loaded and its first
	# launch's welcome dialog shows.
	quiet 20
	# That dialog, closed as a user would.
	"$keys" esc; quiet 5
	k=$(keyed)
	"$keys" text:minkar cmd+s
	# Its question: keep the plain text format? Its buttons are reached
	# with Tab, then Left (Use ODF Format) and Right (Use Text Format).
	# (The dialog opens with no control focused yet, so Return alone does
	# nothing: to be looked at in VCL's focus on Minkar.)
	wait_for 5 asks "$k"; quiet 5
	"$keys" tab; pause 0.5
	"$keys" left; pause 0.5
	"$keys" right; pause 0.5
	"$keys" return
	wait_for 10 grep -q '^minkarhello' "$work/note.txt" ||
	    { echo "typed and saved: the file has '$(head -c 40 "$work/note.txt")'"; return 1; }
	"$keys" cmd+w
	echo "a text document typed into and saved"
}

ready_VSCodium() { wait_for 30 titled Welcome; quiet 20; }
action_VSCodium() {
	# Opened as from Files: its window takes the file's name before the
	# editor is there (it crashed as it came, 24 Dec 2026), so what is
	# typed must reach the file.
	user_file note.txt "hello
"
	k=$(keyed)
	as_user "open -a '$app' '$work/note.txt'" > /dev/null 2>&1
	# In a window with no folder it asks whether to open a file it was not
	# told to trust: Open, its default button, as a user would.
	quiet 10 titled_or_asks note.txt "$k"
	titled note.txt || { quiet 3; "$keys" return; }
	wait_for 20 titled note.txt || { echo "the file's window did not open (its windows: $("$keys" titles "$pid" | tr '\n' '|'))"; return 1; }
	quiet 20
	"$keys" text:minkar; pause 0.5
	"$keys" cmd+s
	wait_for 10 grep -q '^minkarhello$' "$work/note.txt" ||
	    { echo "typed and saved: the file has '$(head -c 40 "$work/note.txt")'"; return 1; }
	"$keys" cmd+w
	echo "a text file typed into and saved"
}

action_HexFiend() {
	user_file data.bin AAAAAAAAAAAAAAAA
	printf 'BAAAAAAAAAAAAAAAA' > "$work/expected.bin"
	as_user "open -a '$app' '$work/data.bin'" > /dev/null 2>&1
	wait_for 10 titled data.bin || { echo "the file's window did not open"; return 1; }
	# Typed in the hex column: the byte 0x42 at the start (inserted).
	"$keys" text:42; pause 0.5
	k=$(keyed)
	"$keys" shift+cmd+s; wait_for 5 asks "$k"; pause 0.5
	"$keys" cmd+a text:copy.bin; pause 0.5
	"$keys" return
	wait_for 10 test -f "$work/copy.bin" || { echo "Save As wrote no copy"; return 1; }
	cmp -s "$work/copy.bin" "$work/expected.bin" ||
	    { echo "the copy is not the file with its byte typed: $(od -An -c "$work/copy.bin" | head -1)"; return 1; }
	"$keys" cmd+w
	echo "a byte typed into a file and a copy saved"
}

action_Platypus() {
	user_file hello.sh "#!/bin/sh
echo platypus-ok > '$work/ran.txt'
"
	chmod 755 "$work/hello.sh"
	home=$(eval echo "~$user")
	rm -rf "$home/Hello.app"
	# Opened in it, a script is the new app's script (named after it).
	as_user "open -a '$app' '$work/hello.sh'" > /dev/null 2>&1
	quiet 10
	k=$(keyed)
	"$keys" return; wait_for 5 asks "$k"; quiet 5	# Create App, the default button
	"$keys" return		# its save panel: the home folder
	wait_for 30 test -x "$home/Hello.app/Contents/MacOS/Hello" || { echo "no app made from the script"; return 1; }
	as_user "open '$home/Hello.app'" > /dev/null 2>&1
	wait_for 15 grep -q '^platypus-ok$' "$work/ran.txt" || { echo "the app made does not run its script"; return 1; }
	pkill -f "^$home/Hello.app/" 2>/dev/null
	rm -rf "$home/Hello.app"
	echo "an app made from a script runs it"
}

action_Firefox() {
	printf '<html><head><title>Minkar gate BC</title></head><body>BC</body></html>' > "$work/page.html"
	chmod 644 "$work/page.html"
	as_user "'$app/Contents/MacOS/$exe' -new-window 'file://$work/page.html'" > /dev/null 2>&1
	wait_for 20 titled "Minkar gate BC" || { echo "the local page's title is not shown"; return 1; }
	"$keys" cmd+w
	echo "a local page loaded, its title shown"
}

action_Sloth() {
	# Its list: a row selected and copied gives an open file's path.
	"$keys" esc; pause 1	# the updater's first question, if it asks
	# Along the window's key views (Tab) to the list, its first row chosen
	# (Down) and copied; Escape closes a pop-up Down may have opened.
	got=
	for n in $(seq 20); do
		printf '' | as_user pbcopy > /dev/null 2>&1
		"$keys" tab down; pause 0.3
		"$keys" cmd+c; pause 0.5
		got=$(as_user pbpaste 2>/dev/null | head -1)
		[ -n "$got" ] && break
		"$keys" esc
	done
	[ -n "$got" ] || { echo "its list has no rows to choose and copy"; return 1; }
	echo "its list of open files has rows ($got)"
}

action_iTerm2() {
	# Its terminal runs the user's shell: a command typed into it makes a
	# file, in a directory the user may write to.
	mkdir -p "$work/typed"
	[ -n "$user" ] && chown "$user" "$work/typed"
	chmod 755 "$work/typed"
	# The Escape sent before its menus went to the shell, which joins it to
	# the next key (Escape-t): Control-C first gives a clean line.
	"$keys" ctrl+c; pause 0.5
	"$keys" text:"touch $work/typed/bc" return
	wait_for 15 test -e "$work/typed/bc" ||
	    { echo "a command typed into its terminal made no file (its windows: $("$keys" titles "$pid" | tr '\n' '|'))"; return 1; }
	# And its output is seen: ten lines of text, on one background (it drew
	# them all at the top of a see-through window, and the command ran all
	# the same: 24 Dec 2026).
	# A script of its own: bckeys does not type every character.
	{
		echo clear
		for i in 0 1 2 3 4 5 6 7 8 9; do echo "echo HHHHHHHHHHHHHHHHHHHHHHHHHHHHHHHHHHHHHHHH$i"; done
	} > "$work/typed/ten"
	chmod 644 "$work/typed/ten"
	"$keys" text:"sh $work/typed/ten" return
	wait_for 10 ten_lines || { echo "its terminal does not show ten lines of text ($(lines_seen))"; return 1; }
	echo "a command typed into its terminal ran, its ten lines of text seen"
}

# What is seen inside the app's largest window, under its title bar.
lines_seen() {
	r=$(/usr/local/bin/wsctl windows 2>/dev/null | awk -v p="$pid" '$2 == p && $4 == "yes" && $3 == 0 {
	    split($5, o, ","); split($6, s, "x"); if (s[1] * s[2] > a) { a = s[1] * s[2]; r = o[1] " " o[2] " " s[1] " " s[2] } } END { print r }')
	[ -n "$r" ] || { echo "no window"; return; }
	rm -f "$work/screen.png"
	/usr/sbin/screencapture -x "$work/screen.png" > /dev/null 2>&1
	/usr/bin/python3 -I /usr/local/tests/bc/bc-lines.py "$work/screen.png" $r 2>&1 | tail -1
}
ten_lines() { lines_seen | grep -q "^lines=1[0-2] background=[6-9][0-9]%"; }

action_Skim() {
	cp /usr/local/tests/bc/bc.pdf "$work/bc.pdf" 2>/dev/null || { echo "no test PDF"; return 1; }
	chmod 644 "$work/bc.pdf"
	as_user "open -a '$app' '$work/bc.pdf'" > /dev/null 2>&1
	wait_for 15 titled bc.pdf || { echo "the PDF's window did not open"; return 1; }
	"$keys" cmd+w
	echo "a PDF opened"
}

action_VLC() {
	# Ten seconds of silence, 8 kHz mono 8-bit (a WAV header, then the
	# samples at their middle value), opened as from Files: its window takes
	# the file's name while it plays (a shorter file may end before it is
	# seen).
	{
		printf 'RIFF\244\070\001\000WAVEfmt '
		printf '\020\000\000\000\001\000\001\000\100\037\000\000\100\037\000\000\001\000\010\000'
		printf 'data\200\070\001\000'
		head -c 80000 /dev/zero | tr '\000' '\200'
	} > "$work/tone.wav"
	[ -n "$user" ] && chown "$user" "$work/tone.wav"
	chmod 644 "$work/tone.wav"
	as_user "open -a '$app' '$work/tone.wav'" > /dev/null 2>&1
	wait_for 15 titled tone.wav || { echo "the sound file's name is not on its window (its windows: $("$keys" titles "$pid" | tr '\n' '|'))"; return 1; }
	echo "a sound file opened, its name on the window"
}

# Its first launch shows two windows, its Highlights and, later, the welcome
# window: both there before the windows are counted.
ready_IINA() { wait_for 40 more_than 1; quiet 20; }
action_IINA() {
	# The silent WAV of VLC's check, opened as from Files: IINA's player
	# window takes the file's name while it plays.
	{
		printf 'RIFF\244\070\001\000WAVEfmt '
		printf '\020\000\000\000\001\000\001\000\100\037\000\000\100\037\000\000\001\000\010\000'
		printf 'data\200\070\001\000'
		head -c 80000 /dev/zero | tr '\000' '\200'
	} > "$work/tone.wav"
	[ -n "$user" ] && chown "$user" "$work/tone.wav"
	chmod 644 "$work/tone.wav"
	as_user "open -a '$app' '$work/tone.wav'" > /dev/null 2>&1
	wait_for 20 titled tone.wav || {
		# What IINA said last (its log, when it keeps one) and whether it runs.
		_log=$(ls -t /Users/${user:-root}/Library/Logs/com.colliderli.iina/*/iina.log 2>/dev/null | head -1)
		echo "the sound file's name is not on its window (its windows: $("$keys" titles "$pid" | tr '\n' '|'); $(kill -0 "$pid" 2>/dev/null && echo running || echo gone)${_log:+; last: $(grep -v '\]\[[dv]\]' "$_log" | tail -1 | cut -c1-200)})"
		# Where its main thread is, and what it logged, for the cause
		# (22 Dec 2026): on the console, not in the reason.
		if kill -0 "$pid" 2>/dev/null && command -v sample > /dev/null; then
			sample "$pid" 2 -file "$work/iina-sample.txt" > /dev/null 2>&1
			sed -n '1,120p' "$work/iina-sample.txt" 2>/dev/null | sed 's/^/bc-diag: IINA sample: /' >&2
		fi
		/usr/local/bin/wsctl windows 2>/dev/null | awk -v p="$pid" '$2 == p' | sed 's/^/bc-diag: IINA window: /' >&2
		log show --last 2m --style compact --predicate 'process == "IINA"' 2>/dev/null | grep -v 'convertFont\|unable to match any font' | tail -60 | sed 's/^/bc-diag: IINA log: /' >&2
		return 1
	}
	echo "a sound file opened, its name on the window"
}

action_KeePassXC() {
	# A new database (Shift-Command-N: its wizard, name, encryption, then
	# a password strong enough that it asks nothing more, twice), saved
	# as bc.kdbx in the user's folder (its save panel opens there), an
	# entry added (Command-N, its title) and saved (Command-S), closed
	# (Command-W) and opened again with its password; the file then lists
	# the entry (the app's own command line tool, from its bundle).
	password=Minkar-gate-BC-7zVx2Lp-94kTz
	db=$(eval echo "~${user:-root}")/bc.kdbx
	rm -f "$db"
	# Keys that come while the app works wait for it, and the first is taken
	# before the new page's field is ready for it: each page is given its
	# time (quiet).
	k=$(keyed)
	"$keys" shift+cmd+n; wait_for 5 asks "$k"; quiet 30
	"$keys" text:bc; pause 0.5
	"$keys" return; quiet 30	# the name: Continue
	# Its encryption: Continue. The app measures the machine, a second or,
	# on a slow one, many, with this page still there.
	"$keys" return; quiet 30
	# Into the password's field with the mouse, as a user would (the
	# wizard is the app's front window; Qt asks a mouse event more than a
	# key's).
	at=$(/usr/local/bin/wsctl windows 2>/dev/null | awk -v p="$pid" \
	    '$2 == p && $4 == "yes" && $3 == 0 { split($5, o, ","); print o[1] + 468, o[2] + 147; exit }')
	"$keys" click $at; pause 0.5
	alive || { echo "the app quit at a click: $(grep -v -e '^ *$' "$work/out.txt" | tail -2 | tr '\n' ' ')"; return 1; }
	"$keys" text:$password tab text:$password; pause 0.5
	"$keys" return			# the password: Done
	# Its save panel comes once the key is derived (a second or more),
	# with the name's base selected: the name typed replaces it, the
	# extension stays.
	wait_for 20 "$keys" panel "$pid" > /dev/null || {
		alive || { echo "the app quit making a database: $(grep -v -e '^ *$' "$work/out.txt" | tail -2 | tr '\n' ' ')"; return 1; }
		echo "no save panel for the new database (its windows: $("$keys" titles "$pid" | tr '\n' '|'))"; return 1
	}
	pause 0.5
	"$keys" text:bc; pause 0.5
	"$keys" return
	wait_for 20 test -s "$db" || { echo "the new database was not saved (its windows: $("$keys" titles "$pid" | tr '\n' '|'))"; return 1; }
	quiet 10
	"$keys" cmd+n; quiet 30
	"$keys" text:bc-entry; pause 0.5
	"$keys" return; quiet 10
	"$keys" cmd+s; quiet 10
	"$keys" cmd+w; quiet 10
	as_user "open -a '$app' '$db'" > /dev/null 2>&1
	wait_for 15 titled Locked || { echo "the database was not asked for its password again (its windows: $("$keys" titles "$pid" | tr '\n' '|'))"; return 1; }
	quiet 10
	"$keys" text:$password return
	wait_for 20 titled "bc - KeePassXC" || { echo "the database did not open again (its windows: $("$keys" titles "$pid" | tr '\n' '|'))"; return 1; }
	listed=$(printf '%s\n' "$password" | "$app/Contents/MacOS/keepassxc-cli" ls -q "$db" 2>&1)
	case $listed in
	*bc-entry*) ;;
	*) echo "the saved database does not list its entry: $(echo "$listed" | head -2 | tr '\n' ' ')"; return 1 ;;
	esac
	"$keys" cmd+w
	rm -f "$db"
	echo "a database made, an entry added, saved and opened again"
}

# A sheet of the app's on screen: a window at the normal level narrower
# than its browser (an alert or a sheet of the browser's).
sheet_up() {
	/usr/local/bin/wsctl windows 2>/dev/null |
	    awk -v p="$pid" '$2 == p && $4 == "yes" && $3 == 0 { split($6, s, "x"); if (s[1] + 0 < 500) f = 1 } END { exit !f }'
}

action_Cyberduck() {
	# An SFTP bookmark (a .duck file, opened as from Files) to this
	# machine's own server, the session's user signing in with a key made
	# for it, in a folder of two files. The server's fingerprint is
	# allowed (Return, its default button) each time it is asked; then a
	# folder made from the browser (Shift-Command-N, its name, Return) is
	# on disk: the connection listed the folder and changed it.
	[ -n "$user" ] || { echo "no session user to sign in as"; return 1; }
	home=$(eval echo "~$user")
	dir=$home/bc-dir key=$home/.ssh/bc-gate-key
	rm -rf "$dir"
	mkdir -p "$dir" "$home/.ssh"
	touch "$dir/bc-listed-one.txt" "$dir/bc-listed-two.txt"
	rm -f "$key" "$key.pub"
	ssh-keygen -q -t ed25519 -N '' -C bc-gate -f "$key" || { echo "no key made for the login"; return 1; }
	authorized=$home/.ssh/authorized_keys
	if [ -f "$authorized" ]; then cp -p "$authorized" "$work/authorized_keys.before"; else : > "$work/authorized_keys.none"; fi
	cat "$key.pub" >> "$authorized"
	chown -R "$user" "$dir" "$home/.ssh"
	chmod 700 "$home/.ssh"
	chmod 600 "$authorized" "$key"
	cat > "$work/bc.duck" <<-EOF
	<?xml version="1.0" encoding="UTF-8"?>
	<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
	<plist version="1.0"><dict>
	<key>Protocol</key><string>sftp</string>
	<key>Nickname</key><string>bc-gate</string>
	<key>Hostname</key><string>127.0.0.1</string>
	<key>Port</key><string>22</string>
	<key>Username</key><string>$user</string>
	<key>Path</key><string>$dir</string>
	<key>Private Key File</key><string>$key</string>
	</dict></plist>
	EOF
	chown "$user" "$work/bc.duck"
	chmod 644 "$work/bc.duck"
	as_user "open -a '$app' '$work/bc.duck'" > /dev/null 2>&1
	# Its fingerprint question (once per connection it opens) before the
	# browser has its title (the bookmark's name, once connected); then,
	# three seconds with the title and no question, the new folder is
	# asked for, and asked again while it is not there.
	quiet=0 asked=0 seen=no
	for i in $(seq 60); do
		[ -d "$dir/bc-made" ] && break
		if sheet_up; then
			seen=yes
			if [ $asked -eq 0 ]; then "$keys" return; quiet=0; fi
			pause 1
			continue
		fi
		[ $asked -gt 0 ] && asked=$((asked - 1))
		titled bc-gate && { seen=yes; quiet=$((quiet + 1)); }
		if [ $quiet -ge 3 ] && [ $asked -eq 0 ]; then
			"$keys" shift+cmd+n
			wait_for 5 sheet_up && {
				pause 0.5
				"$keys" text:bc-made; pause 0.5
				"$keys" return
			}
			asked=5
		fi
		pause 1
	done
	made=no
	[ -d "$dir/bc-made" ] && made=yes
	"$keys" cmd+w; quiet 5
	cyberduck_restore
	[ $seen = yes ] || { echo "the bookmark opened no browser (its windows: $("$keys" titles "$pid" | tr '\n' '|'))"; return 1; }
	[ $made = yes ] || { echo "no folder made over SFTP (its windows: $("$keys" titles "$pid" | tr '\n' '|'))"; return 1; }
	echo "an SFTP bookmark opened, its folder listed and a folder made in it"
}

# The user's own login keys and folder as they were.
cyberduck_restore() {
	if [ -f "$work/authorized_keys.before" ]; then cp -p "$work/authorized_keys.before" "$authorized"; else rm -f "$authorized"; fi
	rm -f "$key" "$key.pub"
	rm -rf "$dir"
}

action_Transmission() {
	# A torrent of one 15-byte file (bc-sample.txt, "minkar gate BC" and
	# a newline; one piece, its SHA-1 written in), with no tracker, opened
	# as from Files: Transmission shows it by its name.
	printf 'd4:infod6:lengthi15e4:name13:bc-sample.txt12:piece lengthi16384e6:pieces20:\376U\254\241\347\251l\364,\004\035VR6\177\210\351$xBee' \
	    > "$work/bc-sample.torrent"
	[ -n "$user" ] && chown "$user" "$work/bc-sample.torrent"
	chmod 644 "$work/bc-sample.torrent"
	as_user "open -a '$app' '$work/bc-sample.torrent'" > /dev/null 2>&1
	wait_for 15 titled bc-sample || { echo "the torrent is not shown (its windows: $("$keys" titles "$pid" | tr '\n' '|'))"; return 1; }
	echo "a torrent opened, its name shown"
}

# A child that ended stays a zombie until waited for, and kill -0 still
# finds it.
alive() {
	s=$(ps -o stat= -p "$pid" 2>/dev/null)
	[ -n "$s" ] && [ "${s#Z}" = "$s" ]
}

cleanup() {
	# Where a process faulted, if one did (bccatch), into the gate's log.
	if [ -n "${catcher:-}" ]; then
		kill -INT "$catcher" 2>/dev/null; wait "$catcher" 2>/dev/null; catcher=
		sed -n '/^fault: /,$p' "$work/faults.txt" 2>/dev/null | head -500 | cut -c1-200 | sed "s/^/bc-diag: $name /" >&2
	fi
	[ -n "${policy:-}" ] && rm -f "$policy"
	[ -n "$pid" ] && kill "$pid" 2>/dev/null
	[ -n "$pid" ] && { wait_for 2 gone; kill -9 "$pid" 2>/dev/null; }
	# What the app made in the user's Library while it ran (profiles,
	# caches: Firefox's is large), so the apps after
	# it have the disk this one had.
	if [ -n "${library:-}" ] && [ -f "$work/library.before" ]; then
		find "$library" -mindepth 1 -maxdepth 2 2>/dev/null | sort > "$work/library.after"
		comm -13 "$work/library.before" "$work/library.after" | while read -r made; do
			rm -rf "$made"
		done
	fi
	[ -d "$work/mnt" ] && hdiutil detach -force "$work/mnt" > /dev/null 2>&1
	rm -rf "$app" "$work" "$archive"
}

rm -rf "$work" "$app"
mkdir -p "$work"

# The desktop session is up when the Dock runs.
for i in $(seq 120); do pgrep -x Dock > /dev/null && break; sleep 1; done

# Install it.
magic=$(head -c 4 "$archive" | od -An -c | tr -d ' ')
if [ "$(tail -c 512 "$archive" | head -c 4)" = koly ]; then
	mkdir -p "$work/mnt"
	if ! hdiutil attach -nobrowse -readonly -mountpoint "$work/mnt" "$archive" > "$work/attach.txt" 2>&1; then
		# What hdiutil says to do with a format it reads but does not
		# attach yet (LZMA, ULMO): convert it, and say so.
		grep -q "hdiutil convert" "$work/attach.txt" ||
		    report 0 install "hdiutil attach: $(tail -1 "$work/attach.txt")"
		note="installed after hdiutil convert ($(sed -n 's/.*attach failed - //p' "$work/attach.txt" | cut -d';' -f1)); "
		hdiutil convert "$archive" -format UDZO -o "$work/converted.dmg" > "$work/convert.txt" 2>&1 ||
		    report 0 install "hdiutil convert: $(tail -1 "$work/convert.txt")"
		hdiutil attach -nobrowse -readonly -mountpoint "$work/mnt" "$work/converted.dmg" > "$work/attach.txt" 2>&1 ||
		    report 0 install "hdiutil attach after convert: $(tail -1 "$work/attach.txt")"
	fi
	src=$(find "$work/mnt" -maxdepth 2 -name "$bundle" -type d | head -1)
	[ -n "$src" ] || report 0 install "no $bundle in the disk image"
	ditto "$src" "$app" || report 0 install "ditto from the disk image failed"
	hdiutil detach "$work/mnt" > /dev/null 2>&1
elif [ "$magic" = 'PK\003\004' ]; then
	ditto -x -k "$archive" "$work/x" || report 0 install "ditto could not expand the zip"
	src=$(find "$work/x" -maxdepth 3 -name "$bundle" -type d | head -1)
	[ -n "$src" ] || report 0 install "no $bundle in the zip"
	mv "$src" "$app"
else
	mkdir -p "$work/x"
	tar -xf "$archive" -C "$work/x" || report 0 install "tar could not expand the archive"
	src=$(find "$work/x" -maxdepth 3 -name "$bundle" -type d | head -1)
	[ -n "$src" ] || report 0 install "no $bundle in the archive"
	mv "$src" "$app"
fi
rm -f "$archive"
[ -x "$app/Contents/MacOS/$exe" ] || report 0 install "no executable $exe in $bundle"

# Start it as the user who owns the desktop session, as a user would
# (some apps refuse to run as root), in that user's launchd context
# (launchctl asuser: a sandboxed helper may not look the per-user context
# up itself; Firefox's GPU process then draws nothing) and with the user's
# login environment (su -l: its HOME, where apps keep their profiles); as
# root when root owns it.
dmesg > "$work/dmesg.before"
/usr/local/tests/bc/bccatch > "$work/faults.txt" 2>&1 < /dev/null &
catcher=$!
cd /
keys=/usr/local/tests/bc/bckeys
# The session's owner is the Dock's.
user=$(ps -o user= -p "$(pgrep -x Dock | head -1)" 2>/dev/null | tr -d ' ')
# A session owned by root (test images): the first local user, whose
# apps the window server shows in that session just as well.
[ "$user" = root ] && user=$(id -nu 501 2>/dev/null || echo root)
[ -n "$user" ] && [ "$user" != root ] && id "$user" > /dev/null 2>&1 || user=
[ -n "$user" ] && chown -R "$user" "$work"

# A command as the session's user (in its launchd context, with its login
# environment), or as root.
as_user() {
	if [ -n "$user" ]; then
		launchctl asuser "$(id -u "$user")" /usr/bin/su -l "$user" -c "$1"
	else
		sh -c "$1"
	fi
}

# Starts the app (OUT: its output file); sets launcher and pid.
launch() {
	# The watcher first: it waits for the app's process (decided 12 Dec
	# 2026: the published binary, nothing inserted).
	"$watch" "$work/dyld.txt" "$app/Contents/MacOS/$exe" "$wait" > /dev/null 2>&1 &
	as_user "exec '$app/Contents/MacOS/$exe'" \
	    > "$1" 2>&1 < /dev/null &
	launcher=$!
	# The app's own process: the newest whose command line starts with its
	# executable (launchctl's and su's name it later on theirs).
	pid=$launcher
	for i in $(seq 25); do
		p=$(pgrep -n -f "^$app/Contents/MacOS/$exe( |\$)")
		[ -n "$p" ] && { pid=$p; break; }
		sleep 0.2
	done
}

# Firefox updates itself over the VM's network, and its
# update window then comes in front of everything the gate checks: its
# enterprise policy (the computer's preferences, not the app) turns it off,
# for a gate that gives the same results each time.
case "$bundle" in
Firefox.app)
	domain=org.mozilla.$(echo "${bundle%.app}" | tr 'A-Z' 'a-z')
	defaults write "/Library/Preferences/$domain" EnterprisePoliciesEnabled -bool true
	defaults write "/Library/Preferences/$domain" DisableAppUpdate -bool true
	policy=/Library/Preferences/$domain.plist
	;;
esac

library=$(eval echo "~${user:-root}")/Library
find "$library" -mindepth 1 -maxdepth 2 2>/dev/null | sort > "$work/library.before"
# Cyberduck looks for its updates over the VM's network, and its update
# window then comes in front of what the gate checks; on its first Quit it
# asks for a donation, and its default button opens the project's web page
# in a browser. Its own preferences, as the user sets them (Preferences'
# "Automatically check for updates" off; the question's "Don't show again
# for this version"), written as the user's before it starts, for a gate
# that gives the same results each time; the file is new, so the cleanup
# removes it.
case "$bundle" in
Cyberduck.app)
	version=$(defaults read "$app/Contents/Info" CFBundleShortVersionString 2>/dev/null)
	as_user "defaults write ch.sudo.cyberduck update.check -string false; defaults write ch.sudo.cyberduck donate.reminder -string '$version'"
	;;
esac
launch "$work/out.txt"

# A first-run question some apps ask before their window, answered once
# as a user answers it, with the choice that turns on no network access
# and no updates (decided 16 Dec 2026); the checks that follow are the
# same as for any app. VLC asks whether to look up album art and metadata
# online: "No, Thanks", clicked (no key chooses it: Return is the other
# button, Escape cancels the alert). AppKit lays the alert's buttons out
# from its bottom right; that one's middle is 321 points left of the
# panel's right edge and 32 above its bottom.
case "$bundle" in
VLC.app)	question="321 32" ;;
*)		question= ;;
esac

# An app in the menu bar: its item is its window.
inbar=no
[ "$(defaults read "$app/Contents/Info" LSUIElement 2>/dev/null)" = 1 ] && inbar=yes

window=no menus=no asked=0
for i in $(seq "$wait"); do
	sleep 1
	alive || break
	# A click that comes before the panel takes events is lost: while it
	# is still there, clicked again, as a user would, up to 3 times.
	if [ -n "$question" ] && [ "$asked" -lt 3 ] && bounds=$("$keys" panel "$pid"); then
		[ "$asked" -eq 0 ] && sleep 1
		echo "$bounds $question" | {
			read -r x y w h left up
			"$keys" click $((x + w - left)) $((y + h - up))
		}
		asked=$((asked + 1))
		sleep 2
		continue
	fi
	if [ $inbar = yes ] && item; then
		window=yes
		break
	fi
	list=$(/usr/local/bin/wsctl windows 2>/dev/null)
	if printf '%s\n' "$list" | awk -v p="$pid" '$2 == p && $4 == "yes" && $3 == 24 { f = 1 } END { exit !f }'; then
		menus=yes
	fi
	if printf '%s\n' "$list" | awk -v p="$pid" '$2 == p && $4 == "yes" && $3 == 0 { f = 1 } END { exit !f }'; then
		window=yes
		# Its menu bar may come a little after its first window, which
		# may be a picture shown while it starts (LibreOffice): up to
		# 10 s, or the whole wait on a slow machine.
		for j in $(seq $((slow > 1 ? wait : 10))); do
			sleep 1
			/usr/local/bin/wsctl windows 2>/dev/null | awk -v p="$pid" '$2 == p && $4 == "yes" && $3 == 24 { f = 1 } END { exit !f }' && { menus=yes; break; }
		done
		break
	fi
done

# How long its window took, the processor time it used meanwhile and the
# machine's load (on the console, not in the reason): a slow start that
# works (load) tells itself from one that waits on something (a block).
echo "bc-diag: $name window=$window after ${i}s; cpu $(ps -o time= -p "$pid" 2>/dev/null | tr -d ' '); load $(sysctl -n vm.loadavg 2>/dev/null)" >&2
if alive; then
	if [ $window = yes ] && [ $inbar = yes ]; then
		works_item "its item in the menu bar at $ix,$iy"
	fi
	if [ $window = yes ]; then
		shown="$(/usr/local/bin/wsctl windows | awk -v p="$pid" '$2 == p && $4 == "yes" && $3 == 0 { print "a window at " $5 ", " $6; exit }')"
		works "$shown"
	fi
	panel=$(/usr/local/bin/wsctl windows | awk -v p="$pid" '$2 == p && $4 == "yes" && $3 > 0 && $3 < 24 { print "only a panel, " $6 ", at level " $3; exit }')
	report 5 no-window "running after ${wait}s without a document window${panel:+ ($panel)}; $(grep -v -e '^ *$' -e "^Couldn't spawn command" "$work/out.txt" | tail -1)"
fi

wait "$launcher"
rc=$?
dmesg > "$work/dmesg.after"
# From the policy's own words on: a kernel line printed without a newline
# before it (a TCP connection's summary) or a timestamp is not the reason.
# Only a refusal of one of the app's own files: another program's (a
# test's leftover) is not the app's.
refused=$(diff "$work/dmesg.before" "$work/dmesg.after" | grep -o "MinkarCodeIntegrity: refused.*" | grep -F "$app/" | head -1)
[ -n "$refused" ] && report 1 signature "$refused"
dyld=$(grep -m 3 -E "Library not loaded|Symbol not found|Referenced from|Reason: " "$work/out.txt" | sed 's/^ *//' | tr '\n' ' ')
[ -n "$dyld" ] && report 2 no-load "$dyld"
# launchctl asuser says "Couldn't spawn command" whenever the command
# ends with a status other than 0: the app's own last line says more.
last=$(grep -v -e '^ *$' -e "^Couldn't spawn command" "$work/out.txt" | tail -1)
# An uncaught exception says more than its stack's last frame.
exception=$(grep -m 1 -o "Terminating app due to uncaught exception.*" "$work/out.txt" ||
    grep -m 1 -o "NSApplication got exception: .*" "$work/out.txt")
[ -n "$exception" ] && last="$exception"
# Its stack, as Foundation prints it, into the gate's log (not the
# report): where the app was when it stopped.
[ -n "$exception" ] && sed -n '/^\*\*\* First throw call stack:/,+20p' "$work/out.txt" | sed 's/^/bc: stack /'
# A Java virtual machine that stops writes its own report and names it last:
# its head and the thread's stack go into the gate's log.
jvm=$(grep -o '/[^ ]*/hs_err_pid[0-9]*\.log' "$work/out.txt" | tail -1)
[ -f "$jvm" ] && sed -n -e '1,30p' -e '/^Stack: /,/^$/p' "$jvm" | head -80 | sed 's/^/bc: jvm /'
crashed "$work/dmesg.before" "$pid" && last="it crashed (the kernel kept its corpse); $last"
sleep 0.5
if ! grep -q '^init$' "$work/dyld.txt" 2>/dev/null; then
	report 3 before-main "exit status $rc; $last"
fi
report 4 at-start "exit status $rc$(grep -q '^main$' "$work/dyld.txt" && echo ', after its main started'); $last"
