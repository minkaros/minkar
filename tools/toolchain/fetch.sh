#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# The toolchain Minkar builds with (Docs/Structure.md, R1): a release of
# minkaros/minkar-toolchain, its two archives pinned by URL and SHA-256 in
# MANIFEST.bin (the toolchain built, with its host build of LLVM) and
# MANIFEST.src (its sources at the release's tag).
#
#   fetch.sh TOOLCHAIN LLVM_HOST CACHE
#
# Fetches both into CACHE (kept: fetched once) and checks them
# (BSD/lib/libdrm/fetch.sh), installs the toolchain into TOOLCHAIN and
# llvm_host into LLVM_HOST with its paths put back, and checks the tools'
# versions against the release's manifest (tools/manifest.sh). Prints the
# sources' directory. Nothing is done again while the installed toolchain
# is the one MANIFEST.bin pins.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
top=$(cd "$here/../.." && pwd)
[ $# -eq 3 ] || { echo "usage: fetch.sh TOOLCHAIN LLVM_HOST CACHE" >&2; exit 2; }
tc=$1 host=$2 cache=$3

# Both archives come from one release: its sources are the toolchain's.
vbin=$(awk '$1 == "version" { print $2 }' "$here/MANIFEST.bin")
vsrc=$(awk '$1 == "version" { print $2 }' "$here/MANIFEST.src")
if [ -z "$vbin" ] || [ "$vbin" != "$vsrc" ]; then
	echo "fetch.sh: MANIFEST.bin names release '$vbin' and MANIFEST.src '$vsrc'" >&2
	exit 1
fi
mkdir -p "$cache"

for part in bin src; do
	man=$here/MANIFEST.$part
	dir=$(sh "$top/BSD/lib/libdrm/fetch.sh" "$man" "$cache")
	eval "dir_$part=\$dir"
done

stamp=$tc/usr/share/minkar-toolchain/installed
want=$(awk '$1 == "sha256" { print $2 }' "$here/MANIFEST.bin")
if [ "$(cat "$stamp" 2>/dev/null)" != "$want" ]; then
	mkdir -p "$tc" "$host"
	# Minkar's own build installs plktool, codesign and the kernel's
	# libkxld into the toolchain after: they stay.
	rsync -rlc --delete --exclude=/usr/bin/plktool --exclude=/usr/bin/codesign \
	    --exclude=/usr/lib/libkxld.a --exclude=/usr/share/minkar-toolchain \
	    "$dir_bin/Default.xctoolchain/" "$tc/"
	rsync -rlc --delete "$dir_bin/llvm_host/" "$host/"
	find "$host/lib/cmake" -name '*.cmake' -exec sed -i \
	    -e "s#@LLVM_HOST@#$host#g" -e "s#@TOOLCHAIN_SRC@#$dir_src#g" {} +
	# Run from bmake, whose MAKEFLAGS (-J, -m) the toolchain's gmake
	# rejects when the manifest runs it.
	env -u MAKEFLAGS -u MFLAGS -u MAKELEVEL sh "$dir_src/tools/manifest.sh" check "$tc" >&2 ||
	    { echo "fetch.sh: the fetched toolchain does not match its manifest" >&2; exit 1; }
	mkdir -p "$(dirname "$stamp")"
	printf '%s\n' "$want" > "$stamp"
fi
echo "$dir_src"
