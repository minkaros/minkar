#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# fetch.sh refuses manifests that name two releases, before it fetches
# anything. Run from anywhere; needs no network.
set -u
here=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d) || exit 2
trap 'rm -rf "$work"' EXIT
fails=0

# A tree with fetch.sh, the two manifests and a stand-in for the fetcher
# that only records it was called.
setup() {
	rm -rf "$work/t"; mkdir -p "$work/t/tools/toolchain" "$work/t/BSD/lib/libdrm"
	cp "$here/fetch.sh" "$work/t/tools/toolchain/"
	printf 'version %s\nsha256 0\n' "$1" > "$work/t/tools/toolchain/MANIFEST.bin"
	printf 'version %s\nsha256 0\n' "$2" > "$work/t/tools/toolchain/MANIFEST.src"
	printf '#!/bin/sh\necho called >> "%s/fetched"\nexit 3\n' "$work" > "$work/t/BSD/lib/libdrm/fetch.sh"
	rm -f "$work/fetched"
}
run() { sh "$work/t/tools/toolchain/fetch.sh" "$work/tc" "$work/host" "$work/cache" 2> "$work/err"; }
check() { # name expected-status expect-message expect-fetch
	st=$1; shift
	if [ "$st" != "$2" ] || { [ "$3" = yes ] && ! grep -q 'names release' "$work/err"; } ||
	    { [ "$3" = no ] && grep -q 'names release' "$work/err"; } ||
	    { [ "$4" = yes ] && [ ! -f "$work/fetched" ]; } || { [ "$4" = no ] && [ -f "$work/fetched" ]; }; then
		echo "FAIL: $1 (status $st)"; cat "$work/err"; fails=$((fails + 1))
	else
		echo "ok: $1"
	fi
}

setup 21.1.6-swift6.4.2-2 21.1.6-swift6.4.2-1; run; check $? "different releases" 1 yes no
setup 21.1.6-swift6.4.2-2 ""; run; check $? "no release in MANIFEST.src" 1 yes no
setup "" ""; run; check $? "no release in either" 1 yes no
setup 21.1.6-swift6.4.2-2 21.1.6-swift6.4.2-2; run; check $? "the same release goes on to fetch" 3 no yes
# The tree's own manifests name one release.
a=$(awk '$1 == "version" { print $2 }' "$here/MANIFEST.bin")
b=$(awk '$1 == "version" { print $2 }' "$here/MANIFEST.src")
if [ -n "$a" ] && [ "$a" = "$b" ]; then echo "ok: the tree's manifests ($a)"; else echo "FAIL: the tree's manifests ($a / $b)"; fails=$((fails + 1)); fi
[ $fails -eq 0 ]
