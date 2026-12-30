#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# build.sh SDK_VERSION SDKROOT TOOLCHAIN BUILD SYSROOT: the apps of
# minkar-apps, at the commit MANIFEST pins (or APPS_SOURCE's checkout), into
# SYSROOT.
#
# They get the public SDK and the toolchain, and no more: the SDK is made as
# its archive is (tools/sdk/package.py), and the apps' own build.sh runs with
# this tree and the build's directory out of its sight, in a mount namespace.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
top=$(dirname "$here")
[ $# -eq 5 ] || { echo "usage: build.sh SDK_VERSION SDKROOT TOOLCHAIN BUILD SYSROOT" >&2; exit 2; }
version=$1 sdkroot=$2 toolchain=$3 build=$4 sysroot=$5
work=$build/Apps
mkdir -p "$work/src" "$work/out"

if [ -n "${APPS_SOURCE:-}" ]; then
	src=$APPS_SOURCE
	echo "Apps: $src, not the pinned commit"
else
	src=$(sh "$top/BSD/lib/libdrm/fetch.sh" "$here/MANIFEST" "$build/src-cache")
fi
rsync -rlpc --delete --exclude=/.git --exclude=/.minkar-paths --exclude=/build "$src/" "$work/src/"
python3 -B "$top/tools/sdk/package.py" --directory "$version" "$sdkroot" "$toolchain" "$work/sdk"

rm -rf "$work/out/root"
# The paths inside are the same on every host.
export top build work toolchain
unshare --mount --propagation private sh -eu -c '
	mount -t tmpfs tmpfs /mnt
	mkdir /mnt/src /mnt/sdk /mnt/out /mnt/toolchain
	mount --bind "$work/src" /mnt/src
	mount --bind "$work/sdk" /mnt/sdk
	mount --bind "$work/out" /mnt/out
	mount --bind "$toolchain" /mnt/toolchain
	mount -t tmpfs -o ro tmpfs "$build"
	[ ! -d "$top" ] || mount -t tmpfs -o ro tmpfs "$top"
	cd /mnt/src
	exec env -i PATH=/usr/bin:/bin OUT=/mnt/out TOOLCHAIN=/mnt/toolchain ./build.sh /mnt/sdk'

# An app the last build installed and this one does not have leaves the
# sysroot too.
(cd "$work/out/root" && find . -name '*.app' -type d -prune | sort) > "$work/installed.new"
if [ -f "$work/installed" ]; then
	grep -vxFf "$work/installed.new" "$work/installed" | while read -r app; do
		rm -rf "${sysroot:?}/$app"
	done
fi
rsync -rlc "$work/out/root/" "$sysroot/"
while read -r app; do
	rsync -rlc --delete "$work/out/root/$app/" "$sysroot/$app/"
done < "$work/installed.new"
mv "$work/installed.new" "$work/installed"
