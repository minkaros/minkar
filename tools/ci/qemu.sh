#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# qemu.sh DIR: QEMU for gate BC without KVM, built in DIR from its published
# source (GPL-2.0; a tool of the CI, in no image); prints the program's path.
#
# Ubuntu 24.04's QEMU 8.2.2 can go on running code its guest has just
# changed: a Java app (Cyberduck) stopped in 2 of 3 slow starts with an
# address its collector had replaced in memory, in an instruction that lies
# over two pages; with this version, in none of 4 (26 Dec 2026).
set -eu

VERSION=11.2.0
SHA256=baae6eac4a6dbeffaff194e23f0fe7f72514480071bb2d0f0e9b70c3b4aaded5

dir=${1:?usage: qemu.sh DIR}
mkdir -p "$dir"
dir=$(cd "$dir" && pwd)
exec 3>&1 1>&2

if [ ! -x "$dir/build/qemu-system-x86_64" ]; then
	tar=$dir/qemu-$VERSION.tar.xz
	[ -f "$tar" ] || curl -sfL --retry 5 --retry-delay 3 -o "$tar" \
	    "https://download.qemu.org/qemu-$VERSION.tar.xz"
	echo "$SHA256  $tar" | sha256sum -c -
	tar xf "$tar" -C "$dir"
	mkdir -p "$dir/build"
	cd "$dir/build"
	"../qemu-$VERSION/configure" --target-list=x86_64-softmmu --enable-slirp \
	    --disable-docs --disable-werror --disable-tools --disable-guest-agent > configure.log ||
	    { tail -n 40 configure.log; exit 1; }
	ninja qemu-system-x86_64 > build.log || { tail -n 40 build.log; exit 1; }
fi
"$dir/build/qemu-system-x86_64" --version
echo "$dir/build/qemu-system-x86_64" >&3
