#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# sdk-swift.sh SDKDIR TOOLCHAIN OUT: two minimal applications in Swift
# (sdk-swift/: one with AppKit, one with SwiftUI) built with the SDK's
# archive, unpacked at SDKDIR, and the published toolchain, whose own
# resource directory has no module for this system. They see nothing else of
# the tree; run it where there is no network and no tree to prove that they
# need neither. OUT gets the bundles. Exit status 1 if one does not build.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
sdk=$(realpath "$1")
toolchain=$(realpath "$2")
mkdir -p "$3"
out=$(realpath "$3")
status=0
for app in AppKitApp SwiftUIApp; do
	rm -rf "$out/$app"
	mkdir -p "$out/$app/obj"
	cp -R "$here/sdk-swift/$app" "$out/$app/src"
	if (cd "$out/$app/src" && env -i PATH="$PATH" HOME="$out" MAKEOBJDIR="$out/$app/obj" \
	    bmake -m "$sdk/mk" TOOLCHAIN="$toolchain" SYSROOT_DIR="$out") > "$out/$app/log" 2>&1 &&
	    [ -f "$out/Applications/$app.app/Contents/MacOS/$app" ]; then
		echo "ok    $app"
	else
		echo "FAIL  $app ($out/$app/log)"
		sed 's/\x1b\[[0-9;]*m//g' "$out/$app/log" | grep -m3 'error' || true
		status=1
	fi
done
exit $status
